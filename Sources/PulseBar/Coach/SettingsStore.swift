import Foundation

// Lightweight settings: fitbit client id + LLM endpoint. The API key
// itself lives in the local secrets file, never in UserDefaults.
struct SettingsStore {

    var clientID: String {
        get { UserDefaults.standard.string(forKey: "fitbitClientID") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "fitbitClientID") }
    }

    var clientSecret: String {
        get { UserDefaults.standard.string(forKey: "fitbitClientSecret") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "fitbitClientSecret") }
    }

    var baseURL: String {
        get { UserDefaults.standard.string(forKey: "llmBaseURL") ?? "https://api.openai.com/v1" }
        set { UserDefaults.standard.set(newValue, forKey: "llmBaseURL") }
    }

    var model: String {
        get { UserDefaults.standard.string(forKey: "llmModel") ?? "gpt-4o-mini" }
        set { UserDefaults.standard.set(newValue, forKey: "llmModel") }
    }

    var apiKey: String {
        get { Secrets.read("llm-key") ?? "" }
        set { Secrets.write("llm-key", newValue) }
    }

    func load() {}
}