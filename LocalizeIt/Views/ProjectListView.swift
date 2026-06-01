//
//  ProjectListView.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ProjectListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var projects: [Project]

    @State private var isImporting = false
    @State private var showingSettings = false

    let appSettings: AppSettings

    var body: some View {
        NavigationSplitView {
            Group {
                if projects.isEmpty {
                    ContentUnavailableView {
                        Label("No Projects", systemImage: "globe.desk")
                    } description: {
                        Text("Import your Xcode project (.xcodeproj) or a Localization Catalog (.xcstrings) to start managing translations and metadata.")
                    } actions: {
                        Button {
                            isImporting = true
                        } label: {
                            Text("Import Project")
                                .font(.headline)
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .padding(.top, 4)
                    }
                } else {
                    List {
                        ForEach(projects) { project in
                            NavigationLink {
                                ProjectDetailView(project: project, appSettings: appSettings)
                                    .id(project.id)
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color.accentColor.gradient.opacity(0.1))
                                            .frame(width: 40, height: 40)
                                        Image(systemName: "text.book.closed.fill")
                                            .foregroundStyle(Color.accentColor)
                                            .font(.title3)
                                    }
                                    
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(project.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text(project.projectPath ?? project.xcstringsPath)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                            .contextMenu {
                                Button("Delete Project", systemImage: "trash", role: .destructive) {
                                    modelContext.delete(project)
                                }
                            }
                        }
                        .onDelete(perform: deleteProjects)
                    }
                }
            }
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: { isImporting = true }) {
                        Label("Import Project", systemImage: "plus")
                    }
                }
                ToolbarItem {
                    Button(action: { showingSettings = true }) {
                        Label("Settings", systemImage: "gear")
                    }
                }
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: {
                    var types: [UTType] = []
                    if let xcodeproj = UTType(filenameExtension: "xcodeproj") {
                        types.append(xcodeproj)
                    }
                    if let xcstrings = UTType(filenameExtension: "xcstrings") {
                        types.append(xcstrings)
                    }
                    // Fall back to generic package so .xcodeproj (package bundle) shows up even if the specific UTI is missing
                    types.append(.package)
                    return types
                }(),
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        addProject(url: url)
                    }
                case .failure(let error):
                    print("Import failed: \(error.localizedDescription)")
                }
            }
        } detail: {
            ContentUnavailableView {
                Label("LocalizeIt", systemImage: "globe")
            } description: {
                Text("Select a project from the sidebar to view localized strings or import a new one.")
            }
        }
        .background(Material.regular) // Glass effect background
        .sheet(isPresented: $showingSettings) {
            AppStoreSettingsView(appSettings: appSettings)
        }
    }

    private func addProject(url: URL) {
        let ext = url.pathExtension.lowercased()
        let name = url.deletingPathExtension().lastPathComponent
        let fm = FileManager.default

        var xcstringsURL: URL?
        var projectBookmark: Data?
        var stringsBookmark: Data?
        var projectPath: String?

        // Start access on the selected URL (file importer already grants temp access, but be explicit)
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        if ext == "xcodeproj" {
            projectPath = url.path(percentEncoded: false)
            // Bookmark the project directory so we can enumerate descendants
            do {
                let folder = url.deletingLastPathComponent()
                projectBookmark = try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
            } catch {
                print("Failed to create project bookmark: \(error.localizedDescription)")
            }

            // Search for the first .xcstrings in the project directory
            let root = url.deletingLastPathComponent()
            if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                for case let fileURL as URL in enumerator where fileURL.pathExtension == "xcstrings" {
                    xcstringsURL = fileURL
                    break
                }
            }
        } else if ext == "xcstrings" {
            xcstringsURL = url
        }

        guard let xcstringsURL else {
            print("Import failed: Could not find a .xcstrings file inside the selected project.")
            return
        }

        do {
            stringsBookmark = try xcstringsURL.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            print("Failed to create catalog bookmark: \(error.localizedDescription)")
        }

        let newProject = Project(
            name: name,
            xcstringsPath: xcstringsURL.path(percentEncoded: false),
            bookmarkData: stringsBookmark,
            projectPath: projectPath,
            projectBookmarkData: projectBookmark
        )
        modelContext.insert(newProject)
    }

    private func deleteProjects(offsets: IndexSet) {
        withAnimation {
            for index in offsets {
                modelContext.delete(projects[index])
            }
        }
    }
}
