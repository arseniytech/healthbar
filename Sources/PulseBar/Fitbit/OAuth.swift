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
    ]

    static func run(clientID: String) async throws -> Token {
        let verifier = base64URL(randomBytes(48))
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))

        let server = try CallbackServer()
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
        NSWorkspace.shared.open(url)

        let code = try await server.waitForCode()

        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "code_verifier", value: verifier),
            URLQueryItem(name: "redirect_uri", value: redirect),
        ]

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

    static func refresh(clientID: String, refreshToken: String) async throws -> Token {
        var body = URLComponents()
        body.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "grant_type", value: "refresh_token"),
            URLQueryItem(name: "refresh_token", value: refreshToken),
        ]

        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body.query?.data(using: .utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw OAuthError.refreshFailed
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let access = json?["access_token"] as? String,
              let refresh = json?["refresh_token"] as? String else {
            throw OAuthError.refreshFailed
        }
        return Token(access: access, refresh: refresh)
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

    init() throws {
        listener = try NWListener(using: .tcp, on: .any)
        port = listener.port?.rawValue ?? 0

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

    func waitForCode() async throws -> String {
        if let code = await codes.first(where: { _ in true }) {
            return code
        }
        throw OAuthFlow.OAuthError.exchangeFailed("the auth window closed before granting access")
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