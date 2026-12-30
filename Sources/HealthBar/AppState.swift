import Foundation
import SwiftUI

// Single source of truth for the popover UI.
@MainActor
final class AppState: ObservableObject {

    @Published var connected = false
    @Published var loading = false
    @Published var error: String?
    @Published var lastSynced: Date?
    @Published var needsLink = false

    @Published var steps = 0
    @Published var stepsGoal = 10_000
    @Published var activeMinutes: Int?
    @Published var restingHR: Int?

    @Published var stepsPerHour: [Int] = Array(repeating: 0, count: 24)
    @Published var stepsPerDay: [Int] = []
    @Published var sleepPerDay: [Int] = []
    @Published var sleepMinutes: Int?

    // Profile / personalisation
    @Published var age: Int?
    @Published var weightKg: Double?
    @Published var heightCm: Double?
    @Published var bodyFat: Double?

    // Coach
    @Published var tip: String?
    @Published var tipBusy = false
    @Published var showSettings = false

    // Chat
    @Published var chat: [ChatMessage] = []
    @Published var chatInput = ""
    @Published var chatBusy = false

    var settings = SettingsStore()

    private let api = HealthAPI()
    private let coach = Coach()
    private var lastAutoRefresh: Date?
    private var syncTimer: Timer?

    func startup() {
        settings.load()
        if settings.clientID == "" {
            showSettings = true
            return
        }
        Task {
            let raw = Secrets.read("fitbit-token")
            print("[startup] secrets read done, has token=\(raw != nil)")
            guard let raw,
                  let token = OAuthFlow.Token.parse(raw) else {
                connected = false
                return
            }
            api.setToken(token)
            connected = true
            print("[startup] token ok, refreshing...")
            await refresh()
            startSyncTimer()
        }
    }

    func demoMode() {
        steps = 8432
        stepsPerDay = [8432, 6210, 9105, 4500, 11200, 7800, 3200]
        activeMinutes = 342
        restingHR = 62
        sleepMinutes = 441
        age = 27
        weightKg = 72.5
        heightCm = 178
        bodyFat = 14.2
        connected = true
        lastSynced = Date()
    }

    // Keeps widget data fresh in the background (every 10 minutes).
    private func startSyncTimer() {
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            guard let self, self.connected else { return }
            Task { await self.refresh() }
        }
    }

    // Called when the window opens; refreshes at most once a minute.
    func onWindowOpen() {
        if connected, lastAutoRefresh == nil || Date().timeIntervalSince(lastAutoRefresh!) > 60 {
            lastAutoRefresh = Date()
            Task { await refresh() }
        }
        if tip == nil && !tipBusy && connected {
            refreshTip(force: false)
        }
    }

    func manualRefresh() {
        Task { await refresh() }
    }

    func connect() {
        Task {
            loading = true
            error = nil
            needsLink = false
            do {
                let token = try await OAuthFlow.run(clientID: settings.clientID, clientSecret: settings.clientSecret)
                print("[app] token ok")
                Secrets.write("fitbit-token", token.raw)
                api.setToken(token)
                connected = true
                await refresh()
            } catch {
                self.error = "Auth failed: \(error.localizedDescription)"
                print("[app] auth error: \(error)")
            }
            loading = false
        }
    }

    @MainActor
    func connectFromSettings() async {
        loading = true
        error = nil
        needsLink = false
        do {
            let token = try await OAuthFlow.run(clientID: settings.clientID, clientSecret: settings.clientSecret)
            print("[app] token ok")
            Secrets.write("fitbit-token", token.raw)
            api.setToken(token)
            connected = true
            await refresh()
        } catch {
            self.error = "Auth failed: \(error.localizedDescription)"
            print("[app] auth error: \(error)")
        }
        loading = false
    }

    func disconnect() {
        Secrets.delete("fitbit-token")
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
            print("[app] loading steps 7d...")
            stepsPerDay = (try? await api.stepsLast7Days()) ?? []
            print("[app] steps 7d: \(stepsPerDay)")
            sleepPerDay = (try? await api.sleepLast7Days()) ?? []
            print("[app] sleep 7d: \(sleepPerDay)")
            activeMinutes = try await api.activeMinutes()
            restingHR = try await api.restingHR()
            sleepMinutes = try await api.sleepMinutes()
            let profile = try? await api.profile()
            age = profile?.age
            weightKg = profile?.weightKg
            heightCm = profile?.heightCm
            bodyFat = profile?.bodyFat
            print("[app] data: steps=\(steps), hr=\(String(describing: restingHR))")
            lastSynced = Date()
        } catch HealthAPI.APIError.notLinked {
            needsLink = true
            error = "Your Google account is not linked to Google Health. Open the link below and sign in with the same Google account you use in the Google Health app."
        } catch {
            // Token expired (refresh tokens die after 7 days for test apps)
            // Clear stale token so reconnect flow works
            Secrets.delete("fitbit-token")
            connected = false  // MUST be on main actor (AppState is MainActor)
            return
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
                    age: age,
                    weightKg: weightKg,
                    heightCm: heightCm,
                    bodyFat: bodyFat,
                    hour: Calendar.current.component(.hour, from: Date())
                ), force: force, settings: settings)
            } catch {
                self.error = "Coach failed: \(error.localizedDescription)"
            }
            tipBusy = false
        }
    }

    func sendChat() {
        let text = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !chatBusy else { return }
        chatInput = ""
        chat.append(ChatMessage(role: "user", text: text))
        chatBusy = true
        Task {
            let reply = await coach.chat(
                payload: CoachPayload(
                    steps: steps,
                    goal: stepsGoal,
                    activeMinutes: activeMinutes,
                    restingHR: restingHR,
                    sleepMinutes: sleepMinutes,
                    stepsPerHour: stepsPerHour,
                    age: age,
                    weightKg: weightKg,
                    heightCm: heightCm,
                    bodyFat: bodyFat,
                    hour: Calendar.current.component(.hour, from: Date())
                ),
                history: chat,
                settings: settings
            )
            chat.append(ChatMessage(role: "assistant", text: reply))
            chatBusy = false
        }
    }
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: String
    let text: String
}