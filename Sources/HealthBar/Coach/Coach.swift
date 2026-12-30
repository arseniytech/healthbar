import Foundation

struct CoachPayload {
    var steps: Int
    var goal: Int
    var activeMinutes: Int?
    var restingHR: Int?
    var sleepMinutes: Int?
    var stepsPerHour: [Int]
    var age: Int?
    var weightKg: Double?
    var heightCm: Double?
    var bodyFat: Double?
    var hour: Int
}

// The little AI coach. Any OpenAI-compatible endpoint works (Gemini,
// DeepSeek, local Ollama...). Tips are cached for 15 minutes so opening
// the popover doesn't hammer the API; the chat is never cached.
final class Coach {

    private struct CacheEntry: Codable {
        let tip: String
        let date: Date
    }

    private let ttl: TimeInterval = 15 * 60

    func tip(payload: CoachPayload, force: Bool, settings: SettingsStore) async throws -> String? {
        let apiKey = Secrets.read("llm-key") ?? ""
        guard !apiKey.isEmpty else { return nil }

        let cacheKey = "\(payload.hour)-\(payload.steps)-\(payload.goal)"
        if !force, let cached = loadCache(cacheKey), Date().timeIntervalSince(cached.date) < ttl {
            return cached.tip
        }

        let text = try await complete(
            settings: settings,
            apiKey: apiKey,
            system: Self.systemPrompt + "\n\n" + Self.snapshot(payload),
            user: "Write the tip.",
            maxTokens: 220,
            temperature: 0.8
        )
        saveCache(cacheKey, text)
        return text
    }

    func chat(payload: CoachPayload, history: [ChatMessage], settings: SettingsStore) async -> String {
        let apiKey = Secrets.read("llm-key") ?? ""
        guard !apiKey.isEmpty else {
            return "Add an API key in settings to unlock the coach."
        }
        do {
            let turns = history.suffix(14).map { ["role": $0.role, "content": $0.text] }
            return try await complete(
                settings: settings,
                apiKey: apiKey,
                system: Self.systemPrompt + "\n\nHere is the user's current day snapshot:\n" + Self.snapshot(payload),
                user: turns,
                maxTokens: 400,
                temperature: 0.9
            )
        } catch {
            return "Sorry, the coach hit an error: \(error.localizedDescription)"
        }
    }

    private static let systemPrompt = """
    You are the coach inside a Mac menu bar widget called HealthBar. You coach \
    this ONE person through their day with their tracker data. \
    You get a compact snapshot of their Google Health day plus who they are. \
    Write ONE short tip, 1-3 sentences, friendly, specific and actionable. \
    Reference the actual numbers where it helps. Make it personal: use age, \
    body metrics and the time of day to tailor the advice, but without being \
    creepy. Never invent data that is not in the snapshot. No emoji, no \
    markdown. Do not claim to be a doctor; keep health advice practical.
    """

    private static func snapshot(_ p: CoachPayload) -> String {
        let sleeping = p.sleepMinutes.map { "\($0) min asleep last sleep" } ?? "no sleep data yet"
        let active = p.activeMinutes.map { "\($0) active min" } ?? "n/a"
        let heart = p.restingHR.map { "\($0) bpm resting" } ?? "n/a"
        let profile = [
            p.age.map { "\($0) years old" },
            p.weightKg.map { String(format: "%.1f kg", $0) },
            p.heightCm.map { String(format: "%.0f cm", $0) },
            p.bodyFat.map { String(format: "%.0f%% body fat", $0) },
        ].compactMap { $0 }

        let busiest = p.stepsPerHour.enumerated().max { $0.element < $1.element }
        let busiestDesc = busiest.map { "busiest hour was \($0.offset):00 (\($0.element) steps)" } ?? "no intraday data"

        return """
        User profile: \(profile.isEmpty ? "unknown (user hasn't set it yet)" : profile.joined(separator: ", "))
        Local time: \(p.hour):00
        Steps: \(p.steps) / \(p.goal) goal (\(p.goal > 0 ? String(Int(Double(p.steps) / Double(p.goal) * 100)) : "0")%)
        Active minutes: \(active)
        Resting HR: \(heart)
        Sleep: \(sleeping)
        \(busiestDesc)
        """
    }

    private func complete(
        settings: SettingsStore,
        apiKey: String,
        system: String,
        user: String,
        maxTokens: Int,
        temperature: Double
    ) async throws -> String {
        try await complete(
            settings: settings,
            apiKey: apiKey,
            system: system,
            user: [["role": "user", "content": user]],
            maxTokens: maxTokens,
            temperature: temperature
        )
    }

    private func complete(
        settings: SettingsStore,
        apiKey: String,
        system: String,
        user: [[String: Any]],
        maxTokens: Int,
        temperature: Double
    ) async throws -> String {
        var req = URLRequest(url: URL(string: settings.baseURL + "/chat/completions")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var messages: [[String: Any]] = [["role": "system", "content": system]]
        messages.append(contentsOf: user)

        let body: [String: Any] = [
            "model": settings.model,
            "max_tokens": maxTokens,
            "temperature": temperature,
            "messages": messages,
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
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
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