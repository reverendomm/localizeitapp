//
//  LocalizeItApp.swift
//  LocalizeIt
//
//  LocalizeIt
//

import SwiftUI
import SwiftData

@main
struct LocalizeItApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            AppSettings.self,
            Project.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
			ContentView()
        }
        .modelContainer(sharedModelContainer)
		.windowStyle(.hiddenTitleBar)
    }
}
