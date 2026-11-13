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
                TextField("OAuth Client ID (Google Cloud)", text: $clientID)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                SecureField("Client secret (Google Cloud)", text: $clientSecret)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                Text("Create an OAuth 2.0 Client ID of type \"Desktop app\" in Google Cloud Console, then allow Google Health API scopes: activity_and_fitness, health_metrics_and_measurements, sleep (readonly). The secret is in the downloaded credentials JSON (client_secret).")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if state.connected {
                    Button("Reconnect", role: .destructive) {
                        state.disconnect()
                    }
                }
            } header: {
                Text("Google Health")
            }
            Section {
                TextField("API base URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                TextField("Model", text: $model)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                SecureField("API key (stays on this Mac)", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
            } header: {
                Text("Coach (LLM)")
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