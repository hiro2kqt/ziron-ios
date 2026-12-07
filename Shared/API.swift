import Foundation
import Security

// MARK: - API

enum APIError: LocalizedError, Equatable {
    case noToken
    case unauthorized
    case rateLimited(seconds: Int)
    case server(status: Int)
    case network
    case badResponse
    case actionGone

    var errorDescription: String? {
        switch self {
        case .noToken: "No token yet."
        case .unauthorized: "Token was rejected. Create a new one with /create_token."
        case .rateLimited(let s): "Too many requests. Try again in \(s) s."
        case .server(let status): "Server error (\(status))."
        case .network: "Cannot reach the server."
        case .badResponse: "Unexpected response from the server."
        case .actionGone: "This reminder has changed. Pull to refresh."
        }
    }
}

enum ZironAPI {
    static let baseURL = URL(string: "https://ziron-api.hirolab.space")!

    /// GET /v1/widget. The server allows one request per second: a 429 is
    /// waited out and retried once.
    static func fetch(token: String) async throws -> Snapshot {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/widget"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        for attempt in 0..<2 {
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await URLSession.shared.data(for: request)
            } catch {
                throw APIError.network
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200:
                guard let snapshot = try? Snapshot.decoder.decode(Snapshot.self, from: data) else {
                    throw APIError.badResponse
                }
                SnapshotCache.save(data)
                return snapshot
            case 401:
                throw APIError.unauthorized
            case 429:
                let wait = Int((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 1
                if attempt == 0 && wait <= 2 {
                    try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000 + 200_000_000)
                    continue
                }
                throw APIError.rateLimited(seconds: wait)
            default:
                throw APIError.server(status: status)
            }
        }
        throw APIError.rateLimited(seconds: 1)
    }
}

extension ZironAPI {
    struct ActionResult: Decodable {
        let ok: Bool?
        let toast: String?
    }

    /// POST /v1/action: runs a reminder button exactly like a tap in Telegram
    /// (the bot answers in the chat). Returns the confirmation text, if any.
    static func perform(actionID: String, token: String) async throws -> String? {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/action"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["id": actionID])
        request.timeoutInterval = 15

        for attempt in 0..<2 {
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await URLSession.shared.data(for: request)
            } catch {
                throw APIError.network
            }
            let http = response as? HTTPURLResponse
            switch http?.statusCode ?? 0 {
            case 200:
                return (try? JSONDecoder().decode(ActionResult.self, from: data))?.toast
            case 401:
                throw APIError.unauthorized
            case 404:
                throw APIError.actionGone
            case 429:
                let wait = Int(http?.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 1
                if attempt == 0 && wait <= 2 {
                    try await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000 + 200_000_000)
                    continue
                }
                throw APIError.rateLimited(seconds: wait)
            default:
                throw APIError.server(status: http?.statusCode ?? 0)
            }
        }
        throw APIError.rateLimited(seconds: 1)
    }
}

// MARK: - Last good response, per process (app and widget each keep their own)

enum SnapshotCache {
    private static var url: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("snapshot.json")
    }

    static func save(_ data: Data) {
        guard let url else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func load() -> Snapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? Snapshot.decoder.decode(Snapshot.self, from: data)
    }

    static func clear() {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Token in the Keychain, shared by the app and the widget

enum TokenStore {
    private static let service = "ziron.widget-api"
    private static let account = "token"

    private static var baseQuery: [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if let group = Bundle.main.object(forInfoDictionaryKey: "ZironKeychainGroup") as? String, !group.isEmpty {
            q[kSecAttrAccessGroup as String] = group
        }
        return q
    }

    static func load() -> String? {
        var q = baseQuery
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ token: String) -> Bool {
        delete()
        var q = baseQuery
        q[kSecValueData as String] = Data(token.utf8)
        // The widget refreshes while the phone is locked
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    /// Cheap shape check before calling the server: header.payload.signature
    static func looksValid(_ token: String) -> Bool {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && token.count < 512 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }
}
