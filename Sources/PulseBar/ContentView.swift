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
                chat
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
            if state.loading {
                ProgressView().controlSize(.small).padding(.trailing, 6)
            } else {
                Button(action: { state.manualRefresh() }) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Sync now")
                .padding(.trailing, 6)
            }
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
private var chat: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !state.chat.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(state.chat) { msg in
                                ChatBubble(msg: msg)
                            }
                        }
                    }
                    .frame(maxHeight: 150)
                    .onChange(of: state.chat.count) { _ in
                        if let last = state.chat.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                TextField("Ask your coach…", text: $state.chatInput)
                    .textFieldStyle(.plain)
                    .font(.callout)
                    .onSubmit { state.sendChat() }
                    .disabled(state.chatBusy)
                Button(action: { state.sendChat() }) {
                    Image(systemName: "paperplane.fill")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(state.chatInput.isEmpty ? Color.secondary : Color.indigo)
                .disabled(state.chatInput.isEmpty || state.chatBusy)
            }
            .padding(8)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
            if state.chatBusy {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Coach is typing…")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct ChatBubble: View {
    let msg: ChatMessage

    var body: some View {
        HStack {
            if msg.role == "user" {
                Spacer(minLength: 24)
            }
            Text(msg.text)
                .font(.caption)
                .lineSpacing(1.5)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    msg.role == "user"
                        ? Color.indigo.opacity(0.15)
                        : Color.gray.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 8)
                )
            if msg.role == "assistant" {
                Spacer(minLength: 24)
            }
        }
        .frame(maxWidth: .infinity, alignment: msg.role == "user" ? .trailing : .leading)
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