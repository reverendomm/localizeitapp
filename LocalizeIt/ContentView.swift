//
//  ContentView.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var settings: [AppSettings]
    @Query private var projects: [Project]
    @State private var migrationError: String?

    var body: some View {
        ProjectListView(appSettings: ensuredSettings)
            .onAppear {
                do {
                    try ensuredSettings.migrateLegacyCredentials(from: projects)
                    try modelContext.save()
                } catch {
                    migrationError = error.localizedDescription
                }
            }
            .alert("Credential Migration Failed", isPresented: .constant(migrationError != nil)) {
                Button("OK") {
                    migrationError = nil
                }
            } message: {
                Text(migrationError ?? "")
            }
    }

    private var ensuredSettings: AppSettings {
        if let existing = settings.first {
            return existing
        }
        let created = AppSettings()
        modelContext.insert(created)
        return created
    }
}
