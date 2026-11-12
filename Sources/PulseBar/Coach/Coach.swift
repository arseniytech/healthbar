import Foundation

struct CoachPayload {
    var steps: Int
    var goal: Int
    var calories: Int?
    var activeMinutes: Int?
    var restingHR: Int?
    var sleepMinutes: Int?
    var stepsPerHour: [Int]
    var hour: Int
}

// The little AI coach. Any OpenAI-compatible endpoint works (OpenAI,
// DeepSeek, local Ollama...). Tips are cached for 15 minutes so opening
// the popover doesn't hammer the API.
final class Coach {

    private struct CacheEntry: Codable {
        let tip: String
        let date: Date
    }

    private let ttl: TimeInterval = 15 * 60

    func tip(payload: CoachPayload, force: Bool, settings: SettingsStore) async throws -> String? {
        guard !settings.apiKey.isEmpty else { return nil }

        let cacheKey = "\(payload.hour)-\(payload.steps)-\(payload.goal)"
        if !force, let cached = loadCache(cacheKey), Date().timeIntervalSince(cached.date) < ttl {
            return cached.tip
        }

        var req = URLRequest(url: URL(string: settings.baseURL + "/chat/completions")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(settings.apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": settings.model,
            "max_tokens": 220,
            "temperature": 0.8,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": Self.userPrompt(payload)],
            ],
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw CoachError.api(String(data: data, encoding: .utf8) ?? "no body")
        }
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = json?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        guard let text = message?["content"] as? String else {
            throw CoachError.api("empty response")
        }

        let tip = text.trimmingCharacters(in: .whitespacesAndNewlines)
        saveCache(cacheKey, tip)
        return tip
    }

    private static let systemPrompt = """
    You are the coach inside a Mac menu bar widget called PulseBar. \
    You get a compact snapshot of the user's Fitbit day and write ONE \
    short tip, 1-3 sentences, friendly, specific and actionable. \
    Reference the actual numbers where it helps. Never invent data that \
    is not in the snapshot. No emoji, no markdown, no "I". You are not \
    a doctor - if health is involved, stay practical.
    """

    private static func userPrompt(_ p: CoachPayload) -> String {
        let sleeping = p.sleepMinutes.map { "\($0) min asleep last sleep" } ?? "no sleep data yet"
        let active = p.activeMinutes.map { "\($0) active min (fat burn+)" } ?? "n/a"
        let heart = p.restingHR.map { "\($0) bpm resting" } ?? "n/a"
        let cal = p.calories.map { "\($0) kcal" } ?? "n/a"

        let busiest = p.stepsPerHour.enumerated().max { $0.element < $1.element }
        let busiestDesc = busiest.map { "busiest hour was \($0.offset):00 (\($0.element) steps)" } ?? "no intraday data"

        return """
        Local time: \(p.hour):00
        Steps: \(p.steps) / \(p.goal) goal (\(p.goal > 0 ? String(Int(Double(p.steps) / Double(p.goal) * 100)) : "0")%)
        Calories: \(cal)
        Active minutes: \(active)
        Resting HR: \(heart)
        Sleep: \(sleeping)
        \(busiestDesc)
        Write the tip.
        """
    }

    private func loadCache(_ key: String) -> CacheEntry? {
        guard let data = UserDefaults.standard.data(forKey: "tipCache-\(key)") else { return nil }
        return try? JSONDecoder().decode(CacheEntry.self, from: data)
    }

    private func saveCache(_ key: String, _ tip: String) {
        guard let data = try? JSONEncoder().encode(CacheEntry(tip: tip, date: Date())) else { return }
        UserDefaults.standard.set(data, forKey: "tipCache-\(key)")
    }

    enum CoachError: LocalizedError {
        case api(String)

        var errorDescription: String? {
            switch self {
            case .api(let detail): return "Coach API: \(detail)"
            }
        }
    }
}