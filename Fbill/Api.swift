import CryptoKit
import Foundation
import Security

/// The server said no, with a text to show.
struct Refused: LocalizedError {
    let status: Int
    let text: String
    var errorDescription: String? { text }
}

struct Me: Decodable, Equatable {
    var email: String
    var scans_left: Int
}

struct Page: Decodable {
    struct Month: Decodable { var month: String }
    var bills: [Bill]
    var months: [Month]
}

/// The server of fbill (../fbill-web).
struct Api: Sendable {
    /// Another server, for a test in the simulator: SIMCTL_CHILD_FBILL_SERVER=http://localhost:8787 (see README.md).
    static let server: String = {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["FBILL_SERVER"] { return test }
        #endif
        return "https://fbill.situs.id"
    }()

    var key: String?

    func token(code: String, verifier: String) async throws -> String {
        struct Answer: Decodable { var key: String }
        return try await json("POST", "token", ["code": code, "verifier": verifier], as: Answer.self).key
    }

    func me() async throws -> Me { try await json("GET", "me") }
    func logout() async throws { _ = try await call("POST", "logout") }
    func forget() async throws { _ = try await call("DELETE", "me") }

    func month(_ month: String) async throws -> Page { try await json("GET", "bills?month=\(month)") }
    func search(_ text: String) async throws -> Page {
        // "+" and "&" would mean something else in an address
        try await json("GET", "bills?q=" + (text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))
    }
    func waiting() async throws -> [Bill] { try await json("GET", "bills", as: Page.self).bills }
    func bill(_ id: String) async throws -> Bill { try await json("GET", "bills/\(id)") }
    func save(_ bill: Bill) async throws -> Bill { try await json(bill.id.isEmpty ? "POST" : "PUT", bill.id.isEmpty ? "bills" : "bills/\(bill.id)", bill) }
    func delete(_ id: String) async throws { _ = try await call("DELETE", "bills/\(id)") }
    func add(_ photo: Data) async throws -> Bill { try Self.decode(await call("POST", "bills", photo, type: "image/jpeg")) }
    func scan(_ id: String) async throws -> Bill { try await json("POST", "bills/\(id)/scan") }
    func photo(_ id: String) async throws -> Data { try await call("GET", "bills/\(id)/photo") }

    private static func decode<T: Decodable>(_ data: Data) throws -> T { try JSONDecoder().decode(T.self, from: data) }

    private func json<T: Decodable>(_ method: String, _ path: String, _ body: (any Encodable)? = nil, as: T.Type = T.self) async throws -> T {
        try Self.decode(await call(method, path, body.map { try JSONEncoder().encode($0) }))
    }

    private static let session = {
        let settings = URLSessionConfiguration.ephemeral // bills are not kept in a cache on the phone
        settings.timeoutIntervalForRequest = 90 // a long bill takes about 20 seconds to read
        settings.httpShouldSetCookies = false
        return URLSession(configuration: settings)
    }()

    private func call(_ method: String, _ path: String, _ body: Data? = nil, type: String = "application/json") async throws -> Data {
        var request = URLRequest(url: URL(string: "\(Self.server)/api/\(path)")!)
        request.httpMethod = method
        if let key { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body {
            request.httpBody = body
            request.setValue(type, forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            struct No: Decodable { var error: String }
            throw Refused(status: status, text: (try? JSONDecoder().decode(No.self, from: data))?.error ?? "Something went wrong. Please try again.")
        }
        return data
    }
}

/// The sign-in goes through the browser: /app/login comes back to fbill://signin with a code. The code only works together with the
/// verifier, which never leaves this app (PKCE, RFC 7636), and only once.
struct SignIn {
    let verifier = random(), state = random()

    var page: URL { URL(string: "\(Api.server)/app/login?challenge=\(Self.challenge(verifier))&state=\(state)")! }

    /// The code, when the answer belongs to this sign-in.
    func code(in answer: URL) -> String? {
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        return value("state") == state ? value("code") : nil
    }

    static func challenge(_ verifier: String) -> String { base64(Data(SHA256.hash(data: Data(verifier.utf8)))) }

    private static func random() -> String {
        var generator = SystemRandomNumberGenerator() // safe for secrets on Apple systems
        return base64(Data((0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    private static func base64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

/// The key of this phone, in the keychain. It does not move to another phone.
enum Key {
    private static var item: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "fbill", kSecAttrAccount: "key"] }

    static var value: String? {
        get {
            var found: CFTypeRef?
            guard SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
            return String(decoding: data, as: UTF8.self)
        }
        set {
            SecItemDelete(item as CFDictionary)
            guard let newValue else { return }
            SecItemAdd(item.merging([kSecValueData: Data(newValue.utf8), kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 } as CFDictionary, nil)
        }
    }
}
