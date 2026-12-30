import SwiftUI

// Color-coded health ring — green when on track, amber when lagging.
struct ProgressRing: View {
    let progress: Double
    let value: String
    let label: String

    private var color: Color {
        switch progress {
        case ..<0.5: return .red
        case ..<0.8: return .orange
        default: return .green
        }
    }

    var body: some View {
        ZStack {
            // outer track
            Circle()
                .stroke(
                    color.opacity(0.12),
                    lineWidth: 10
                )
            // filled arc
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(
                    AngularGradient(
                        colors: [color.opacity(0.5), color],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: progress)
        }
        .frame(width: 88, height: 88)
        .overlay {
            VStack(spacing: 0) {
                Text(value)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
            }
        }
    }
}

// Small stat card — icon + value + label.
struct StatCard: View {
    let icon: String
    let tint: Color
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                Text(label)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// 7-day step bars — green gradient, today highlighted.
struct WeekBarsView: View {
    let values: [Int]

    private var dayLabels: [String] {
        let cal = Calendar.current
        let syms = cal.veryShortWeekdaySymbols
        let today = cal.component(.weekday, from: Date()) - 1
        return (0..<7).map {
            let idx = (today - 6 + $0) % 7
            let w = idx < 0 ? idx + 7 : idx
            return syms[w]
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let peak = max(values.max() ?? 1, 1)
                let stepW = geo.size.width / CGFloat(values.count)
                Path { path in
                    for (i, v) in values.enumerated() {
                        let h = max(CGFloat(v) / CGFloat(peak), 0.03) * geo.size.height
                        let r = CGRect(
                            x: CGFloat(i) * stepW + 2,
                            y: geo.size.height - h,
                            width: max(stepW - 4, 1),
                            height: h
                        )
                        path.addRoundedRect(in: r, cornerSize: CGSize(width: 2, height: 2))
                    }
                }
                .fill(
                    LinearGradient(
                        colors: (0..<7).map { i -> Color in
                            i == 6 ? Color.green : Color.green.opacity(0.35)
                        },
                        startPoint: .bottom,
                        endPoint: .top
                    )
                )
            }
            .frame(height: 52)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(dayLabels[i])
                        .font(.system(size: 9, weight: i == 6 ? .bold : .regular))
                        .foregroundStyle(i == 6 ? .green : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// Loading skeleton rows.
struct SkeletonRow: View {
    let height: CGFloat
    var body: some View {
        Capsule()
            .fill(.quinary)
            .frame(height: height)
            .overlay {
                LinearGradient(
                    colors: [.white.opacity(0.6), .white.opacity(0.1), .white.opacity(0.6)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 60, height: height)
                .offset(x: -60)
                .clipShape(Capsule())
                .animation(.linear(duration: 1.2).repeatForever(autoreverses: false), value: Date().timeIntervalSinceReferenceDate)
            }
    }
}

// Main content view.
struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(spacing: 14) {
            header
            if state.connected {
                if state.loading {
                    loadingView
                } else {
                    dashboard
                    if let err = state.error {
                        Text(err)
                            .font(.caption2)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .padding(.top, -2)
                    }
                }
                if state.tipBusy { ProgressView().controlSize(.small) }
            } else {
                disconnectedView
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(14)
        .frame(width: 340)
        .popover(isPresented: $state.showSettings, arrowEdge: .bottom) {
            SettingsView().environmentObject(state)
        }
    }

    // ── Header ──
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

    // ── Dashboard ──
    private var dashboard: some View {
        VStack(spacing: 16) {
            // Progress row: steps ring + stat cards
            HStack(spacing: 12) {
                ProgressRing(
                    progress: state.stepsGoal > 0 ? Double(state.steps) / Double(state.stepsGoal) : 0,
                    value: "\(state.steps)",
                    label: "of \(state.stepsGoal)"
                )
                VStack(alignment: .leading, spacing: 8) {
                    StatIcon(icon: "bolt.fill", tint: .yellow, value: state.activeMinutes.map { "\($0) min" } ?? "–", label: "active")
                    StatIcon(icon: "heart.fill", tint: .pink, value: state.restingHR.map { "\($0) bpm" } ?? "–", label: "resting HR")
                    StatIcon(icon: "moon.stars.fill", tint: .indigo, value: state.sleepMinutes.map { String(format: "%.1f h", Double($0) / 60) } ?? "–", label: "sleep")
                }
            }
            .frame(maxWidth: .infinity)

            // 7-day chart
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Last 7 days")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    let total = state.stepsPerDay.reduce(0, +)
                    if total > 0 {
                        Text("\(total) steps total")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                WeekBarsView(values: state.stepsPerDay)
            }

            // Coach
            coach

            // Chat
            chat
        }
    }

    // ── Loading ──
    private var loadingView: some View {
        VStack(spacing: 10) {
            SkeletonRow(height: 88)
            SkeletonRow(height: 18)
            SkeletonRow(height: 18)
            SkeletonRow(height: 52)
            SkeletonRow(height: 18)
            SkeletonRow(height: 18)
        }
        .padding(.vertical, 8)
    }

    // ── Disconnected ──
    private var disconnectedView: some View {
        VStack(spacing: 12) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text("Not connected")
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
            Button(state.loading ? "Connecting…" : "Connect") {
                state.connect()
            }
            .disabled(state.loading)
            .buttonStyle(.borderedProminent)
            .tint(.green)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }

    // ── Coach ──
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
                Text("Add an API key in settings.")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text("Thinking…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // ── Chat ──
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
                    .frame(maxHeight: 140)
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

    // ── Footer ──
    private var footer: some View {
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