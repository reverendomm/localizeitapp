//
//  Project.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import Foundation
import SwiftData

@Model
final class Project {
    var id: UUID
    var name: String
    var xcstringsPath: String
    var bookmarkData: Data? // For Security-Scoped Access to the xcstrings file
    var projectPath: String? // Xcode project (.xcodeproj) path
    var projectBookmarkData: Data? // Security scope for the project directory
    var iconName: String? // For future UI polish

    // Legacy SwiftData fields retained only to migrate existing installations.
    var appStoreKeyID: String?
    var appStoreIssuerID: String?
    var appStorePrivateKey: String?
    var appStoreAppId: String?

    var createdAt: Date

    init(
        name: String,
        xcstringsPath: String,
        bookmarkData: Data? = nil,
        projectPath: String? = nil,
        projectBookmarkData: Data? = nil,
        appStoreKeyID: String? = nil,
        appStoreIssuerID: String? = nil,
        appStorePrivateKey: String? = nil,
        appStoreAppId: String? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.xcstringsPath = xcstringsPath
        self.bookmarkData = bookmarkData
        self.projectPath = projectPath
        self.projectBookmarkData = projectBookmarkData
        self.appStoreKeyID = appStoreKeyID
        self.appStoreIssuerID = appStoreIssuerID
        self.appStorePrivateKey = appStorePrivateKey
        self.appStoreAppId = appStoreAppId
        self.createdAt = Date()
    }

    var legacyCredentials: AppStoreCredentials? {
        guard let appStoreKeyID, let appStoreIssuerID, let appStorePrivateKey else {
            return nil
        }
        return AppStoreCredentials(
            keyID: appStoreKeyID,
            issuerID: appStoreIssuerID,
            privateKey: appStorePrivateKey
        )
    }

    func clearLegacyCredentials() {
        appStoreKeyID = nil
        appStoreIssuerID = nil
        appStorePrivateKey = nil
    }
}
