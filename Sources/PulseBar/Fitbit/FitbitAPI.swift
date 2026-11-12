import Foundation

// Thin wrapper over the Fitbit Web API v2 that we need for the widget.
// Token refresh happens automatically when the access token is rejected.
final class FitbitAPI {

    struct Today {
        var steps: Int
        var stepsGoal: Int
        var calories: Int
        var distanceKM: Double
        var activeMinutes: Int
    }

    private var access: String
    private var refresh: String
    private var clientID: String { UserDefaults.standard.string(forKey: "fitbitClientID") ?? "" }

    private let base = "https://api.fitbit.com/1"
    private let session: URLSession

    init() {
        access = ""
        refresh = ""
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        session = URLSession(configuration: cfg)
    }

    func setToken(_ token: OAuthFlow.Token) {
        access = token.access
        refresh = token.refresh
    }

    func today() async throws -> Today {
        let json = try await get("/user/-/activities/date/today.json")
        let summary = json["summary"] as? [String: Any] ?? [:]
        let goals = summary["goals"] as? [String: Any] ?? [:]

        var activeMinutes = 0
        let zones = summary["heartRateZones"] as? [[String: Any]] ?? []
        for zone in zones {
            let name = zone["name"] as? String ?? ""
            if ["Fat Burn", "Cardio", "Peak"].contains(name) {
                activeMinutes += zone["minutes"] as? Int ?? 0
            }
        }

        let distance = summary["distances"] as? [[String: Any]] ?? []
        let km = distance.first { ($0["activity"] as? String) == "total" }
            .flatMap { $0["distance"] as? Double } ?? 0

        return Today(
            steps: summary["steps"] as? Int ?? 0,
            stepsGoal: goals["steps"] as? Int ?? 10_000,
            calories: summary["caloriesOut"] as? Int ?? 0,
            distanceKM: km,
            activeMinutes: activeMinutes
        )
    }

    // Steps bucketed per hour (aggregated from 15-min intraday data).
    func intradaySteps() async throws -> [Int] {
        let json = try await get("/user/-/activities/steps/date/today/1d/15min.json")
        let intraday = json["activities-steps-intraday"] as? [String: Any]
        let dataset = intraday?["dataset"] as? [[String: Any]] ?? []
        var perHour = Array(repeating: 0, count: 24)
        for item in dataset {
            guard let time = item["time"] as? String,
                  let value = item["value"] as? Int,
                  let hour = Int(time.prefix(2)), hour < 24 else { continue }
            perHour[hour] += value
        }
        return perHour
    }

    func heart() async throws -> Int? {
        let json = try await get("/user/-/activities/heart/date/today/1d.json")
        let summary = json["summary"] as? [String: Any] ?? [:]
        return summary["restingHeartRate"] as? Int
    }

    // Returns minutes asleep for the last night, nil if no data yet.
    func sleep() async throws -> Int? {
        let json = try await get("/1.2/user/-/sleep/date/today.json")
        let summary = json["summary"] as? [String: Any] ?? [:]
        guard let minutes = summary["totalMinutesAsleep"] as? Int, minutes > 0 else {
            return nil
        }
        return minutes
    }

    private func get(_ path: String) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: base + path)!)
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 401 {
            try await refreshToken()
            var retry = URLRequest(url: URL(string: base + path)!)
            retry.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
            let (data2, resp2) = try await session.data(for: retry)
            try ensureOK(resp2, data2)
            return try JSONSerialization.jsonObject(with: data2) as? [String: Any] ?? [:]
        }
        try ensureOK(resp, data)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func refreshToken() async throws {
        let token = try await OAuthFlow.refresh(clientID: clientID, refreshToken: refresh)
        access = token.access
        refresh = token.refresh
        Keychain.write("fitbit-token", token.raw)
    }

    private func ensureOK(_ resp: URLResponse, _ data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    enum APIError: LocalizedError {
        case http(Int, String)

        var errorDescription: String? {
            switch self {
            case .http(let code, let body):
                return "Fitbit API error \(code): \(String(body.prefix(200)))"
            }
        }
    }
}