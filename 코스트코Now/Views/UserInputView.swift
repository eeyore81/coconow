import SwiftUI

// MARK: - 사용자 혼잡도 제보 입력
struct UserInputView: View {
    @ObservedObject var estimator: CrowdEstimator

    private var costcoRed: Color {
        Color(red: 227/255, green: 24/255, blue: 55/255)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "person.2.fill")
                    .foregroundColor(costcoRed)
                Text("지금 코코 어때요?")
                    .font(.system(size: 16, weight: .bold))
                Spacer()

                if !estimator.canReport {
                    Text("🕐 \(estimator.reportCooldownMinutes)분 후 제보 가능")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }

            if estimator.canReport {
                HStack(spacing: 10) {
                    ForEach(1...5, id: \.self) { level in
                        Button {
                            estimator.submitReport(score: level)
                        } label: {
                            VStack(spacing: 6) {
                                Text(emoji(for: level))
                                    .font(.system(size: 26))
                                Text(label(for: level))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            } else {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                    Text("제보 완료! 데이터는 서버에서 취합됩니다")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
    }

    private func emoji(for level: Int) -> String {
        switch level {
        case 1: return "😄"
        case 2: return "🙂"
        case 3: return "😐"
        case 4: return "😰"
        case 5: return "🔥"
        default: return "❓"
        }
    }

    private func label(for level: Int) -> String {
        switch level {
        case 1: return "한가해요"
        case 2: return "여유있어요"
        case 3: return "보통이에요"
        case 4: return "북적여요"
        case 5: return "미어터져요"
        default: return ""
        }
    }
}
