import Foundation

// Lightweight settings: fitbit client id + LLM endpoint. The API key
// itself never touches UserDefaults, only the Keychain.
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
        get { Keychain.read("llm-key") ?? "" }
        set { Keychain.write("llm-key", newValue) }
    }

    func load() {}
}