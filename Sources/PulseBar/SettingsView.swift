import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @State private var clientID = ""
    @State private var baseURL = ""
    @State private var model = ""
    @State private var apiKey = ""
    @State private var saved = false

    var body: some View {
        Form {
            Section("Fitbit") {
                TextField("Client ID (dev.fitbit.com)", text: $clientID)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospaced())
                if state.connected {
                    Button("Disconnect", role: .destructive) {
                        state.disconnect()
                    }
                }
            }
            Section("Coach (LLM)") {
                TextField("API base URL", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                TextField("Model", text: $model)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
                SecureField("API key (stays on this Mac)", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout)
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
            baseURL = state.settings.baseURL
            model = state.settings.model
            apiKey = state.settings.apiKey
        }
    }

    private func save() {
        state.settings.clientID = clientID.trimmingCharacters(in: .whitespaces)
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