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

// 7-day smooth hills with tooltip
struct WeekBars: View {
    let values: [Int]
    var isSleep = false

    @State private var hoveredIndex: Int?

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                GeometryReader { geo in
                    let peak = max(values.max() ?? 1, 1)
                    let w = geo.size.width / 7
                    let h = geo.size.height

                    // Smooth hills
                    Path { p in
                        let stepW = (geo.size.width - 8) / 6
                        for i in 0..<7 {
                            let x = CGFloat(i) * stepW + 4 + 10
                            let valH = max(CGFloat(values[i]) / CGFloat(peak), 0.05) * (h - 24)
                            let y = h - 20 - valH
                            let col = i == 6 ? hbAccent : hbAccent.opacity(0.35)

                            if i == 0 {
                                p.move(to: CGPoint(x: x, y: h))
                            }

                            // Control points for smooth curve
                            let cp1X = x - stepW * 0.5
                            let cp1Y = i > 0 ? h - 20 - max(CGFloat(values[i-1]) / CGFloat(peak), 0.05) * (h - 24) : y
                            let cp2X = x + stepW * 0.5
                            let cp2Y = i < 6 ? h - 20 - max(CGFloat(values[i+1]) / CGFloat(peak), 0.05) * (h - 24) : y

                            p.addCurve(to: CGPoint(x: x, y: y),
                                      control1: CGPoint(x: cp1X, y: cp1Y),
                                      control2: CGPoint(x: cp2X, y: cp2Y))

                            // Fill down
                            if i == 6 {
                                p.addLine(to: CGPoint(x: x + stepW * 0.5, y: h))
                                p.addLine(to: CGPoint(x: 4, y: h))
                                p.closeSubpath()
                            }
                        }
                    }
                    .fill(
                        LinearGradient(colors: [hbAccent.opacity(0.15), hbAccent.opacity(0.6)],
                                       startPoint: .bottom, endPoint: .top)
                    )

                    // Dots on peaks
                    ForEach(0..<7, id: \.self) { i in
                        let stepW = (geo.size.width - 8) / 6
                        let valH = max(CGFloat(values[i]) / CGFloat(peak), 0.05) * (h - 24)
                        let cx = CGFloat(i) * stepW + 4 + 10 + stepW * 0.5
                        let cy = h - 20 - valH

                        Circle()
                            .fill(i == 6 ? hbAccent : hbAccent.opacity(0.5))
                            .frame(width: i == 6 ? 5 : 3, height: i == 6 ? 5 : 3)
                            .onHover { isHovered in
                                if isHovered { hoveredIndex = i }
                                else if hoveredIndex == i { hoveredIndex = nil }
                            }
                            .overlay {
                                if hoveredIndex == i {
                                    Circle()
                                        .stroke(.white, lineWidth: 1.5)
                                        .frame(width: 9, height: 9)
                                }
                            }
                    }

                    // Tooltip
                    if let idx = hoveredIndex, idx < values.count {
                        let stepW = (geo.size.width - 8) / 6
                        let cx = CGFloat(idx) * stepW + 4 + 10 + stepW * 0.5
                        let valH = max(CGFloat(values[idx]) / CGFloat(peak), 0.05) * (h - 24)
                        let cy = h - 20 - valH

                        VStack(spacing: 2) {
                            Text(isSleep ? String(format: "%.1f h", Double(values[idx]) / 60.0) : values[idx].formatted())
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(4)
                                .background(.black.opacity(0.85), in: Capsule())
                                .offset(y: -12)
                        }
                        .offset(x: cx)
                        .transition(.opacity)
                    }
                }
                .frame(height: 48)

            }

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 2) {
                        if hoveredIndex == i {
                            Text(isSleep ? String(format: "%.1f", Double(values[i]) / 60.0) : values[i].formatted())
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(hbAccent)
                        }
                        Text(daysLabel[i])
                            .font(.system(size: 10))
                            .foregroundStyle(i == 6 ? hbAccent : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            Text(isSleep ? "h" : "steps")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
        }
    }

    private var daysLabel: [String] {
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
                    comingSoon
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

    private var comingSoon: some View {
        HStack {
            Spacer()
            Text("🧠 Coach coming soon")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hbAccent)
                .padding(10)
                .background(hbAccent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            Spacer()
        }
    }
}
