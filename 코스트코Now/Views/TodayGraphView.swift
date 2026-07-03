import SwiftUI
import Combine

struct TodayGraphView: View {
    let predictions: [HourlyPrediction]

    @State private var showInfo = false

    private var maxScore: Double {
        max(predictions.map(\.score).max() ?? 100, 100)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundColor(Color(red: 0, green: 93/255, blue: 170/255))
                Text("시간대별 혼잡 예측")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button {
                    showInfo = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 18))
                        .foregroundColor(.secondary)
                }
            }

            if predictions.isEmpty {
                Text("데이터를 불러오는 중...")
                    .foregroundColor(.secondary)
                    .frame(height: 120)
            } else {
                PredictionLineChart(predictions: predictions, maxScore: maxScore)
                    .frame(height: 140)

                HStack(spacing: 16) {
                    LegendDot(color: .green, label: "여유")
                    LegendDot(color: .yellow, label: "보통")
                    LegendDot(color: .orange, label: "혼잡")
                    LegendDot(color: .red, label: "매우혼잡")
                }
                .font(.system(size: 11))
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        .popover(isPresented: $showInfo) {
            VStack(alignment: .leading, spacing: 12) {
                Text("혼잡 예측 안내")
                    .font(.system(size: 17, weight: .bold))
                Text("기존 통계와 실시간 데이터를 반영하여 계산합니다.")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
            }
            .padding(20)
            .presentationCompactAdaptation(.popover)
        }
    }
}

private struct LegendDot: View {
    let color: Color
    let label: String
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).foregroundColor(.secondary)
        }
    }
}

private struct PredictionLineChart: View {
    let predictions: [HourlyPrediction]
    let maxScore: Double

    @State private var tick = Date()

    private func segColor(_ s: Double) -> Color {
        switch s {
        case 0..<25:  .green
        case 25..<50: .yellow
        case 50..<75: .orange
        default:      .red
        }
    }

    var body: some View {
        let count = predictions.count
        let firstH = predictions.first?.hour ?? 0
        let lastH = predictions.last?.hour ?? 0
        let now = Calendar.current.dateComponents([.hour, .minute], from: tick)
        let nowH = now.hour ?? 0
        let nowM = now.minute ?? 0

        // 보간된 현재 점수
        let nowScore: Double = {
            let totalMin = nowH * 60 + nowM
            let closeMin = lastH * 60
            guard count > 0, nowH >= firstH, totalMin <= closeMin else { return -1 }
            let idx = nowH - firstH
            if idx >= count - 1 { return predictions[count - 1].score }
            let s0 = predictions[idx].score
            let s1 = predictions[idx + 1].score
            return s0 + (s1 - s0) * Double(nowM) / 60.0
        }()

        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let top: CGFloat = 22
            let bot: CGFloat = 16
            let ph = h - top - bot
            guard count > 0 else { return }

            let stepX = count > 1 ? w / CGFloat(count - 1) : w
            let pts: [CGPoint] = predictions.enumerated().map { i, p in
                CGPoint(x: CGFloat(i) * stepX, y: top + ph * CGFloat(1 - p.score / maxScore))
            }

            // grid
            for lvl in [0.25, 0.5, 0.75] {
                let y = top + ph * CGFloat(1 - lvl)
                var g = Path(); g.move(to: CGPoint(x: 0, y: y)); g.addLine(to: CGPoint(x: w, y: y))
                ctx.stroke(g, with: .color(.gray.opacity(0.2)), style: StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
            }

            // 보간된 선분 (시간 사이를 부드럽게 연결)
            for i in 0..<(pts.count - 1) {
                let sm = max(predictions[i].score, predictions[i + 1].score)
                var seg = Path(); seg.move(to: pts[i]); seg.addLine(to: pts[i + 1])
                ctx.stroke(seg, with: .color(segColor(sm)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

            // dots & labels
            for (i, p) in predictions.enumerated() {
                let pt = pts[i]
                let r = CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6)
                ctx.fill(Path(ellipseIn: r), with: .color(.white))
                ctx.stroke(Path(ellipseIn: r), with: .color(segColor(p.score)), style: StrokeStyle(lineWidth: 2))
                ctx.draw(Text("\(p.hour)").font(.system(size: 8)).foregroundColor(.secondary), at: CGPoint(x: pt.x, y: h - 8))
            }

            // NOW line + interpolated score
            let nowTotalMin = nowH * 60 + nowM
            let closeTotalMin = lastH * 60  // 마지막 예측 시각의 '정각' 이후는 제외
            if nowH >= firstH && nowTotalMin <= closeTotalMin {
                let idx = CGFloat(nowH - firstH) + CGFloat(nowM) / 60.0
                let nx = min(CGFloat(count - 1), idx) * stepX

                var line = Path(); line.move(to: CGPoint(x: nx, y: top)); line.addLine(to: CGPoint(x: nx, y: h - bot))
                ctx.stroke(line, with: .color(.blue), style: StrokeStyle(lineWidth: 2))

                if nowScore >= 0 {
                    ctx.draw(Text("\(Int(nowScore))").font(.system(size: 9, weight: .bold)).foregroundColor(.blue),
                             at: CGPoint(x: nx, y: top - 10))
                }
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            tick = Date()
        }
    }
}
