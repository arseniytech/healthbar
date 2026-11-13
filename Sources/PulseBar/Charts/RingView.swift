import SwiftUI

// Circular progress ring, drawn manually so we keep zero dependencies.
struct RingView: View {
    let progress: Double // 0...1+
    let color: Color
    let size: CGFloat
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(
                    AngularGradient(
                        colors: [color.opacity(0.6), color],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
        }
        .frame(width: size, height: size)
    }
}

// Per-hour step bars for the day, pure Path drawing.
struct HourBarsView: View {
    let values: [Int]

    var body: some View {
        GeometryReader { geo in
            let maxValue = max(values.max() ?? 1, 1)
            let stepW = geo.size.width / CGFloat(values.count)
            Path { p in
                for (i, v) in values.enumerated() {
                    let h = max(CGFloat(v) / CGFloat(maxValue), 0.02) * geo.size.height
                    let rect = CGRect(
                        x: CGFloat(i) * stepW + 1,
                        y: geo.size.height - h,
                        width: max(stepW - 2, 1),
                        height: h
                    )
                    p.addRoundedRect(in: rect, cornerSize: CGSize(width: 1.5, height: 1.5))
                }
            }
            .fill(
                LinearGradient(
                    colors: [Color.orange.opacity(0.4), Color.orange],
                    startPoint: .bottom,
                    endPoint: .top
                )
            )
        }
    }
}

// Steps for the last 7 days, pure Path drawing. Today is highlighted.
struct WeekBarsView: View {
    let values: [Int]

    private var dayLabels: [String] {
        let cal = Calendar.current
        let symbols = cal.veryShortWeekdaySymbols // ["S", "M", "T", ...]
        let today = cal.component(.weekday, from: Date()) - 1 // 0 = Sunday
        return (0..<7).map { offset -> String in
            let idx = (today - 6 + offset) % 7
            let wrapped = idx < 0 ? idx + 7 : idx
            return symbols[wrapped]
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let maxValue = max(values.max() ?? 1, 1)
                let stepW = geo.size.width / CGFloat(values.count)
                ZStack(alignment: .bottomLeading) {
                    Path { p in
                        for (i, v) in values.enumerated() {
                            let h = max(CGFloat(v) / CGFloat(maxValue), 0.03) * geo.size.height
                            let rect = CGRect(
                                x: CGFloat(i) * stepW + 2,
                                y: geo.size.height - h,
                                width: max(stepW - 4, 1),
                                height: h
                            )
                            p.addRoundedRect(in: rect, cornerSize: CGSize(width: 2, height: 2))
                        }
                    }
                    .fill(
                        LinearGradient(
                            colors: [Color.green.opacity(0.35), Color.green],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                }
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