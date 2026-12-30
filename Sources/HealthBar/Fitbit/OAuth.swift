import Foundation
import Network
import AppKit

// OAuth 2.0 with loopback redirect (RFC 8252 §6.3) — the only flow Google
// Health API accepts for desktop apps. Google rejects device flow for this
// client type ("invalid client type") and https://www.google.com as redirect
// is not registered for it either.
//
// Flow:
// 1. Reserve a free loopback port, start a tiny HTTP server on 127.0.0.1
// 2. Open the consent page in the system browser with redirect_uri=http://127.0.0.1:<port>/callback
// 3. User approves; browser hits our server with ?code=...
// 4. Exchange code for tokens at the token endpoint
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

    static func run(clientID: String, clientSecret: String) async throws -> Token {
        let server = try CallbackServer(port: 0)
        let code = try await server.captureAuthorizationCode(clientID: clientID, port: server.port)
        print("[oauth] got code, exchanging...")

        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "client_id=\(clientID.urlEncode())&client_secret=\(clientSecret.urlEncode())&code=\(code.urlEncode())&grant_type=authorization_code&redirect_uri=http%3A%2F%2F127.0.0.1%3A\(server.port)%2Fcallback"
        req.httpBody = body.data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            let text = String(data: data, encoding: .utf8) ?? "<no body>"
            throw OAuthFlow.OAuthError.exchangeFailed(text)
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let access = json?["access_token"] as? String,
              let refresh = json?["refresh_token"] as? String else {
            throw OAuthFlow.OAuthError.exchangeFailed("missing tokens in response")
        }
        print("[oauth] tokens ok")
        return Token(access: access, refresh: refresh)
    }

    private static func freePort() throws -> UInt16 {
        let socket = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard socket >= 0 else { throw OAuthFlow.OAuthError.noFreePort }
        defer { Darwin.close(socket) }
        var yes: Int32 = 1
        guard Darwin.setsockopt(socket, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size)) == 0 else { throw OAuthFlow.OAuthError.noFreePort }
        var addr = sockaddr_in(
            sin_len: UInt8(MemoryLayout<sockaddr_in>.size),
            sin_family: UInt8(AF_INET),
            sin_port: 0,
            sin_addr: in_addr(s_addr: inet_addr("127.0.0.1")),
            sin_zero: (0, 0, 0, 0, 0, 0, 0, 0)
        )
        guard withUnsafePointer(to: addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(socket, $0, socklen_t(MemoryLayout<sockaddr>.size))
            }
        } == 0 else { throw OAuthFlow.OAuthError.noFreePort }
        guard Darwin.listen(socket, 1) == 0 else { throw OAuthFlow.OAuthError.noFreePort }
        var out_addr = sockaddr_in()
        var out_len = socklen_t(MemoryLayout<sockaddr>.size)
        let rc = withUnsafeMutablePointer(to: &out_addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(socket, $0, &out_len)
            }
        }
        guard rc == 0 else { throw OAuthFlow.OAuthError.noFreePort }
        return UInt16(bigEndian: out_addr.sin_port)
    }

    static let scopes = [
        "https://www.googleapis.com/auth/googlehealth.activity_and_fitness.readonly",
        "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
        "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
        "https://www.googleapis.com/auth/googlehealth.profile.readonly",
    ]

    static func refresh(clientID: String, clientSecret: String, refreshToken: String) async throws -> Token {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = "client_id=\(clientID.urlEncode())&client_secret=\(clientSecret.urlEncode())&grant_type=refresh_token&refresh_token=\(refreshToken.urlEncode())".data(using: .utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw OAuthFlow.OAuthError.refreshFailed
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let access = json?["access_token"] as? String,
              let refresh = json?["refresh_token"] as? String else {
            throw OAuthFlow.OAuthError.refreshFailed
        }
        return Token(access: access, refresh: refresh)
    }

    enum OAuthError: LocalizedError {
        case noFreePort
        case exchangeFailed(String)
        case refreshFailed
        case callbackTimedOut
        case badCallbackURL

        var errorDescription: String? {
            switch self {
            case .noFreePort: return "Could not find a free local port"
            case .exchangeFailed(let d): return "Token exchange failed: \(d)"
            case .refreshFailed: return "Token refresh failed"
            case .callbackTimedOut: return "Auth timed out — no callback arrived"
            case .badCallbackURL: return "Got a malformed callback URL"
            }
        }
    }
}

private extension String {
    func urlEncode() -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}

// Minimal local HTTP server that catches the OAuth redirect.
// Uses a raw socket to claim a port, then hands it off to NWListener.
private final class CallbackServer {
    let port: UInt16
    private let listener: NWListener
    private var codePromise: CheckedContinuation<String, Error>?
    private var socket: CInt = -1

    init(port: UInt16) throws {
        self.port = port
        // Reserve the port with a raw socket so NWListener doesn't steal it
        let rawSocket = Darwin.socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard rawSocket >= 0 else { throw OAuthFlow.OAuthError.noFreePort }
        var yes: Int32 = 1
        guard Darwin.setsockopt(rawSocket, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            Darwin.close(rawSocket)
            throw OAuthFlow.OAuthError.noFreePort
        }
        var addr = sockaddr_in(
            sin_len: UInt8(MemoryLayout<sockaddr_in>.size),
            sin_family: UInt8(AF_INET),
            sin_port: 0,
            sin_addr: in_addr(s_addr: inet_addr("127.0.0.1")),
            sin_zero: (0, 0, 0, 0, 0, 0, 0, 0)
        )
        guard withUnsafePointer(to: addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(rawSocket, $0, socklen_t(MemoryLayout<sockaddr>.size))
            }
        } == 0 else { Darwin.close(rawSocket); throw OAuthFlow.OAuthError.noFreePort }
        guard Darwin.listen(rawSocket, 1) == 0 else { Darwin.close(rawSocket); throw OAuthFlow.OAuthError.noFreePort }
        var out_addr = sockaddr_in()
        var out_len: socklen_t = socklen_t(MemoryLayout<sockaddr>.size)
        guard withUnsafeMutablePointer(to: &out_addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(rawSocket, $0, &out_len)
            }
        } == 0 else { Darwin.close(rawSocket); throw OAuthFlow.OAuthError.noFreePort }
        let reservedPort = UInt16(bigEndian: out_addr.sin_port)
        // Hand port to NWListener (use SO_REUSEADDR so listener can bind to same)
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        self.listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: reservedPort)!)
        self.socket = rawSocket  // keep alive until we capture the code

        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state {
                // Port is now taken by listener — safe to close our reservation socket
                if let raw = self?.socket, raw >= 0 {
                    Darwin.close(raw)
                    self?.socket = -1
                }
            }
        }
        listener.start(queue: .main)
    }

    deinit {
        if socket >= 0 { Darwin.close(socket) }
        listener.cancel()
    }

    func captureAuthorizationCode(clientID: String, port: UInt16) async throws -> String {
        let code: String = try await withCheckedThrowingContinuation { continuation in
            codePromise = continuation
            let state = UUID().uuidString
            let scope = OAuthFlow.scopes.joined(separator: " ")

            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = "accounts.google.com"
            comps.path = "/o/oauth2/v2/auth"
            comps.queryItems = [
                URLQueryItem(name: "client_id", value: clientID),
                URLQueryItem(name: "redirect_uri", value: "http://127.0.0.1:\(port)/callback"),
                URLQueryItem(name: "response_type", value: "code"),
                URLQueryItem(name: "scope", value: scope),
                URLQueryItem(name: "state", value: state),
                URLQueryItem(name: "access_type", value: "offline"),
            ]
            guard let url = comps.url else {
                continuation.resume(throwing: OAuthFlow.OAuthError.badCallbackURL)
                return
            }
            print("[oauth] opening: \(url.absoluteString)")
            NSWorkspace.shared.open(url)
            print("[oauth] opened browser, waiting for callback on :\(port)...")
            // safety: give up after 5 minutes
            DispatchQueue.main.asyncAfter(deadline: .now() + 300) { [weak self] in
                self?.codePromise?.resume(throwing: OAuthFlow.OAuthError.callbackTimedOut)
                self?.codePromise = nil
            }
        }
        return code
    }

    private func handleRequest(_ request: String, connection: NWConnection) {
        // GET /callback?code=...&state=...
        guard let line = request.split(separator: "\r\n").first,
              let urlPart = line.split(separator: " ").dropFirst().first else {
            close(connection); return
        }
        var comps = URLComponents(string: String(urlPart))
        comps?.scheme = "http"
        comps?.host = "127.0.0.1"
        guard let url = comps?.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let code = items.first(where: { $0.name == "code" })?.value else {
            respond(connection, status: 404, body: "missing code")
            close(connection)
            return
        }
        let body = "You can close this tab and return to HealthBar."
        respond(connection, status: 200, body: body)
        codePromise?.resume(returning: code)
        codePromise = nil
    }

    private func respond(_ connection: NWConnection, status: Int, body: String) {
        let resp = "HTTP/1.1 \(status)\r\nContent-Type: text/plain\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: resp.data(using: .utf8), completion: .contentProcessed { _ in })
        close(connection)
    }

    private func close(_ connection: NWConnection) {
        connection.cancel()
    }
}