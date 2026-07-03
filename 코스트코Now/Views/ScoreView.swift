import SwiftUI

struct ScoreView: View {
    let score: Double
    let level: (label: String, color: String)
    let isOperating: Bool  // 영업시간 중인지
    let isClosed: Bool     // 휴점일인지

    @State private var blink = false

    private var scoreColor: Color {
        switch level.color {
        case "green":  return .green
        case "yellow": return .yellow
        case "orange": return .orange
        case "red":    return .red
        default:       return .gray
        }
    }

    var body: some View {
        ZStack {
            if isClosed {
                // 휴점일 — 빈 원만 (상세는 ContentView 배너에서)
                Circle()
                    .stroke(Color.gray.opacity(0.15), lineWidth: 14)
                    .frame(width: 160, height: 160)
            } else {
                Circle()
                    .stroke(scoreColor.opacity(0.2), lineWidth: 14)
                    .frame(width: 160, height: 160)

                Circle()
                    .trim(from: 0, to: score / 100)
                    .stroke(scoreColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 160, height: 160)
                    .animation(.easeInOut(duration: 0.8), value: score)

                VStack(spacing: 4) {
                    Text(String(format: "%.0f", score))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                    Text(level.label)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(scoreColor)
                }
            }
        }
        .frame(width: 160, height: 160)
        .overlay(alignment: .topLeading) {
            if isOperating && !isClosed {
                HStack(spacing: 4) {
                    Circle()
                        .fill(.red)
                        .frame(width: 7, height: 7)
                        .opacity(blink ? 1 : 0.2)

                    Text("Live")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.secondary)
                }
                .padding(.leading, -6)
                .padding(.top, -2)
                .onAppear {
                    withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                        blink = true
                    }
                }
            }
        }
    }
}
