//
//  TranslationService.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import Foundation
import MLX
import MLXLLM
import MLXLMCommon
import MLXRandom
import SwiftUI


// MARK: - Utilities

@MainActor func withTimeout<T>(seconds: TimeInterval, operation: @escaping @MainActor @Sendable () async throws -> T) async throws -> T {
    return try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask {
            try await operation()
        }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            throw TimeoutError()
        }
        guard let result = try await group.next() else {
            throw TimeoutError()
        }
        group.cancelAll()
        return result
    }
}

struct TimeoutError: LocalizedError {
    var errorDescription: String? { "Operation timed out" }
}

enum TranslationError: LocalizedError {
    case modelLoadingFailed
    case generationFailed
    case jsonParsingFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelLoadingFailed: return "Failed to load the translation model."
        case .generationFailed: return "Failed to generate translation."
        case .jsonParsingFailed(let raw): return "Failed to parse JSON response: \(raw)"
        }
    }
}

@Observable
@MainActor
class TranslationService {
    // MARK: - Configuration

    let modelId = "mlx-community/translategemma-4b-it-4bit"
    private let modelName = "translategemma-4b-it-4bit"

    enum LoadState {
        case idle
        case loading
        case loaded(ModelContext)
        case failed(Error)
    }

    // Wrapper for ModelContext since it's a struct and NSCache requires class types
    class ModelContextWrapper {
        let context: ModelContext
        init(_ context: ModelContext) {
            self.context = context
        }
    }

    var loadState = LoadState.idle
    var modelInfo: String = ""
    var progress: Double = 0

    private let modelCache = NSCache<NSString, ModelContextWrapper>()
    private var loadingTask: Task<ModelContext, Error>?

    init() {
        // Setup memory pressure monitoring similar to reference
//        NotificationCenter.default.addObserver(
//            forName: UIApplication.didReceiveMemoryWarningNotification,
//            object: nil,
//            queue: .main
//        ) { [weak self] _ in
//            Task { @MainActor in
//                self?.handleMemoryPressure()
//            }
//        }
    }

    private func handleMemoryPressure() {
        modelCache.removeAllObjects()
        if case .failed = loadState {
            loadState = .idle
        }
        Memory.cacheLimit = 10 * 1024 * 1024
    }

    // MARK: - Loading

    func load() async throws -> ModelContext {
        switch loadState {
        case .idle:
            if let existingTask = loadingTask { return try await existingTask.value }

            loadState = .loading
            loadingTask = Task { @MainActor in
                do {
                    Memory.cacheLimit = 20 * 1024 * 1024

                    let cacheKey = modelId as NSString
                    if let cachedWrapper = modelCache.object(forKey: cacheKey) {
                        let cached = cachedWrapper.context
                        loadState = .loaded(cached)
                        loadingTask = nil
                        return cached
                    }

                    self.modelInfo = "Loading model..."
                    let modelDirectory = try self.findModelDirectory()
                    let context = try await withTimeout(seconds: 600) {
                        print("🚀 Loading model configuration from: \(modelDirectory)")
                        return try await loadModel(directory: modelDirectory)
                    }

                    modelCache.setObject(ModelContextWrapper(context), forKey: cacheKey)
                    loadState = .loaded(context)
                    loadingTask = nil
                    return context
                } catch {
                    // Surface a clean error to the UI but keep the detailed logs in console
                    print("❌ Model load failed: \(error.localizedDescription)")
                    loadState = .failed(error)
                    loadingTask = nil
                    throw error
                }
            }
            return try await loadingTask!.value

        case .loading:
            if let existingTask = loadingTask { return try await existingTask.value }
            loadState = .idle
            throw TranslationError.modelLoadingFailed

        case .loaded(let context):
            return context

        case .failed(let error):
            loadState = .idle
            throw error
        }
    }

    // MARK: - Translation

    /// Translates a dictionary of strings (Key: Text) -> (Key: TranslatedText)
    func translate(strings: [String: String], from sourceLang: String, to targetLang: String) async throws -> [String: String] {
        guard !strings.isEmpty else { return [:] }

        let modelContainer = try await load()
        MLXRandom.seed(UInt64(Date.timeIntervalSinceReferenceDate * 1000))

        // Prepare JSON input
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let jsonData = try? encoder.encode(strings),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return [:]
        }

        // Construct Prompt (Gemma Chat Format)
        // ChatSession handles the chat template, we just provide the text.
        // We combine the system instructions and user input into the prompt.
        let systemPrompt = "You are a professional software translator. Translate the values in the JSON object from \(sourceLang) to \(targetLang). Keep the keys exactly the same. Return ONLY valid JSON."
        let userPrompt = "Input JSON:\n\(jsonString)"
        print("jsonString: \(jsonString)")
        let prompt = systemPrompt + "\n\n" + userPrompt

        // Use the simplified ChatSession API
		let session = ChatSession(modelContainer)
        let outputText = try await session.respond(to: prompt)

        print("Raw Output: \(outputText)")

        // Parse JSON
        return try parseJSONOutput(outputText)
    }

    private func parseJSONOutput(_ text: String) throws -> [String: String] {
        let cleanedText = extractJSONString(from: text) ?? text
        guard let data = cleanedText.data(using: .utf8) else {
            throw TranslationError.jsonParsingFailed(text)
        }

        do {
            return try JSONDecoder().decode([String: String].self, from: data)
        } catch {
            // Attempt to clean up common Markdown code block artifacts if extraction failed
            let stripped = text.replacingOccurrences(of: "```json", with: "")
                               .replacingOccurrences(of: "```", with: "")
            if let data2 = stripped.data(using: .utf8),
               let dict = try? JSONDecoder().decode([String: String].self, from: data2) {
                return dict
            }
            throw TranslationError.jsonParsingFailed(text)
        }
    }

    private func extractJSONString(from text: String) -> String? {
        guard let startIndex = text.firstIndex(of: "{") else { return nil }
        var braceCount = 0
        var jsonEndIndex: String.Index?

        for index in text[startIndex...].indices {
            let char = text[index]
            if char == "{" { braceCount += 1 }
            else if char == "}" {
                braceCount -= 1
                if braceCount == 0 {
                    jsonEndIndex = index
                    break
                }
            }
        }

        guard let endIndex = jsonEndIndex else { return nil }
        return String(text[startIndex...endIndex])
    }
}

// MARK: - Model discovery helpers

extension TranslationService {
    /// Locate the model directory in common locations so developers can choose whether
    /// to bundle the model, ship it in App Support, or keep it next to the binary.
    private func findModelDirectory() throws -> URL {
        let fm = FileManager.default
        var candidates: [URL] = []

        // 1) Bundled as a folder reference (preferred)
        if let bundled = Bundle.main.url(forResource: modelName, withExtension: nil) {
            candidates.append(bundled)
        }

        // 2) Bundled but flattened (fallback for Create Groups). Look for config.json root.
        if let flat = Bundle.main.url(forResource: "config", withExtension: "json") {
            let parent = flat.deletingLastPathComponent()
            candidates.append(parent.appendingPathComponent(modelName, isDirectory: true))
        }

        // 3) Application Support (recommended for huge models outside the app bundle)
        if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            candidates.append(appSupport.appendingPathComponent("LocalizeIt/\(modelName)", isDirectory: true))
        }

        // 4) Next to the running binary (dev builds)
        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent(modelName, isDirectory: true))
            candidates.append(resourceURL.deletingLastPathComponent().appendingPathComponent(modelName, isDirectory: true))
        }

        // 5) Current working directory (tests / swift run)
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent(modelName, isDirectory: true))
        candidates.append(cwd.appendingPathComponent("LocalizeIt/\(modelName)", isDirectory: true))

        // Deduplicate while preserving order
        var seen = Set<URL>()
        for url in candidates {
            let resolved = url.standardizedFileURL
            if seen.contains(resolved) { continue }
            seen.insert(resolved)
            if fm.fileExists(atPath: resolved.path) {
                print("✅ Found model directory at \(resolved.path)")
                return resolved
            }
        }

//        print("❌ Could not find model \(modelName). Looked in:\n\(candidates.map { \"- \($0.path)\" }.joined(separator: \"\n\"))")
        throw TranslationError.modelLoadingFailed
    }
}
