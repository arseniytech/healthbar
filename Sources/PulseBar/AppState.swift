import Foundation
import SwiftUI

// Single source of truth for the popover UI.
@MainActor
final class AppState: ObservableObject {

    @Published var connected = false
    @Published var loading = false
    @Published var error: String?

    @Published var steps = 0
    @Published var stepsGoal = 10_000
    @Published var calories: Int?
    @Published var distanceKM: Double?
    @Published var activeMinutes: Int?
    @Published var restingHR: Int?

    @Published var stepsPerHour: [Int] = Array(repeating: 0, count: 24)
    @Published var sleepMinutes: Int?

    // Coach
    @Published var tip: String?
    @Published var tipBusy = false
    @Published var askText = ""
    @Published var showSettings = false

    var settings = SettingsStore()

    private let api = FitbitAPI()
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
            do {
                let token = try await OAuthFlow.run(clientID: settings.clientID)
                Keychain.write("fitbit-token", token.raw)
                api.setToken(token)
                connected = true
                await refresh()
            } catch {
                self.error = "Fitbit auth failed: \(error.localizedDescription)"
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
        do {
            let day = try await api.today()
            steps = day.steps
            stepsGoal = day.stepsGoal > 0 ? day.stepsGoal : 10_000
            calories = day.calories
            distanceKM = day.distanceKM
            activeMinutes = day.activeMinutes

            let detail = try await api.intradaySteps()
            var perHour = Array(repeating: 0, count: 24)
            for (i, v) in detail.enumerated() where i < 24 {
                perHour[i] = v
            }
            stepsPerHour = perHour

            if let hr = try? await api.heart() {
                restingHR = hr
            }
            if let sleep = try? await api.sleep() {
                sleepMinutes = sleep
            }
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
                    calories: calories,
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