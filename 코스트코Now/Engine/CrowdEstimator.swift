import Foundation
import Combine

// MARK: - 혼잡도 추정 엔진
final class CrowdEstimator: ObservableObject {
    // MARK: Published
    @Published var currentScore: Double = 0
    @Published var todayPredictions: [HourlyPrediction] = []
    @Published var tomorrowPredictions: [HourlyPrediction] = []
    @Published var stats = CrowdStats()
    @Published var userReports: [UserReport] = []
    @Published var selectedStore: Store?
    @Published var selectedDate: Date = Date()
    @Published var lastReportTime: Date?
    @Published var isClosed: Bool = false

    // MARK: Weight constants (PRD §10)
    private let priorWeight = 0.6
    // Live sensor weight 0.25 → MVP에서는 0, 추후 활성화
    private let liveWeight = 0.0   // TODO: 추후 0.25로 변경
    private let userWeight = 0.15

    // 정규화: live 제외한 가중치 합으로 재정규화
    private var effectivePriorWeight: Double {
        priorWeight / (priorWeight + userWeight)
    }
    private var effectiveUserWeight: Double {
        userWeight / (priorWeight + userWeight)
    }

    // MARK: Prior base (PRD §3: 기본 혼잡도 50 기준)
    private let priorBase: Double = 50.0

    private let calendar = Calendar.current

    init() {
        loadFromDisk()
    }

    // MARK: - 선택된 날짜 기준 점수 계산 (Prior only. User Signal은 서버에서 배치 처리)
    func refresh() {
        let target = selectedDate
        let store = selectedStore

        // 휴점 체크
        if let store, store.isClosed(on: target) {
            isClosed = true
            currentScore = 0
            todayPredictions = []
            saveToDisk()
            return
        }
        isClosed = false

        let weatherEffect = weatherEffectValue(for: target)
        let storeMult = store?.baseMultiplier ?? 1.0

        // 오늘 시간별 예측
        generateDayPredictions(for: target, weatherEffect: weatherEffect)

        // 현재 점수: 시간별 예측에서 분 단위 보간
        currentScore = interpolateCurrentScore(for: target)

        // 내일 예측도 미리 생성 (영업종료 시 표시용)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: target) ?? target
        if let store, !store.isClosed(on: tomorrow) {
            generateTomorrowPredictions(for: tomorrow, weatherEffect: weatherEffectValue(for: tomorrow))
        } else {
            tomorrowPredictions = []
        }

        saveToDisk()
    }

    /// 시간별 예측 사이를 분 단위로 선형 보간해 현재 점수 반환
    private func interpolateCurrentScore(for date: Date) -> Double {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let preds = todayPredictions
        guard let firstH = preds.first?.hour,
              let lastH = preds.last?.hour,
              !preds.isEmpty else {
            // fallback: 직접 계산
            let weekday = calendar.component(.weekday, from: date)
            let isWeekend = (weekday == 1 || weekday == 7)
            let context = HolidayWeight.context(for: date)
            let timeW = TimeWeight.weight(for: hour, context: context, isWeekend: isWeekend)
            let dayW = DayOfWeekWeight.weight(for: weekday)
            let storeMult = selectedStore?.baseMultiplier ?? 1.0
            return min(100, max(0, priorBase * timeW * dayW * storeMult + weatherEffectValue(for: date)))
        }

        // 영업시간 밖이면 첫/마지막 시간 점수 그대로
        if hour < firstH { return preds.first!.score }
        if hour >= lastH { return preds.last!.score }

        // 현재 시간 인덱스
        let idx = hour - firstH
        if idx >= preds.count - 1 { return preds.last!.score }

        let s0 = preds[idx].score
        let s1 = preds[idx + 1].score
        let t = Double(minute) / 60.0
        return min(100, max(0, s0 + (s1 - s0) * t))
    }

    // MARK: - 선택된 날짜의 시간별 예측
    /// 새 공식: clamp(Base × TimeW(context) × DayW × Store + WeatherEffect, 0, 100)
    private func generateDayPredictions(for date: Date, weatherEffect: Double) {
        let weekday = calendar.component(.weekday, from: date)
        let isWeekend = (weekday == 1 || weekday == 7)
        let context = HolidayWeight.context(for: date)
        let dayW = DayOfWeekWeight.weight(for: weekday)
        let storeMult = selectedStore?.baseMultiplier ?? 1.0

        let hours = selectedStore?.operatingHours ?? (10...22)

        print("📊 [\(selectedStore?.name ?? "?")] \(dateLabel(for: date)) \(isWeekend ? "주말" : "평일") context=\(context) dayW=\(dayW) store=\(storeMult) weatherEffect=\(weatherEffect)")
        let scores = hours.map { hour in
            let timeW = TimeWeight.weight(for: hour, context: context, isWeekend: isWeekend)
            let score = priorBase * timeW * dayW * storeMult + weatherEffect
            return (hour, min(100, max(0, score)), timeW)
        }
        let scoreStr = scores.map { "\($0.0)h:\(Int($0.1))" }.joined(separator: " ")
        print("   \(scoreStr)")

        todayPredictions = scores.map { hour, score, _ in
            return HourlyPrediction(
                hour: hour,
                score: score,
                label: "\(hour)시",
                slotLabel: TimeWeight.label(for: hour)
            )
        }

        // 현재 점수도 로그
        print("   now=\(Int(currentScore))점 (\(currentLevel.label))")
    }

    /// 내일 예측 (영업종료 시 표시용)
    private func generateTomorrowPredictions(for date: Date, weatherEffect: Double) {
        let weekday = calendar.component(.weekday, from: date)
        let isWeekend = (weekday == 1 || weekday == 7)
        let context = HolidayWeight.context(for: date)
        let dayW = DayOfWeekWeight.weight(for: weekday)
        let storeMult = selectedStore?.baseMultiplier ?? 1.0
        let hours = selectedStore?.operatingHours ?? (10...22)

        print("📊 [내일] \(dateLabel(for: date)) \(isWeekend ? "주말" : "평일") context=\(context)")
        let scores = hours.map { hour in
            let timeW = TimeWeight.weight(for: hour, context: context, isWeekend: isWeekend)
            let score = priorBase * timeW * dayW * storeMult + weatherEffect
            return (hour, min(100, max(0, score)), timeW)
        }
        tomorrowPredictions = scores.map { hour, score, _ in
            return HourlyPrediction(
                hour: hour,
                score: score,
                label: "\(hour)시",
                slotLabel: TimeWeight.label(for: hour)
            )
        }
    }

    // MARK: - Helpers
    private func dateLabel(for date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: date)
    }

    // MARK: - Calendar weight (TimeWeight만, Holiday는 context로 테이블 선택)
    func calendarWeight(for date: Date) -> Double {
        let hour = calendar.component(.hour, from: date)
        let weekday = calendar.component(.weekday, from: date)
        let isWeekend = (weekday == 1 || weekday == 7)
        let context = HolidayWeight.context(for: date)

        let timeW = TimeWeight.weight(for: hour, context: context, isWeekend: isWeekend)
        let dayW = DayOfWeekWeight.weight(for: weekday)

        return timeW * dayW
    }

    // MARK: - Weather effect (가산 오프셋)
    func weatherEffectValue(for date: Date) -> Double {
        // TODO: 추후 Weather API 연동 → WeatherCondition.effect 반환
        return 0
    }

    // MARK: - 사용자 제보 (저장만, 서버 배치 처리 예정)
    func submitReport(score: Int) {
        let report = UserReport(score: score)
        userReports.append(report)
        stats.totalReports += 1
        stats.reportSum += score
        lastReportTime = Date()
        saveToDisk()
    }

    /// 제보 가능 여부 (1시간 쿨다운)
    var canReport: Bool {
        guard let last = lastReportTime else { return true }
        return Date().timeIntervalSince(last) >= 3600
    }

    /// 제보 쿨다운 남은 시간 (분)
    var reportCooldownMinutes: Int {
        guard let last = lastReportTime else { return 0 }
        let remaining = 3600 - Date().timeIntervalSince(last)
        return max(0, Int(remaining / 60) + 1)
    }

    // MARK: - Live Sensor (추후 구현)
    func liveScore(activeSessions: Int) -> Double {
        // TODO: ENTER-EXIT 델타를 0~100으로 정규화
        // MVP에서는 0 반환
        return 0
    }

    // MARK: - 점수 → 텍스트 레벨
    var currentLevel: (label: String, color: String) {
        if isClosed { return ("휴점", "gray") }
        switch currentScore {
        case 0..<25:  return ("여유",     "green")
        case 25..<50: return ("보통",     "yellow")
        case 50..<75: return ("혼잡",     "orange")
        default:      return ("매우혼잡",  "red")
        }
    }

    // MARK: - Persistence
    private let reportsKey = "userReports"
    private let statsKey = "crowdStats"
    private let storeKey = "selectedStore"

    private func saveToDisk() {
        if let data = try? JSONEncoder().encode(userReports) {
            UserDefaults.standard.set(data, forKey: reportsKey)
        }
        if let data = try? JSONEncoder().encode(stats) {
            UserDefaults.standard.set(data, forKey: statsKey)
        }
        if let store = selectedStore,
           let data = try? JSONEncoder().encode(store) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }

    private func loadFromDisk() {
        if let data = UserDefaults.standard.data(forKey: reportsKey),
           let reports = try? JSONDecoder().decode([UserReport].self, from: data) {
            userReports = reports
        }
        if let data = UserDefaults.standard.data(forKey: statsKey),
           let saved = try? JSONDecoder().decode(CrowdStats.self, from: data) {
            stats = saved
        }
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let store = try? JSONDecoder().decode(Store.self, from: data) {
            selectedStore = store
        } else {
            // 기본 점포: 양재점
            selectedStore = CostcoStores.all.first(where: { $0.id == "yangjae" })
            UserDefaults.standard.removeObject(forKey: storeKey)
        }
    }

    /// 온보딩 완료 여부
    var needsOnboarding: Bool { selectedStore == nil }
}
