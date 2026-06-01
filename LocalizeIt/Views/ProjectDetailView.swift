//
//  ProjectDetailView.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import SwiftUI

struct ProjectDetailView: View {
    @State private var viewModel: ProjectViewModel
    @State private var selectedLanguage: String?
    @State private var showingSettings = false
    @State private var showingTranslateSheet = false
    @State private var translateSource: String = ""
    @State private var translateTarget: String = ""

    init(project: Project, appSettings: AppSettings) {
        _viewModel = State(initialValue: ProjectViewModel(project: project, appSettings: appSettings))
    }


    var availableLanguages: [String] {
        guard let xcStrings = viewModel.xcStrings else { return [] }
        // Collect all languages found in localizations
        var langs = Set<String>()
        for entry in xcStrings.strings.values {
            if let locs = entry.localizations {
                langs.formUnion(locs.keys)
            }
        }
        // Ensure source language is included (or excluded if we don't translate TO source)
        // Usually we want to see it.
        if !langs.contains(xcStrings.sourceLanguage) {
            langs.insert(xcStrings.sourceLanguage)
        }
        return Array(langs).sorted()
    }

    var body: some View {
        HSplitView {
            // Inner Sidebar: Languages
            VStack(alignment: .leading) {
                Text("Languages")
                    .font(.headline)
                    .padding()

                if let errorMessage = viewModel.errorMessage, availableLanguages.isEmpty {
                        ContentUnavailableView {
                            Label("Error Loading", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(errorMessage)
                                .font(.caption)
                                .multilineTextAlignment(.center)
                        } actions: {
                            Button("Retry") {
                                viewModel.loadXCStrings()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(availableLanguages, id: \.self, selection: $selectedLanguage) { lang in
                        HStack {
                            Text(lang)
                            Spacer()
                            if lang == viewModel.xcStrings?.sourceLanguage {
                                Text("Source")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tag(lang)
                    }
                    .listStyle(.sidebar)
                }
                
                Divider()

                Button(action: {
                    // Logic to add a language would go here (requires modifying xcstrings structure to init new lang)
                    // For now, simple "Translate" buttons do the job
                }) {
                    Label("Add Language", systemImage: "plus")
                }
                .padding()
                .disabled(true) // Placeholder
            }
            .frame(minWidth: 200, maxWidth: 300)
            .background(.regularMaterial)

            // Main Content: Strings
            VStack {
                metadataSection
                Divider()
                if let selectedLanguage = selectedLanguage {
                    StringTableView(viewModel: viewModel, targetLanguage: selectedLanguage)
                } else {
                    ContentUnavailableView {
                        Label("Select a Language", systemImage: "text.bubble")
                    } description: {
                        Text("Choose a language from the sidebar to start translating strings.")
                    }
                }
            }
            .frame(minWidth: 400, maxWidth: .infinity, maxHeight: .infinity)
        }
        .toolbar {
            if let selectedLanguage = selectedLanguage, selectedLanguage != viewModel.xcStrings?.sourceLanguage {
                ToolbarItem {
                    Button {
                        Task {
                            await viewModel.translate(to: [selectedLanguage])
                        }
                    } label: {
                        Label("Translate \(selectedLanguage)", systemImage: "wand.and.stars")
                    }
                    .disabled(viewModel.isTranslating)
                }
            }

            ToolbarItem {
                Button(action: { showingTranslateSheet = true }) {
                    Label("Add Translation", systemImage: "plus.circle")
                }
            }

            ToolbarItem {
                Button(action: viewModel.save) {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
            }

            ToolbarItem {
                Button(action: { showingSettings = true }) {
                    Label("Settings", systemImage: "gear")
                }
            }
        }
        .sheet(isPresented: $showingSettings) {
            AppStoreSettingsView(appSettings: viewModel.appSettings)
        }
        .sheet(isPresented: $showingTranslateSheet) {
            TranslationPickerSheet(
                sourceLanguages: availableLanguages,
                targetLanguages: availableLanguages,
                sourceSelection: $translateSource,
                targetSelection: $translateTarget,
                onConfirm: { source, target in
                    Task {
                        await viewModel.translate(to: [target])
                        await viewModel.translateMetadata(from: source, to: target)
                        showingTranslateSheet = false
                    }
                },
                onCancel: { showingTranslateSheet = false }
            )
            .onAppear {
                translateSource = viewModel.xcStrings?.sourceLanguage ?? availableLanguages.first ?? "en-US"
                translateTarget = availableLanguages.first(where: { $0 != translateSource }) ?? translateSource
            }
        }
        .overlay {
            if viewModel.isTranslating {
                ZStack {
                    Color.black.opacity(0.4)
                    VStack {
                        ProgressView(value: viewModel.translationProgress)
                            .progressViewStyle(.circular)
                        Text("Translating...")
                            .foregroundStyle(.white)
                            .padding(.top)
                    }
                    .padding()
                    .background(.ultraThinMaterial)
                    .cornerRadius(12)
                }
            }
        }
        .task {
            if viewModel.availableApps.isEmpty {
                await viewModel.refreshAvailableApps()
            }
            await viewModel.fetchMetadataIfPossible()
        }
        .onChange(of: viewModel.project.appStoreAppId) { _, newValue in
            guard let appId = newValue, !appId.isEmpty else { return }
            viewModel.fetchedMetadata = [:]
            Task {
                await viewModel.fetchAppStoreMetadata(appId: appId)
            }
        }
    }

    // MARK: - Metadata Section
    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("App Store Metadata", systemImage: "doc.text")
                    .font(.headline)
                Spacer()
                if viewModel.isFetchingMetadata {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Refresh") {
                        Task {
                            if let appId = viewModel.project.appStoreAppId {
                                await viewModel.fetchAppStoreMetadata(appId: appId)
                            } else {
                                viewModel.errorMessage = "Select an App Store app first."
                            }
                        }
                    }
                    .disabled(viewModel.project.appStoreAppId?.isEmpty ?? true)
                }
            }

            HStack(spacing: 12) {
                if viewModel.availableApps.isEmpty {
                    Button {
                        Task { await viewModel.refreshAvailableApps() }
                    } label: {
                        Label("Load Apps", systemImage: "icloud.and.arrow.down")
                    }
                } else {
                    Picker("App", selection: Binding(
                        get: { viewModel.project.appStoreAppId ?? viewModel.availableApps.first?.id ?? "" },
                        set: { viewModel.project.appStoreAppId = $0 }
                    )) {
                        ForEach(viewModel.availableApps) { app in
                            Text(app.name).tag(app.id)
                        }
                    }
                    .frame(maxWidth: 300)
                }

                if viewModel.project.appStoreAppId?.isEmpty ?? true {
                    Text("Select an app to load metadata.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if viewModel.fetchedMetadata.isEmpty && !viewModel.isFetchingMetadata {
                Text("No metadata loaded. Ensure App ID and credentials are set, then refresh.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(viewModel.fetchedMetadata.keys.sorted(), id: \.self) { locale in
                            if let meta = viewModel.fetchedMetadata[locale] {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(locale)
                                        .font(.subheadline.bold())
                                    MetadataField(title: "Description", value: meta.description)
                                    MetadataField(title: "Keywords", value: meta.keywords)
                                    MetadataField(title: "What's New", value: meta.whatsNew)
                                }
                                .padding(8)
                                .background(.regularMaterial)
                                .cornerRadius(8)
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
}

struct StringTableView: View {
	@Bindable var viewModel: ProjectViewModel
    let targetLanguage: String

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text(targetLanguage)
                    .font(.title)
                    .padding()
                Spacer()
                if let err = viewModel.errorMessage {
                    Text(err)
                        .foregroundStyle(.red)
                        .padding()
                }
            }

            List {
                if let xcStrings = viewModel.xcStrings {
                    ForEach(Array(xcStrings.strings.keys.sorted()), id: \.self) { key in
                        if let entry = xcStrings.strings[key] {
                            StringRow(
                                key: key,
                                sourceLang: xcStrings.sourceLanguage,
                                targetLang: targetLanguage,
                                entry: entry,
                                onSave: { newValue in
                                    viewModel.updateManualTranslation(key: key, lang: targetLanguage, value: newValue)
                                }
                            )
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }
}

struct StringRow: View {
    let key: String
    let sourceLang: String
    let targetLang: String
    let entry: XCStringEntry
    let onSave: (String) -> Void

    @State private var editedValue: String = ""
    @State private var isEditing = false

    var sourceValue: String {
        if let loc = entry.localizations?[sourceLang], let unit = loc.stringUnit {
            return unit.value
        }
        return key
    }

    var targetValue: String? {
        if let loc = entry.localizations?[targetLang], let unit = loc.stringUnit {
            return unit.value
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading) {
                    Text(key)
                        .font(.caption)
                        .fontDesign(.monospaced)
                        .foregroundStyle(.secondary)
                    Text(sourceValue)
                        .font(.body)
                        .foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                VStack(alignment: .leading) {
                    if isEditing {
                        TextField("Translation", text: $editedValue, onCommit: {
                            onSave(editedValue)
                            isEditing = false
                        })
                        .textFieldStyle(.roundedBorder)
                    } else {
                        Text(targetValue ?? "Missing")
                            .font(.body)
                            .foregroundStyle(targetValue == nil ? .red : .primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) {
                                editedValue = targetValue ?? ""
                                isEditing = true
                            }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Translation Picker
struct TranslationPickerSheet: View {
    let sourceLanguages: [String]
    let targetLanguages: [String]
    @Binding var sourceSelection: String
    @Binding var targetSelection: String
    var onConfirm: (String, String) -> Void
    var onCancel: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Picker("Source", selection: $sourceSelection) {
                    ForEach(sourceLanguages, id: \.self) { Text($0).tag($0) }
                }
                Picker("Target", selection: $targetSelection) {
                    ForEach(targetLanguages.filter { $0 != sourceSelection }, id: \.self) { Text($0).tag($0) }
                }
            }
            .navigationTitle("Add Translation")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Translate") {
                        onConfirm(sourceSelection, targetSelection)
                    }
                    .disabled(targetSelection.isEmpty || targetSelection == sourceSelection)
                }
            }
        }
        .frame(minWidth: 360, minHeight: 200)
    }
}

// Extension to support manual update in ViewModel
extension ProjectViewModel {
    func updateManualTranslation(key: String, lang: String, value: String) {
        // Reuse the batch update logic or write simple one
        var currentXCStrings = xcStrings
        var entry = currentXCStrings?.strings[key] ?? XCStringEntry(comment: nil, extractionState: nil, localizations: [:])
        var localizations = entry.localizations ?? [:]

        let newUnit = XCStringUnit(state: "translated", value: value)
        let newLoc = XCLocalization(stringUnit: newUnit, variations: nil)

        localizations[lang] = newLoc
        entry.localizations = localizations
        currentXCStrings?.strings[key] = entry

        self.xcStrings = currentXCStrings
        // Auto save on manual edit? Maybe better to let user click save, but simple is good.
    }
}
