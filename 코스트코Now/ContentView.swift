import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject private var estimator: CrowdEstimator
    @State private var currentDate = Date()

    private var costcoRed: Color {
        Color(red: 227/255, green: 24/255, blue: 55/255)
    }
    private var costcoBlue: Color {
        Color(red: 0/255, green: 93/255, blue: 170/255)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                headerSection

                if estimator.isClosed {
                    closedBanner(title: "오늘은 휴점일입니다", subtitle: closureReason)
                } else if !isOperatingHours {
                    closedBanner(title: "현재 영업종료 되었습니다", subtitle: nextOpenText)
                    TodayGraphView(predictions: estimator.tomorrowPredictions)
                } else {
                    ScoreView(score: estimator.currentScore, level: estimator.currentLevel, isOperating: isOperatingHours, isClosed: false)
                    TodayGraphView(predictions: estimator.todayPredictions)

                    bestTimeBanner

                    // 사용자 제보 (오늘만)
                    if Calendar.current.isDateInToday(estimator.selectedDate) {
                        UserInputView(estimator: estimator)
                    }
                }

                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .background(Color(.systemGroupedBackground))
        .onAppear {
            if estimator.selectedStore != nil {
                estimator.refresh()
            }
        }
        .onReceive(estimator.$selectedStore) { store in
            if store != nil {
                estimator.refresh()
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            currentDate = Date()
        }
    }

    // MARK: - 헤더
    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(storeName)
                    .font(.system(size: 20, weight: .bold))
                Text(formattedDate)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                estimator.selectedStore = nil  // 점포 재선택
            } label: {
                Image(systemName: "mappin.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(costcoRed)
                    .padding(10)
                    .background(costcoRed.opacity(0.1))
                    .clipShape(Circle())
            }
        }
    }

    // MARK: - 휴점 / 영업종료 배너
    private func closedBanner(title: String, subtitle: String?) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
    }

    private var closureReason: String {
        guard let store = estimator.selectedStore else { return "" }
        let date = estimator.selectedDate
        if StoreClosureSchedule.isHolidayClosureDay(date) {
            return "설날·추석 당일은 전 지점 휴점"
        }
        let schedule = store.closureSchedule
        let wday = Calendar.current.component(.weekday, from: date)
        let day = Calendar.current.component(.day, from: date)
        let weekOrdinal = day <= 14 ? "둘째" : "넷째"
        let weekdayNames = ["", "일", "월", "화", "수", "목", "금", "토"]
        let name = weekdayNames[wday]
        return "\(store.name) 정기 휴점 (\(weekOrdinal) \(name)요일)"
    }

    // MARK: - 피크 시간 배너
    private var bestTimeBanner: some View {
        let worst = worstTimeToAvoid
        return HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text("오늘 가장 붐비는 시간(예상)")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            Spacer()
            if let worst = worst {
                Text("\(worst.label) (\(worst.slotLabel))")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.red)
            } else {
                Text("지금이 피크")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Computed properties
    private var storeName: String {
        estimator.selectedStore?.displayName ?? ""
    }

    private var formattedDate: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ko_KR")
        f.dateFormat = "M월 d일 EEEE"
        return f.string(from: estimator.selectedDate)
    }

    private var isOperatingHours: Bool {
        guard let store = estimator.selectedStore else { return false }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: currentDate)
        let now = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let open = store.openHour * 60
        let close = Int(store.closeHour * 60)
        return now >= open && now < close
    }

    private var nextOpenText: String {
        guard let store = estimator.selectedStore else { return "" }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: currentDate)
        let now = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        let openMin = store.openHour * 60
        let closeMin = Int(store.closeHour * 60)
        if now < openMin {
            return "\(store.openHour):00 오픈 예정"
        } else {
            return "내일 \(store.openHour):00 오픈 예정"
        }
    }

    private var worstTimeToAvoid: HourlyPrediction? {
        let currentHour = Calendar.current.component(.hour, from: Date())
        return estimator.todayPredictions
            .filter { $0.hour >= currentHour }
            .max(by: { $0.score < $1.score })
    }
}

#Preview {
    ContentView()
}
