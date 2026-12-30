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

// 7-day bar chart
struct WeekBars: View {
    let values: [Int]
    var isSleep = false

    @State private var hoveredIndex: Int?

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let peak = max(values.max() ?? 1, 1)
                let w = (geo.size.width - 12) / 7
                let h = geo.size.height

                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        let valH = max(CGFloat(values[i]) / CGFloat(peak), 0.05) * (h - 10)
                        let col = i == 6 ? hbAccent : hbAccent.opacity(0.3)

                        VStack {
                            if hoveredIndex == i {
                                Text(isSleep ? String(format: "%.1f", Double(values[i]) / 60.0) : values[i].formatted())
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(hbAccent)
                                    .padding(2)
                                    .background(.white.opacity(0.9), in: Capsule())
                                    .shadow(radius: 1)
                            }
                            Spacer()
                            let isTodayCol = i == todayWeekday
                            let col = isTodayCol ? hbAccent : hbAccent.opacity(0.3)
                            Rectangle()
                                .fill(
                                    LinearGradient(colors: [col.opacity(0.5), col],
                                                   startPoint: .bottom, endPoint: .top)
                                )
                                .frame(width: w, height: valH)
                                .cornerRadius(3)
                                .onHover { isHovered in
                                    hoveredIndex = isHovered ? i : nil
                                }
                            if isTodayCol {
                                Text("●")
                                    .font(.system(size: 6))
                                    .foregroundStyle(hbAccent)
                                    .frame(height: 4)
                            }
                        }
                    }
                }
            }
            .frame(height: 48)
            .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let isToday = i == todayWeekday
                    Text(daysLabel[i])
                        .font(.system(size: 10))
                        .foregroundStyle(isToday ? hbAccent : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            Text(isSleep ? "h" : "steps")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private var daysLabel: [String] {
        let syms = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        return syms
    }

    private var todayWeekday: Int {
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: Date())
        return weekday - 2  // Monday=0, Sunday=6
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
        VStack(spacing: 16) {
            // Ring + stats row
            HStack(alignment: .top, spacing: 16) {
                ProgressRing(
                    progress: state.stepsGoal > 0 ? Double(state.steps) / Double(state.stepsGoal) : 0,
                    value: "\(state.steps)",
                    label: "of \(state.stepsGoal)",
                    color: stepColor
                )
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 12) {
                    StatRow(icon: "bolt.fill", tint: .yellow, value: state.activeMinutes.map { "\($0) min" } ?? "–", label: "logged activity")
                    StatRow(icon: "heart.fill", tint: .pink, value: state.restingHR.map { "\($0) bpm" } ?? "–", label: "resting HR")
                    StatRow(icon: "moon.stars.fill", tint: .indigo, value: state.sleepMinutes.map { let m = $0; return "\(Int(m/60))h\(m%60 > 0 ? " \(m%60)min" : "")" } ?? "–", label: "sleep")
                    if let age = state.age {
                        StatRow(icon: "person.fill", tint: .gray, value: "\(age)", label: "age")
                    }
                }
                .frame(maxWidth: .infinity)
            }

            // 7-day charts
            VStack(spacing: 12) {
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
