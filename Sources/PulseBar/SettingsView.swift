import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var clientID = ""
    @State private var clientSecret = ""
    @State private var baseURL = ""
    @State private var model = ""
    @State private var apiKey = ""
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                TextField("Client ID (Google Cloud)", text: $clientID)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                SecureField("Client secret", text: $clientSecret)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                Text("OAuth 2.0 Desktop app in Google Cloud Console. Scopes: activity_and_fitness, health_metrics_and_measurements, sleep, profile (all readonly).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if state.connected {
                    Button("Reconnect") {
                        state.disconnect()
                    }
                    .tint(.red)
                }
            } header: {
                Text("Google Health")
            }
            Section {
                TextField("API base URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                TextField("Model name", text: $model)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                SecureField("API key", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                Text("OpenAI-compatible (Gemini, DeepSeek, Ollama…). Key stays on this Mac.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Coach")
            }
            HStack {
                if saved {
                    Label("Saved", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
                Spacer()
                Button("Save") { save() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .onAppear {
            clientID = state.settings.clientID
            clientSecret = state.settings.clientSecret
            baseURL = state.settings.baseURL
            model = state.settings.model
            apiKey = state.settings.apiKey
        }
    }

    private func save() {
        state.settings.clientID = clientID.trimmingCharacters(in: .whitespaces)
        state.settings.clientSecret = clientSecret.trimmingCharacters(in: .whitespaces)
        state.settings.baseURL = baseURL.trimmingCharacters(in: .whitespaces)
        state.settings.model = model.trimmingCharacters(in: .whitespaces)
        state.settings.apiKey = apiKey.trimmingCharacters(in: .whitespaces)
        saved = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            saved = false
            state.showSettings = false
        }
    }
}