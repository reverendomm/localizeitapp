//
//  AppStoreConnectService.swift
//  LocalizeIt
//
//  Created by Jules on 2024-10-27.
//

import Foundation
import CryptoKit

enum AppStoreConnectError: LocalizedError {
    case invalidKey
    case invalidJWT
    case requestFailed(statusCode: Int, response: String?)
    case decodingFailed(Error)

    var errorDescription: String? {
        switch self {
        case .invalidKey: return "The private key provided is invalid."
        case .invalidJWT: return "Failed to generate a valid JWT."
        case .requestFailed(let code, let resp): return "API Request failed with status \(code): \(resp ?? "")"
        case .decodingFailed(let error): return "Failed to decode response: \(error.localizedDescription)"
        }
    }
}

class AppStoreConnectService {
    private let keyID: String
    private let issuerID: String
    private let privateKeyPEM: String

    init(keyID: String, issuerID: String, privateKeyPEM: String) {
        self.keyID = keyID
        self.issuerID = issuerID
        self.privateKeyPEM = privateKeyPEM
    }

    // MARK: - JWT Generation

    private func generateJWT() throws -> String {
        let header = [
            "alg": "ES256",
            "kid": keyID,
            "typ": "JWT"
        ]

        let now = Date().timeIntervalSince1970
        let exp = now + (20 * 60) // 20 minutes

        let payload: [String: Any] = [
            "iss": issuerID,
            "iat": Int(now),
            "exp": Int(exp),
            "aud": "appstoreconnect-v1"
        ]

        // Encode Header & Payload
        guard let headerData = try? JSONSerialization.data(withJSONObject: header),
              let payloadData = try? JSONSerialization.data(withJSONObject: payload) else {
            throw AppStoreConnectError.invalidJWT
        }

        let headerBase64 = headerData.base64UrlEncodedString()
        let payloadBase64 = payloadData.base64UrlEncodedString()
        let toSign = "\(headerBase64).\(payloadBase64)"

        // Sign
        guard let keyData = extractKeyData(from: privateKeyPEM) else {
            throw AppStoreConnectError.invalidKey
        }

        let privateKey = try P256.Signing.PrivateKey(derRepresentation: keyData)
        let signature = try privateKey.signature(for: Data(toSign.utf8))
        let signatureBase64 = signature.rawRepresentation.base64UrlEncodedString()

        return "\(toSign).\(signatureBase64)"
    }

    private func extractKeyData(from pem: String) -> Data? {
        let lines = pem.components(separatedBy: .newlines)
        let base64String = lines
            .filter { !$0.hasPrefix("-----") && !$0.isEmpty }
            .joined()
        return Data(base64Encoded: base64String)
    }

    // MARK: - API Request

    func getApps() async throws -> [ASCApp] {
        let url = URL(string: "https://api.appstoreconnect.apple.com/v1/apps?limit=200&fields[apps]=name,bundleId")!
        let response: ASCAppsResponse = try await performRequest(url: url)
        return response.data.map { ASCApp(id: $0.id, name: $0.attributes.name, bundleId: $0.attributes.bundleId) }
    }

    func getAppStoreVersions(appId: String) async throws -> [ASCAppStoreVersion] {
        // ASC rejects `sort` for this endpoint; fetch and sort client-side.
        let url = URL(string: "https://api.appstoreconnect.apple.com/v1/apps/\(appId)/appStoreVersions?limit=50&fields[appStoreVersions]=platform,versionString")!
        let response: ASCAppStoreVersionsResponse = try await performRequest(url: url)
        return response.data.map { ASCAppStoreVersion(id: $0.id, platform: $0.attributes.platform, versionString: $0.attributes.versionString) }
    }

    func getVersionLocalizations(versionId: String) async throws -> [ASCLocalization] {
         let url = URL(string: "https://api.appstoreconnect.apple.com/v1/appStoreVersions/\(versionId)/appStoreVersionLocalizations?limit=200&fields[appStoreVersionLocalizations]=locale,description,keywords,promotionalText,whatsNew,marketingUrl,supportUrl")!
         let response: ASCLocalizationsResponse = try await performRequest(url: url)
         return response.data
    }

    private func performRequest<T: Decodable>(url: URL) async throws -> T {
        let jwt = try generateJWT()

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AppStoreConnectError.requestFailed(statusCode: 0, response: nil)
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let errorText = String(data: data, encoding: .utf8)
            throw AppStoreConnectError.requestFailed(statusCode: httpResponse.statusCode, response: errorText)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            print("Decoding Error: \(error)")
            throw AppStoreConnectError.decodingFailed(error)
        }
    }
}

// MARK: - Helpers

extension Data {
    func base64UrlEncodedString() -> String {
        return self.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Models

struct ASCAppsResponse: Codable {
    let data: [ASCAppData]
}

struct ASCAppData: Codable {
    let id: String
    let attributes: ASCAppAttributes
}

struct ASCAppAttributes: Codable {
    let name: String
    let bundleId: String
}

struct ASCApp: Identifiable {
    let id: String
    let name: String
    let bundleId: String
}

struct ASCAppStoreVersionsResponse: Codable {
    let data: [ASCAppStoreVersionData]
}

struct ASCAppStoreVersionData: Codable {
    let id: String
    let attributes: ASCAppStoreVersionAttributes
}

struct ASCAppStoreVersionAttributes: Codable {
    let platform: String
    let versionString: String
}

struct ASCAppStoreVersion: Identifiable {
    let id: String
    let platform: String
    let versionString: String
}

struct ASCLocalizationsResponse: Codable {
    let data: [ASCLocalization]
}

struct ASCLocalization: Codable, Identifiable {
    let id: String
    let attributes: ASCLocalizationAttributes
}

struct ASCLocalizationAttributes: Codable {
    let locale: String
    let description: String?
    let keywords: String?
    let promotionalText: String?
    let whatsNew: String?
    let marketingUrl: String?
    let supportUrl: String?
}
