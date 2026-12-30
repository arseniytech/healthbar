import Foundation
import CryptoKit
import Network
import AppKit

// OAuth2 Authorization Code + PKCE against Google (installed-app flow,
// no client secret). Flow: tiny localhost server -> system browser ->
// Google redirects to http://127.0.0.1:<port>/?code=... -> we grab it.
enum OAuthFlow {

    struct Token {
        let access: String
        let refresh: String

        var raw: String { "\(access)|\(refresh)" }

        static func parse(_ raw: String) -> Token? {
            let parts = raw.split(separator: "|")
            guard parts.count == 2 else { return nil }
            return Token(access: String(parts[0]), refresh: String(parts[1]))
        }
    }

    static let scopes = [
        "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
        "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
        "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
        "https://www.googleapis.com/auth/googlehealth.profile.readonly",
    ]

    static func run(clientID: String, clientSecret: String = "") async throws -> Token {
        let verifier = base64URL(randomBytes(48))
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))

        let server = try CallbackServer(port: freePort())
        let redirect = "http://127.0.0.1:\(server.port)/"

        var comps = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
        ]

        guard let url = comps.url else { throw OAuthError.badURL }
        print("[oauth] opening browser: \(url)")
        NSWorkspace.shared.open(url)

        let code = try await server.waitForCode(timeout: 300)
        print("[oauth] got code")

        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "redirect_uri", value: redirect),
        ]
        if !clientSecret.isEmpty {
            body.queryItems?.append(URLQueryItem(name: "client_secret", value: clientSecret))
        }

        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body.query?.data(using: .utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw OAuthError.exchangeFailed(String(data: data, encoding: .utf8) ?? "")
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let access = json?["access_token"] as? String,
              let refresh = json?["refresh_token"] as? String else {
            throw OAuthError.exchangeFailed("missing tokens")
        }
        return Token(access: access, refresh: refresh)
    }

    static func refresh(clientID: String, clientSecret: String = "", refreshToken: String) async throws -> Token {
        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: refreshToken),
        ]
        if !clientSecret.isEmpty {
            body.queryItems?.append(URLQueryItem(name: "client_secret", value: clientSecret))
        }

        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body.query?.data(using: .utf8)

        print("[oauth] refresh: posting to google (body len \(req.httpBody?.count ?? 0))")
        let (data, resp) = try await URLSession.shared.data(for: req)
        print("[oauth] refresh: got response")
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: data, encoding: .utf8) ?? ""
            print("[oauth] refresh FAILED: HTTP \(code) \(String(body.prefix(300)))")
            throw OAuthError.refreshFailed
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let access = json?["access_token"] as? String else {
            throw OAuthError.refreshFailed
        }
        // Google does not always hand out a new refresh token on refresh;
        // keep the existing one in that case.
        let fresh = json?["refresh_token"] as? String
        return Token(access: access, refresh: fresh ?? refreshToken)
    }

    enum OAuthError: LocalizedError {
        case badURL
        case exchangeFailed(String)
        case refreshFailed

        var errorDescription: String? {
            switch self {
            case .badURL: return "Could not build the Google authorize URL"
            case .exchangeFailed(let detail): return "Token exchange failed (\(detail))"
            case .refreshFailed: return "Token refresh failed"
            }
        }
    }

    // Reserve a free loopback port up front so we can build the redirect URI
// before the listener finishes binding.
private static func freePort() throws -> UInt16 {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { throw OAuthError.badURL }
    defer { close(fd) }

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr.s_addr = inet_addr("127.0.0.1")
    let bound = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    guard bound == 0 else { throw OAuthError.badURL }

    var len = socklen_t(MemoryLayout<sockaddr_in>.size)
    let got = withUnsafeMutablePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            getsockname(fd, $0, &len)
        }
    }
    guard got == 0 else { throw OAuthError.badURL }
    return UInt16(bigEndian: addr.sin_port)
}

private static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// Minimal one-shot HTTP listener that catches the ?code=... redirect
// and answers with a "you can close this tab" page.
private final class CallbackServer {

    let port: UInt16
    private let listener: NWListener
    private let codes: AsyncStream<String>
    private let continuation: AsyncStream<String>.Continuation

    init(port: UInt16) throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { throw OAuthFlow.OAuthError.badURL }
        listener = try NWListener(using: .tcp, on: nwPort)
        self.port = port

        var cont: AsyncStream<String>.Continuation?
        codes = AsyncStream { cont = $0 }
        continuation = cont!

        listener.newConnectionHandler = { [weak self] conn in
            guard let self else { return }
            conn.start(queue: .global())
            self.handle(conn)
        }
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.continuation.finish()
            }
        }
        listener.start(queue: .global())
    }

    func waitForCode(timeout: TimeInterval) async throws -> String {
        let result: String? = try await withThrowingTaskGroup(of: String?.self) { group -> String? in
            group.addTask { () -> String? in
                await self.codes.first(where: { _ in true })
            }
            group.addTask { () -> String? in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                return nil
            }
            for try await value in group {
                if let value, !value.isEmpty {
                    return value
                }
            }
            return nil
        }
        guard let result else {
            throw OAuthFlow.OAuthError.exchangeFailed("timed out waiting for the auth redirect")
        }
        return result
    }

    private func handle(_ conn: NWConnection) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self, let data else { return }
            let code = self.extractCode(from: String(data: data, encoding: .utf8) ?? "")
            let html = "<html><body style='font-family:-apple-system;padding:40px'><h2>Connected!</h2><p>You can close this tab and go back to PulseBar.</p></body></html>"
            let resp = "HTTP/1.1 200 OK\r\nContent-Length: \(html.utf8.count)\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n\(html)"
            conn.send(content: Data(resp.utf8), completion: .contentProcessed { _ in
                conn.cancel()
                if let code {
                    self.continuation.yield(code)
                }
                self.continuation.finish()
            })
        }
    }

    private func extractCode(from request: String) -> String? {
        guard let line = request.split(separator: "\r\n").first else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count >= 2,
              let comps = URLComponents(string: String(parts[1])) else { return nil }
        return comps.queryItems?.first(where: { $0.name == "code" })?.value
    }
}