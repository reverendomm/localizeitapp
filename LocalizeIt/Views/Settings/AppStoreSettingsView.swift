//
//  AppStoreSettingsView.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct AppStoreSettingsView: View {
    @Bindable var appSettings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var importingKey = false
    @State private var isTesting = false
    @State private var keyID = ""
    @State private var issuerID = ""
    @State private var privateKey = ""
    @State private var credentialError: String?

    var body: some View {
        Form {
            Section("App Store Connect Credentials") {
                TextField("Key ID", text: $keyID)
                TextField("Issuer ID", text: $issuerID)

                // For Private Key, we assume user pastes the content
                VStack(alignment: .leading) {
                    Text("Private Key (PEM)")
                    TextEditor(text: $privateKey)
                    .font(.caption.monospaced())
                    .frame(minHeight: 100)
                    .scrollContentBackground(.hidden)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(8)

                    HStack {
                        Button {
                            importingKey = true
                        } label: {
                            Label("Import .p8 File", systemImage: "doc.fill.badge.plus")
                        }
                    }
                }
                
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("You can find these credentials in App Store Connect:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Group {
                            Label {
                                Text("Log in to App Store Connect > Users and Access > Integrations")
                            } icon: {
                                Image(systemName: "person.badge.key.fill")
                                    .foregroundStyle(.blue)
                            }
                            
                            Label {
                                Text("Select 'App Store Connect API' and generate a generic 'Team Key'")
                            } icon: {
                                Image(systemName: "key.fill")
                                    .foregroundStyle(.yellow)
                            }
                            
                            Label {
                                Text("Download the .p8 file (private key), this can only be done once!")
                            } icon: {
                                Image(systemName: "arrow.down.doc.fill")
                                    .foregroundStyle(.green)
                            }
                            
                            Label {
                                Text("Copy the Issuer ID and Key ID from the page")
                            } icon: {
                                Image(systemName: "doc.on.doc.fill")
                                    .foregroundStyle(.orange)
                            }
                            
                            Label {
                                Text("Open the .p8 file with a text editor and copy the contents here")
                            } icon: {
                                Image(systemName: "text.alignleft")
                                    .foregroundStyle(.purple)
                            }
                        }
                        .font(.caption)
                        
                        Link(destination: URL(string: "https://appstoreconnect.apple.com/access/integrations/api")!) {
                            HStack {
                                Text("Open App Store Connect")
                                Image(systemName: "arrow.up.right")
                            }
                            .font(.caption.bold())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.blue)
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 8)
                } label: {
                    Label("Where do I find this information?", systemImage: "questionmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Connection") {
                HStack {
                    Button {
                        isTesting = true
                        Task {
                            // Connectivity test is done by ProjectViewModel when opening a project.
                            isTesting = false
                        }
                    } label: {
                        Label("Test Connection", systemImage: "network")
                    }
                    .disabled(isTesting)

                    if isTesting {
                        ProgressView().controlSize(.small)
                    }
                }
                Text("App selection happens in the main project view.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let credentialError {
                    Text(credentialError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button("Close") {
                    if saveCredentials() {
                        dismiss()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 400)
        .padding()
        .onAppear {
            loadCredentials()
        }
        .fileImporter(
            isPresented: $importingKey,
            allowedContentTypes: [UTType(filenameExtension: "p8") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer {
                    if accessing {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                do {
                    let data = try Data(contentsOf: url)
                    guard let content = String(data: data, encoding: .utf8) else {
                        throw CocoaError(.fileReadInapplicableStringEncoding)
                    }
                    privateKey = content
                    credentialError = nil
                } catch {
                    credentialError = "Key import failed: \(error.localizedDescription)"
                }
            case .failure(let error):
                credentialError = "Key import failed: \(error.localizedDescription)"
            }
        }
    }

    private func loadCredentials() {
        do {
            guard let credentials = try appSettings.loadCredentials() else { return }
            keyID = credentials.keyID
            issuerID = credentials.issuerID
            privateKey = credentials.privateKey
            credentialError = nil
        } catch {
            credentialError = "Failed to load credentials: \(error.localizedDescription)"
        }
    }

    private func saveCredentials() -> Bool {
        do {
            let credentials = AppStoreCredentials(
                keyID: keyID,
                issuerID: issuerID,
                privateKey: privateKey
            )
            try appSettings.saveCredentials(credentials.isEmpty ? nil : credentials)
            credentialError = nil
            return true
        } catch {
            credentialError = "Failed to save credentials: \(error.localizedDescription)"
            return false
        }
    }
}
