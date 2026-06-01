//
//  AppSettings.swift
//  LocalizeIt
//
//  Created by Codex on 2026-01-18.
//

import Foundation
import SwiftData

@Model
final class AppSettings {
    // Legacy SwiftData fields retained only to migrate existing installations.
    var appStoreKeyID: String?
    var appStoreIssuerID: String?
    var appStorePrivateKey: String?

    init(appStoreKeyID: String? = nil, appStoreIssuerID: String? = nil, appStorePrivateKey: String? = nil) {
        self.appStoreKeyID = appStoreKeyID
        self.appStoreIssuerID = appStoreIssuerID
        self.appStorePrivateKey = appStorePrivateKey
    }

    func loadCredentials() throws -> AppStoreCredentials? {
        try AppStoreCredentialStore.shared.load()
    }

    func saveCredentials(_ credentials: AppStoreCredentials?) throws {
        try AppStoreCredentialStore.shared.save(credentials)
    }

    func migrateLegacyCredentials(from projects: [Project]) throws {
        var credentials = try loadCredentials()
        if credentials == nil {
            credentials = legacyCredentials
                ?? projects.lazy.compactMap(\.legacyCredentials).first
            if let credentials {
                try saveCredentials(credentials)
            }
        }

        clearLegacyCredentials()
        projects.forEach { $0.clearLegacyCredentials() }
    }

    private var legacyCredentials: AppStoreCredentials? {
        guard let appStoreKeyID, let appStoreIssuerID, let appStorePrivateKey else {
            return nil
        }
        return AppStoreCredentials(
            keyID: appStoreKeyID,
            issuerID: appStoreIssuerID,
            privateKey: appStorePrivateKey
        )
    }

    private func clearLegacyCredentials() {
        appStoreKeyID = nil
        appStoreIssuerID = nil
        appStorePrivateKey = nil
    }
}
