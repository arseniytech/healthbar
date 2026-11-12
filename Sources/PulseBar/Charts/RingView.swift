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