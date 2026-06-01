//
//  ProjectViewModel.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import Foundation
import SwiftUI

@Observable
@MainActor
class ProjectViewModel {
    let project: Project
    let appSettings: AppSettings
    private let translationService = TranslationService()

	var xcStrings: XCStrings?
	var isTranslating = false
	var currentTargetLanguage: String?
	var translationProgress: Double = 0
	var errorMessage: String?

    // Metadata State
    var fetchedMetadata: [String: ASCLocalizationAttributes] = [:]
    var ascStatusMessage: String?
    var availableApps: [ASCApp] = []
    var isFetchingApps = false
    var isFetchingMetadata = false

    init(project: Project, appSettings: AppSettings) {
        self.project = project
        self.appSettings = appSettings
        loadXCStrings()
    }

    private func withFileAccess<T>(_ block: (URL) throws -> T) throws -> T {
        let targetURL = try resolveCatalogURL()
        var accessedURL: URL?

        if let bookmark = project.bookmarkData {
            var isStale = false
            do {
                let url = try URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
                if url.startAccessingSecurityScopedResource() {
                    accessedURL = url
                } else {
                    throw NSError(domain: "LocalizeIt", code: 3, userInfo: [NSLocalizedDescriptionKey: "Permission denied. Please re-import the project."])
                }
            } catch {
                throw NSError(domain: "LocalizeIt", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to resolve bookmark: \(error.localizedDescription)"])
            }
        } else if let projectBookmark = project.projectBookmarkData {
            var isStale = false
            do {
                let url = try URL(resolvingBookmarkData: projectBookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
                if url.startAccessingSecurityScopedResource() {
                    accessedURL = url
                } else {
                    throw NSError(domain: "LocalizeIt", code: 3, userInfo: [NSLocalizedDescriptionKey: "Permission denied. Please re-import the project."])
                }
            } catch {
                throw NSError(domain: "LocalizeIt", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to resolve project bookmark: \(error.localizedDescription)"])
            }
        }

        defer {
            accessedURL?.stopAccessingSecurityScopedResource()
        }

        return try block(targetURL)
    }

    private func resolveCatalogURL() throws -> URL {
        let fm = FileManager.default

        // 1) Use stored path if it exists
        let directURL = URL(fileURLWithPath: project.xcstringsPath)
        if fm.fileExists(atPath: directURL.path) {
            return directURL
        }

        // 2) If we know the Xcode project path, search nearby for a catalog
        if let projectPath = project.projectPath {
            let projectURL = URL(fileURLWithPath: projectPath)
            let searchRoot = projectURL.deletingLastPathComponent()
            if let found = findFirstCatalog(in: searchRoot) {
                project.xcstringsPath = found.path
                return found
            }
        }

        throw NSError(domain: "LocalizeIt", code: 4, userInfo: [NSLocalizedDescriptionKey: ".xcstrings file not found. Re-import the project or select a catalog from Settings."])
    }

    private func findFirstCatalog(in directory: URL) -> URL? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return nil
        }
        for case let fileURL as URL in enumerator {
            if fileURL.pathExtension == "xcstrings" {
                return fileURL
            }
        }
        return nil
    }

    func loadXCStrings() {
        do {
            let data = try withFileAccess { url in
                try Data(contentsOf: url)
            }
            self.xcStrings = try JSONDecoder().decode(XCStrings.self, from: data)
        } catch {
            errorMessage = "Failed to load/parse .xcstrings: \(error.localizedDescription)"
        }
    }

    func save() {
        guard let xcStrings = xcStrings else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(xcStrings)
            try withFileAccess { url in
                try data.write(to: url)
            }
        } catch {
            errorMessage = "Failed to save file: \(error.localizedDescription)"
        }
    }

    // MARK: - Translation Logic

    func translate(to targetLangs: [String]) async {
        guard let xcStrings = xcStrings else { return }
        isTranslating = true
        errorMessage = nil

        let sourceLang = xcStrings.sourceLanguage

        for targetLang in targetLangs {
            currentTargetLanguage = targetLang

            // 1. Identify missing strings
            var missingStrings: [String: String] = [:]

            for (key, entry) in xcStrings.strings {
                // Skip if already translated
                if let loc = entry.localizations?[targetLang],
                   let unit = loc.stringUnit,
                   unit.state == "translated" {
                    continue
                }

                // Determine source text
                var sourceText = key
                if let sourceLoc = entry.localizations?[sourceLang],
                   let sourceUnit = sourceLoc.stringUnit {
                    sourceText = sourceUnit.value
                }

                missingStrings[key] = sourceText
            }

            if missingStrings.isEmpty { continue }

            // 2. Batch Translate (Chunking to avoid context limits)
            let batchSize = 20
            let keys = Array(missingStrings.keys)
            let totalBatches = Int(ceil(Double(keys.count) / Double(batchSize)))

            for i in 0..<totalBatches {
                let start = i * batchSize
                let end = min(start + batchSize, keys.count)
                let batchKeys = Array(keys[start..<end])

                var batchToTranslate: [String: String] = [:]
                for key in batchKeys {
                    batchToTranslate[key] = missingStrings[key]
                }

                do {
                    // Call AI Service
                    let translatedBatch = try await translationService.translate(
                        strings: batchToTranslate,
                        from: sourceLang,
                        to: targetLang
                    )

                    // Update Model
                    updateTranslations(for: targetLang, with: translatedBatch)

                    // Update Progress
                    translationProgress = Double(i + 1) / Double(totalBatches)

                } catch {
                    errorMessage = "Error translating batch: \(error.localizedDescription)"
                    print(error) // Continue to next batch? or stop? For now continue.
                }
            }
        }

        save()
        isTranslating = false
        currentTargetLanguage = nil
        translationProgress = 0
    }

    private func updateTranslations(for lang: String, with translations: [String: String]) {
        guard var currentXCStrings = xcStrings else { return }

        for (key, translatedValue) in translations {
            var entry = currentXCStrings.strings[key] ?? XCStringEntry(comment: nil, extractionState: nil, localizations: [:])
            var localizations = entry.localizations ?? [:]

            // Construct the localization entry
            // Note: Preserving existing variations if we were smarter, but here we overwrite or create simple stringUnit
            let newUnit = XCStringUnit(state: "translated", value: translatedValue)
            let newLoc = XCLocalization(stringUnit: newUnit, variations: nil)

            localizations[lang] = newLoc
            entry.localizations = localizations
            currentXCStrings.strings[key] = entry
        }

        self.xcStrings = currentXCStrings
    }

    // MARK: - App Store Connect Integration

    func refreshAvailableApps() async {
        let credentials: AppStoreCredentials?
        do {
            credentials = try appSettings.loadCredentials()
        } catch {
            errorMessage = "Failed to load App Store Connect credentials: \(error.localizedDescription)"
            return
        }
        guard let credentials else {
            ascStatusMessage = "Enter credentials to list your apps."
            return
        }

        isFetchingApps = true
        let service = AppStoreConnectService(
            keyID: credentials.keyID,
            issuerID: credentials.issuerID,
            privateKeyPEM: credentials.privateKey
        )
        do {
            let apps = try await service.getApps()
            availableApps = apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            if (project.appStoreAppId ?? "").isEmpty {
                if let bundleId = try? resolveProjectBundleIdentifier(),
                   let match = apps.first(where: { $0.bundleId == bundleId }) {
                    project.appStoreAppId = match.id
                } else if apps.count == 1 {
                    project.appStoreAppId = apps[0].id
                } else if let matched = apps.first(where: { $0.name.compare(project.name, options: .caseInsensitive) == .orderedSame }) {
                    project.appStoreAppId = matched.id
                }
            }
            ascStatusMessage = "Connected. Found \(apps.count) apps."
            errorMessage = nil
        } catch {
            errorMessage = "ASC Error: \(error.localizedDescription)"
            ascStatusMessage = nil
        }
        isFetchingApps = false
    }

    func fetchAppStoreMetadata(appId: String) async {
        if isFetchingMetadata { return }
        isFetchingMetadata = true
        let credentials: AppStoreCredentials?
        do {
            credentials = try appSettings.loadCredentials()
        } catch {
            errorMessage = "Failed to load App Store Connect credentials: \(error.localizedDescription)"
            isFetchingMetadata = false
            return
        }
        guard let credentials else {
            errorMessage = "Missing App Store Connect Credentials"
            isFetchingMetadata = false
            return
        }

        let service = AppStoreConnectService(
            keyID: credentials.keyID,
            issuerID: credentials.issuerID,
            privateKeyPEM: credentials.privateKey
        )

        do {
            // Get version
            let versions = try await service.getAppStoreVersions(appId: appId)
            guard let latestVersion = versions.sorted(by: { lhs, rhs in
                compareVersion(lhs.versionString, rhs.versionString) > 0
            }).first else {
                errorMessage = "No versions found"
                isFetchingMetadata = false
                return
            }

            // Get localizations
            let localizations = try await service.getVersionLocalizations(versionId: latestVersion.id)

            // Map to dictionary
            var metaDict: [String: ASCLocalizationAttributes] = [:]
            for loc in localizations {
                metaDict[loc.attributes.locale] = loc.attributes
            }
            fetchedMetadata = metaDict

        } catch {
            errorMessage = "ASC Error: \(error.localizedDescription)"
        }
        isFetchingMetadata = false
    }

    func translateMetadata(from sourceLang: String, to targetLang: String) async {
        guard let sourceMeta = fetchedMetadata[sourceLang] else {
            errorMessage = "No metadata found for source language \(sourceLang)"
            return
        }

        isTranslating = true

        let fieldsToTranslate = [
            "description": sourceMeta.description ?? "",
            "keywords": sourceMeta.keywords ?? "",
            "promotionalText": sourceMeta.promotionalText ?? "",
            "whatsNew": sourceMeta.whatsNew ?? ""
        ].filter { !$0.value.isEmpty }

        do {
            let translatedFields = try await translationService.translate(strings: fieldsToTranslate, from: sourceLang, to: targetLang)

            // Merge back
            let existingTarget = fetchedMetadata[targetLang]
            let newAttributes = ASCLocalizationAttributes(
                locale: targetLang,
                description: translatedFields["description"] ?? existingTarget?.description,
                keywords: translatedFields["keywords"] ?? existingTarget?.keywords,
                promotionalText: translatedFields["promotionalText"] ?? existingTarget?.promotionalText,
                whatsNew: translatedFields["whatsNew"] ?? existingTarget?.whatsNew,
                marketingUrl: existingTarget?.marketingUrl,
                supportUrl: existingTarget?.supportUrl
            )

            fetchedMetadata[targetLang] = newAttributes

        } catch {
            errorMessage = "Metadata Translation Failed: \(error.localizedDescription)"
        }

        isTranslating = false
    }
}

// MARK: - Helpers

private func compareVersion(_ lhs: String, _ rhs: String) -> Int {
    let lhsParts = lhs.split(separator: ".").compactMap { Int($0) }
    let rhsParts = rhs.split(separator: ".").compactMap { Int($0) }
    let count = max(lhsParts.count, rhsParts.count)
    for i in 0..<count {
        let l = i < lhsParts.count ? lhsParts[i] : 0
        let r = i < rhsParts.count ? rhsParts[i] : 0
        if l != r { return l - r }
    }
    return 0
}

// MARK: - Convenience
extension ProjectViewModel {
    func fetchMetadataIfPossible() async {
        guard fetchedMetadata.isEmpty,
              let appId = project.appStoreAppId,
              !appId.isEmpty else { return }
        await fetchAppStoreMetadata(appId: appId)
    }
}

// MARK: - Xcode Project Helpers
extension ProjectViewModel {
    private func resolveProjectBundleIdentifier() throws -> String? {
        guard let projectPath = project.projectPath else { return nil }
        let projectURL = URL(fileURLWithPath: projectPath)
        let pbxprojURL = projectURL.appendingPathComponent("project.pbxproj")

        let contents = try withProjectAccess {
            try String(contentsOf: pbxprojURL, encoding: .utf8)
        }

        let pattern = "PRODUCT_BUNDLE_IDENTIFIER\\s*=\\s*([^;]+);"
        let regex = try NSRegularExpression(pattern: pattern, options: [])
        let range = NSRange(contents.startIndex..<contents.endIndex, in: contents)
        let matches = regex.matches(in: contents, options: [], range: range)

        for match in matches {
            guard match.numberOfRanges > 1,
                  let idRange = Range(match.range(at: 1), in: contents) else { continue }
            let candidate = contents[idRange].trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.isEmpty { continue }
            if candidate.contains("$(") { continue }
            return candidate
        }
        return nil
    }

    private func withProjectAccess<T>(_ block: () throws -> T) throws -> T {
        if let projectBookmark = project.projectBookmarkData {
            var isStale = false
            let url = try URL(resolvingBookmarkData: projectBookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &isStale)
            if url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                return try block()
            }
        }
        return try block()
    }
}
