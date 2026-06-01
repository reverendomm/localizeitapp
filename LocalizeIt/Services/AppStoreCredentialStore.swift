//
//  AppStoreCredentialStore.swift
//  LocalizeIt
//
//  Created by Codex on 2026-06-01.
//

import Foundation
import Security

struct AppStoreCredentials: Codable {
    let keyID: String
    let issuerID: String
    let privateKey: String

    var isEmpty: Bool {
        keyID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && issuerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && privateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum AppStoreCredentialStoreError: LocalizedError {
    case encodingFailed
    case decodingFailed
    case keychainFailure(OSStatus)

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to encode App Store Connect credentials."
        case .decodingFailed:
            return "Failed to decode App Store Connect credentials from Keychain."
        case .keychainFailure(let status):
            let message = SecCopyErrorMessageString(status, nil) as String? ?? "Unknown Keychain error"
            return "Keychain error (\(status)): \(message)"
        }
    }
}

final class AppStoreCredentialStore {
    static let shared = AppStoreCredentialStore()

    private let service = Bundle.main.bundleIdentifier ?? "com.localizeit.LocalizeIt"
    private let account = "app-store-connect-credentials"

    private init() {}

    func load() throws -> AppStoreCredentials? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess else {
            throw AppStoreCredentialStoreError.keychainFailure(status)
        }
        guard let data = result as? Data,
              let credentials = try? JSONDecoder().decode(AppStoreCredentials.self, from: data) else {
            throw AppStoreCredentialStoreError.decodingFailed
        }
        return credentials
    }

    func save(_ credentials: AppStoreCredentials?) throws {
        guard let credentials, !credentials.isEmpty else {
            try delete()
            return
        }
        guard let data = try? JSONEncoder().encode(credentials) else {
            throw AppStoreCredentialStoreError.encodingFailed
        }

        let attributes = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }
        guard updateStatus == errSecItemNotFound else {
            throw AppStoreCredentialStoreError.keychainFailure(updateStatus)
        }

        var query = baseQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(query as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw AppStoreCredentialStoreError.keychainFailure(addStatus)
        }
    }

    private func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw AppStoreCredentialStoreError.keychainFailure(status)
        }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}
