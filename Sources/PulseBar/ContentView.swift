import SwiftUI

struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 14) {
            header
            if state.connected {
                stats
                stepsChart
                coach
                if state.loading { ProgressView().controlSize(.small) }
                if let error = state.error {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            } else {
                disconnected
            }
            Spacer(minLength: 0)
            HStack {
                Button(action: { state.showSettings = true }) {
                    Image(systemName: "gearshape")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                Spacer()
                Label("PulseBar", systemImage: "heart.fill")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 340)
        .popover(isPresented: $state.showSettings, arrowEdge: .bottom) {
            SettingsView().environmentObject(state)
        }
        .onAppear { state.startup() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(Date().formatted(date: .abbreviated, time: .omitted))
                    .font(.headline)
            }
            Spacer()
            if state.tipBusy {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var stats: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RingView(
                    progress: state.stepsGoal > 0 ? Double(state.steps) / Double(state.stepsGoal) : 0,
                    color: .green,
                    size: 92,
                    lineWidth: 9
                )
                VStack(spacing: 0) {
                    Text("\(state.steps)")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("of \(state.stepsGoal)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                StatIcon(
                    icon: "bolt.fill",
                    tint: .yellow,
                    value: state.activeMinutes.map { "\($0) min" } ?? "–",
                    label: "active"
                )
                StatIcon(
                    icon: "heart.fill",
                    tint: .pink,
                    value: state.restingHR.map { "\($0) bpm" } ?? "–",
                    label: "resting HR"
                )
                StatIcon(
                    icon: "moon.stars.fill",
                    tint: .indigo,
                    value: state.sleepMinutes.map { String(format: "%.1f h", Double($0) / 60) } ?? "–",
                    label: "sleep"
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var stepsChart: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Steps by hour")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(state.stepsPerHour.reduce(0, +)) total")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            HourBarsView(values: state.stepsPerHour)
                .frame(height: 44)
        }
    }

    private var coach: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Coach", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.indigo)
                Spacer()
                if let tip = state.tip, !tip.isEmpty {
                    Button("New tip") { state.refreshTip(force: true) }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(.indigo)
                }
            }
            if let tip = state.tip, !tip.isEmpty {
                Text(tip)
                    .font(.callout)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            } else if state.tip != nil {
                Text("Add an API key in settings to unlock the coach.")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Thinking about your day…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var disconnected: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text("Not connected to Google Health")
                .font(.headline)
            if let error = state.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(4)
                    .multilineTextAlignment(.center)
            }
            if state.needsLink, let url = URL(string: "https://fitbit.google.com/auth/signup") {
                Link("Link my Google account", destination: url)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Button(state.loading ? "Connecting…" : "Connect Google Health") {
                state.connect()
            }
            .disabled(state.loading)
            .buttonStyle(.borderedProminent)
            .tint(.green)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }
}

private struct StatIcon: View {
    let icon: String
    let tint: Color
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Text(label)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
    }
}