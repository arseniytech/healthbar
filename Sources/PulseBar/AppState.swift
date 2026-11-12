import Foundation
import SwiftUI

// Single source of truth for the popover UI.
@MainActor
final class AppState: ObservableObject {

    @Published var connected = false
    @Published var loading = false
    @Published var error: String?
    @Published var needsLink = false

    @Published var steps = 0
    @Published var stepsGoal = 10_000
    @Published var activeMinutes: Int?
    @Published var restingHR: Int?

    @Published var stepsPerHour: [Int] = Array(repeating: 0, count: 24)
    @Published var sleepMinutes: Int?

    // Coach
    @Published var tip: String?
    @Published var tipBusy = false
    @Published var showSettings = false

    var settings = SettingsStore()

    private let api = HealthAPI()
    private let coach = Coach()

    func startup() {
        settings.load()
        if settings.clientID == "" {
            showSettings = true
            return
        }
        guard let raw = Keychain.read("fitbit-token"),
              let token = OAuthFlow.Token.parse(raw) else {
            connected = false
            return
        }
        api.setToken(token)
        connected = true
        Task { await refresh() }
    }

    func connect() {
        Task {
            loading = true
            error = nil
            needsLink = false
            do {
                let token = try await OAuthFlow.run(clientID: settings.clientID)
                Keychain.write("fitbit-token", token.raw)
                api.setToken(token)
                connected = true
                do {
                    try await api.verify()
                } catch {
                    // account linked check happens below on first data call too
                }
                await refresh()
            } catch {
                self.error = "Auth failed: \(error.localizedDescription)"
            }
            loading = false
        }
    }

    func disconnect() {
        Keychain.delete("fitbit-token")
        connected = false
        steps = 0
        tip = nil
    }

    func refresh() async {
        loading = true
        error = nil
        needsLink = false
        do {
            try await api.verify()
            let detail = try await api.stepsToday()
            steps = detail.reduce(0, +)
            stepsPerHour = detail
            activeMinutes = try await api.activeMinutes()
            restingHR = try await api.restingHR()
            sleepMinutes = try await api.sleepMinutes()
        } catch HealthAPI.APIError.notLinked {
            needsLink = true
            error = "Your Google account is not linked to Google Health. Open the link below and sign in with the same Google account you use in the Google Health app."
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    func refreshTip(force: Bool) {
        tipBusy = true
        Task {
            do {
                tip = try await coach.tip(payload: CoachPayload(
                    steps: steps,
                    goal: stepsGoal,
                    activeMinutes: activeMinutes,
                    restingHR: restingHR,
                    sleepMinutes: sleepMinutes,
                    stepsPerHour: stepsPerHour,
                    hour: Calendar.current.component(.hour, from: Date())
                ), force: force, settings: settings)
            } catch {
                self.error = "Coach failed: \(error.localizedDescription)"
            }
            tipBusy = false
        }
    }
}