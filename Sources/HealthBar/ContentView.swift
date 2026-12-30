import SwiftUI

// Design tokens — see DESIGN.md ("One Blue Rule": one accent for all normal scores)
private let hbAccent = Color(red: 0.36, green: 0.42, blue: 0.97)
private let hbCanvas = Color(red: 0.98, green: 0.98, blue: 0.97)

// Progress ring — NO grey track, just accent arc (Ring Stats principle)
struct ProgressRing: View {
    let progress: Double
    let value: String
    let label: String
    let color: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.12), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.5), color], center: .center),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.5), value: progress)
        }
        .frame(width: 120, height: 120)
        .overlay {
            VStack(spacing: 0) {
                Text(value)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// Stat row — icon, value, label
struct StatRow: View {
    let icon: String
    let tint: Color
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// 7-day bars
struct WeekBars: View {
    let values: [Int]
    var isSleep = false

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                if values.isEmpty {
                    Text("—")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    Path { p in
                        let peak = max(values.max() ?? 1, 1)
                        let w = geo.size.width / 7
                        for (i, v) in values.enumerated() {
                            let h = max(CGFloat(v) / CGFloat(peak), 0.05) * geo.size.height
                            let rect = CGRect(x: CGFloat(i) * w + 2, y: geo.size.height - h, width: w - 4, height: h)
                            p.addRoundedRect(in: rect, cornerSize: CGSize(width: 2, height: 2))
                        }
                    }
                    .fill(
                        LinearGradient(
                            colors: (0..<7).map { i -> Color in i == 6 ? hbAccent : hbAccent.opacity(0.35) },
                            startPoint: .bottom, endPoint: .top
                        )
                    )
                }
            }
                .frame(height: 48)
            if !values.isEmpty {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 2) {
                            Text(values[i].formatted())
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                            Text(daysLabel[i])
                                .font(.system(size: 10))
                                .foregroundStyle(i == 6 ? hbAccent : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            if !values.isEmpty {
                Text(isSleep ? "min" : "steps")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
        }
    }

    var daysLabel: [String] {
        let syms = Calendar.current.veryShortWeekdaySymbols
        let today = Calendar.current.component(.weekday, from: Date()) - 1
        return (0..<7).map {
            let idx = (today - 6 + $0) % 7
            return syms[idx < 0 ? idx + 7 : idx]
        }
    }
}

// Skeleton loading
struct SkeletonRow: View {
    let height: CGFloat
    var body: some View {
        Capsule()
            .fill(.quaternary)
            .frame(height: height)
            .overlay {
                LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1), .white.opacity(0.6)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 60, height: height)
                    .offset(x: -60)
                    .animation(.linear(duration: 1.2).repeatForever(), value: Date().timeIntervalSinceReferenceDate)
            }
    }
}

// Main view — clean layout per spec
struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 16) {
            header
            if state.connected {
                if state.loading {
                    loadingView
                } else {
                    dashboard
                    coach
                    chat
                }
            } else {
                disconnected
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 380)
    }

    private var header: some View {
        HStack {
            if let lastSync = state.lastSynced, lastSync < Date() - 600 {
                Text("Updated \(Int(Date().timeIntervalSince(lastSync) / 60))m ago")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if state.loading {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    Task {
                        await state.refresh()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .disabled(state.loading)
            }
        }
    }

    private var dashboard: some View {
        VStack(spacing: 12) {
            // Ring + stats row
            HStack(spacing: 12) {
                ProgressRing(
                    progress: state.stepsGoal > 0 ? Double(state.steps) / Double(state.stepsGoal) : 0,
                    value: "\(state.steps)",
                    label: "of \(state.stepsGoal)",
                    color: stepColor
                )
                VStack(alignment: .leading, spacing: 10) {
                    StatRow(icon: "bolt.fill", tint: .yellow, value: state.activeMinutes.map { "\($0) min" } ?? "–", label: "active")
                    StatRow(icon: "heart.fill", tint: .pink, value: state.restingHR.map { "\($0) bpm" } ?? "–", label: "resting HR")
                    StatRow(icon: "moon.stars.fill", tint: .indigo, value: state.sleepMinutes.map { let m = $0; return "\(Int(m/60))h\(m%60 > 0 ? " \(m%60)min" : "")" } ?? "–", label: "sleep")
                    if let age = state.age {
                        StatRow(icon: "person.fill", tint: .gray, value: "\(age)", label: "age")
                    }
                }
            }

            // 7-day charts
            if !state.stepsPerDay.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Steps (last 7 days)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    WeekBars(values: state.stepsPerDay)
                }
            }

            if !state.sleepPerDay.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sleep (last 7 days)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    WeekBars(values: state.sleepPerDay, isSleep: true)
                }
            }
        }
    }

    private var stepColor: Color {
        guard state.stepsGoal > 0 else { return hbAccent }
        let p = Double(state.steps) / Double(state.stepsGoal)
        switch p {
        case 0.8...: return .green
        case 0.5..<0.8: return .yellow
        default: return .red
        }
    }

    private var loadingView: some View {
        VStack(spacing: 10) {
            SkeletonRow(height: 120)
            SkeletonRow(height: 18)
            SkeletonRow(height: 48)
            SkeletonRow(height: 48)
        }
    }

    private var disconnected: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.circle")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("Connect HealthBar")
                .font(.headline)
            if let error = state.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            Button(state.loading ? "Connecting…" : "Connect") {
                state.connect()
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }

    private var coach: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Coach", systemImage: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(hbAccent)
                Spacer()
                if let tip = state.tip, !tip.isEmpty, !state.tipBusy {
                    Button("New tip") {
                        state.refreshTip(force: true)
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(hbAccent)
                }
            }
            if let tip = state.tip, !tip.isEmpty {
                Text(tip)
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .padding(10)
                    .background(hbAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            } else if state.tip != nil {
                Text("Add an API key in settings.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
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
                    .frame(maxHeight: 120)
                    .onChange(of: state.chat.count) { _ in
                        if let last = state.chat.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                TextField("Ask coach…", text: $state.chatInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit { state.sendChat() }
                    .disabled(state.chatBusy)
                Button {
                    state.sendChat()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(state.chatInput.isEmpty ? .secondary : hbAccent)
                }
                .disabled(state.chatInput.isEmpty || state.chatBusy)
            }
            .padding(6)
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

private struct ChatBubble: View {
    let msg: ChatMessage
    var body: some View {
        HStack {
            if msg.role == "user" { Spacer() }
            Text(msg.text)
                .font(.system(size: 11))
                .lineSpacing(1.5)
                .padding(6)
                .background(msg.role == "user" ? hbAccent.opacity(0.15) : .secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            if msg.role == "assistant" { Spacer() }
        }
    }
}
