import Foundation

// MARK: - 휴일 컨텍스트 (시간대 테이블 선택용)
enum HolidayContext {
    case normal       // 평상시
    case holiday      // 공휴일 → 주말 패턴
    case holidayEve   // 명절 전 → 주말보다 더 붐빔
    case holidayDay   // 명절 당일 → 매우 한산, 별도 패턴
}

// MARK: - 시간대 가중치 (PRD §4) — 평일/주말/명절당일 분리, 선형 보간
enum TimeWeight {
    /// 평일 제어점 (시, 가중치)
    private static let weekdayControl: [(hour: Double, weight: Double)] = [
        (7, 0.2), (9, 0.6), (11, 0.85), (12, 1.0), (14, 0.75), (17, 0.9), (18, 1.15), (20, 0.5), (21, 0.25), (24, 0.2)
    ]
    /// 주말 제어점 (시, 가중치) — 종일 높고 완만한 하강
    private static let weekendControl: [(hour: Double, weight: Double)] = [
        (7, 0.25), (9, 0.7), (10, 1.0), (11, 1.2), (14, 1.3), (18, 1.2), (20, 0.7), (21, 0.4), (24, 0.2)
    ]
    /// 명절 당일 제어점 — 전체적으로 매우 낮고 평탄
    private static let holidayDayControl: [(hour: Double, weight: Double)] = [
        (7, 0.08), (9, 0.2), (11, 0.3), (14, 0.28), (17, 0.22), (20, 0.12), (24, 0.08)
    ]

    /// 주어진 시간·컨텍스트의 가중치 (선형 보간)
    static func weight(for hour: Int, context: HolidayContext, isWeekend: Bool) -> Double {
        let control: [(hour: Double, weight: Double)]
        let boost: Double
        switch context {
        case .normal:
            control = isWeekend ? weekendControl : weekdayControl
            boost = 1.0
        case .holiday:
            control = weekendControl  // 공휴일 = 주말 패턴
            boost = 1.0
        case .holidayEve:
            control = weekendControl  // 명절 전 = 주말 패턴 + 부스트
            boost = 1.15
        case .holidayDay:
            control = holidayDayControl  // 명절 당일 = 전용 한산 패턴
            boost = 1.0
        }
        let h = Double(hour)
        if h <= control.first!.hour { return control.first!.weight * boost }
        if h >= control.last!.hour { return control.last!.weight * boost }

        for i in 0..<(control.count - 1) {
            let p0 = control[i]
            let p1 = control[i + 1]
            if h >= p0.hour && h <= p1.hour {
                let t = (h - p0.hour) / (p1.hour - p0.hour)
                return (p0.weight + t * (p1.weight - p0.weight)) * boost
            }
        }
        return 0.2 * boost
    }

    /// 시간대 레이블
    static func label(for hour: Int) -> String {
        switch hour {
        case 7..<9:  return "이른아침"
        case 9..<11: return "오전"
        case 11..<14: return "점심"
        case 14..<17: return "오후"
        case 17..<19: return "저녁"
        case 19..<21: return "밤"
        default:      return "심야"
        }
    }
}

// MARK: - 요일 가중치 (PRD §5)
enum DayOfWeekWeight {
    static func weight(for weekday: Int) -> Double { // 1=Sun, 2=Mon, ... 7=Sat
        switch weekday {
        case 1:  return 1.3  // Sun
        case 2:  return 0.7  // Mon
        case 3:  return 0.7  // Tue
        case 4:  return 0.75 // Wed
        case 5:  return 0.85 // Thu
        case 6:  return 1.1  // Fri
        case 7:  return 1.4  // Sat
        default: return 1.0
        }
    }
}

// MARK: - 휴일 판정 (PRD §6) → HolidayContext 반환
enum HolidayWeight {
    /// 한국 공휴일 + 명절 판정. MVP는 간단한 규칙 기반.
    static func context(for date: Date) -> HolidayContext {
        let components = Calendar.current.dateComponents([.month, .day], from: date)
        let month = components.month!
        let day = components.day!

        // 설날 연휴 근사
        if month == 2 && (16...18).contains(day) { return .holidayEve }
        if month == 2 && (19...21).contains(day) { return .holidayDay }
        // 추석 연휴 근사
        if month == 9 && (22...24).contains(day) { return .holidayEve }
        if month == 9 && (25...27).contains(day) { return .holidayDay }

        // 일반 공휴일
        if month == 1 && day == 1  { return .holiday }  // 신정
        if month == 3 && day == 1  { return .holiday }  // 삼일절
        if month == 5 && day == 5  { return .holiday }  // 어린이날
        if month == 6 && day == 6  { return .holiday }  // 현충일
        if month == 8 && day == 15 { return .holiday }  // 광복절
        if month == 10 && day == 3 { return .holiday }  // 개천절
        if month == 10 && day == 9 { return .holiday }  // 한글날
        if month == 12 && day == 25 { return .holiday } // 크리스마스

        return .normal
    }

    static func label(for date: Date) -> String? {
        switch context(for: date) {
        case .holidayEve: return "명절 전"
        case .holidayDay: return "명절 당일"
        case .holiday:    return "공휴일"
        case .normal:     return nil
        }
    }
}

// MARK: - 날씨 효과 (PRD §7) — 곱셈 배율 → 가산 오프셋
enum WeatherCondition: String, Codable {
    case clear, lightRain, moderateRain, heavyRain
    case normalHeat, heatWave, extremeHeat
    case typhoonForecast, typhoonActive, postTyphoon

    /// 점수 가산/감산값 (곱셈 아님)
    var effect: Double {
        switch self {
        case .clear:           return 0
        case .lightRain:       return +3   // 약한 비 → 실내 쇼핑 소폭 증가
        case .moderateRain:    return +5   // 보통 비 → 실내로 몰림
        case .heavyRain:       return -8   // 폭우 → 이동 자체가 어려움
        case .normalHeat:      return 0
        case .heatWave:        return +5   // 폭염 → 에어컨 있는 코스트코로 피신
        case .extremeHeat:     return +3   // 극단 폭염 → 오히려 외출 자제
        case .typhoonForecast: return -10
        case .typhoonActive:   return -25
        case .postTyphoon:     return +5   // 태풍 후 보충 쇼핑
        }
    }
}

// MARK: - 사용자 제보
struct UserReport: Identifiable, Codable {
    let id: UUID
    let score: Int          // 1~5
    let timestamp: Date

    init(score: Int) {
        self.id = UUID()
        self.score = min(5, max(1, score))
        self.timestamp = Date()
    }
}

// MARK: - 시간별 예측 데이터 (그래프용)
struct HourlyPrediction: Identifiable {
    let id = UUID()
    let hour: Int
    let score: Double
    let label: String       // "07시"
    let slotLabel: String   // "이른아침"
}

// MARK: - 누적 통계 (사용자 제보 기반 보정용)
struct CrowdStats: Codable {
    var totalReports: Int = 0
    var reportSum: Int = 0      // 1~5 점수 누적

    var averageUserScore: Double {
        guard totalReports > 0 else { return 3.0 }
        return Double(reportSum) / Double(totalReports)
    }

    /// 1~5 → 0~100 변환
    var normalizedUserScore: Double {
        (averageUserScore - 1) / 4 * 100
    }
}

// MARK: - Live Sensor (추후 구현)
struct LiveSession: Identifiable, Codable {
    let id: UUID
    let userId: String
    let enterTime: Date
    var exitTime: Date?

    var isActive: Bool { exitTime == nil }
    var estimatedExitTime: Date {
        enterTime.addingTimeInterval(90 * 60) // 평균 체류 90분
    }
}
// MARK: - 휴점 스케줄 (매월 둘째·넷째 지정 요일 + 명절 당일)
struct StoreClosureSchedule: Codable, Equatable {
    let secondWeekday: Int   // 둘째 주 요일 (1=일, 2=월, ..., 7=토)
    let fourthWeekday: Int   // 넷째 주 요일

    static let standard = StoreClosureSchedule(secondWeekday: 1, fourthWeekday: 1)  // 둘째·넷째 일요일

    /// 오늘이 정기 휴점일인지
    func isRegularClosureDay(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let day = calendar.component(.day, from: date)
        let weekday = calendar.component(.weekday, from: date)
        if (8...14).contains(day) && weekday == secondWeekday { return true }
        if (22...28).contains(day) && weekday == fourthWeekday { return true }
        return false
    }

    /// 명절 당일 휴점 (설날·추석 — 양력 근사)
    static func isHolidayClosureDay(_ date: Date) -> Bool {
        let comps = Calendar.current.dateComponents([.month, .day], from: date)
        let m = comps.month!, d = comps.day!
        // 설날 당일 근사 (2026: 2/19-21, 2027: 2/7-9, 2028: 1/27-29)
        if m == 2 && (7...21).contains(d) { return true }
        if m == 1 && (27...31).contains(d) { return true }
        // 추석 당일 근사 (2026: 9/25-27, 2027: 9/14-16, 2028: 10/2-4)
        if m == 9 && (14...27).contains(d) { return true }
        if m == 10 && (1...4).contains(d)  { return true }
        return false
    }
}

// MARK: - 코스트코 점포
struct Store: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let region: String
    let address: String
    let openHour: Int
    let closeHour: Double  // 21.5 = 21:30
    let baseMultiplier: Double  // 지점별 기본 혼잡도 배율 (1.0 = 평균)
    let latitude: Double
    let longitude: Double
    let closureSchedule: StoreClosureSchedule

    var displayName: String { name }

    var hoursText: String {
        if closeHour == floor(closeHour) {
            return "\(openHour):00 - \(Int(closeHour)):00"
        } else {
            return "\(openHour):00 - \(Int(closeHour)):30"
        }
    }

    var operatingHours: ClosedRange<Int> { openHour...Int(closeHour) }

    /// 해당 날짜에 휴점인지
    func isClosed(on date: Date) -> Bool {
        closureSchedule.isRegularClosureDay(date) || StoreClosureSchedule.isHolidayClosureDay(date)
    }
}

enum CostcoStores {
    static let all: [Store] = [
        Store(id: "yangjae",   name: "양재점",   region: "서울", address: "서울 서초구",       openHour: 8, closeHour: 22, baseMultiplier: 1.70, latitude: 37.4707, longitude: 127.0390, closureSchedule: .standard),
        Store(id: "sangbong",  name: "상봉점",   region: "서울", address: "서울 중랑구",       openHour: 10, closeHour: 22, baseMultiplier: 1.35, latitude: 37.5966, longitude: 127.0875, closureSchedule: .standard),
        Store(id: "yangpyeong",name: "양평점",   region: "서울", address: "서울 영등포구",     openHour: 10, closeHour: 22, baseMultiplier: 1.10, latitude: 37.5240, longitude: 126.8900, closureSchedule: .standard),
        Store(id: "gocheok",   name: "고척점",   region: "서울", address: "서울 구로구",       openHour: 10, closeHour: 22, baseMultiplier: 1.10, latitude: 37.5000, longitude: 126.8650, closureSchedule: .standard),
        Store(id: "ilsan",     name: "일산점",   region: "경기", address: "경기 고양시",       openHour: 10, closeHour: 21, baseMultiplier: 1.05, latitude: 37.6585, longitude: 126.7747, closureSchedule: StoreClosureSchedule(secondWeekday: 4, fourthWeekday: 4)),
        Store(id: "gwangmyeong",name:"광명점",   region: "경기", address: "경기 광명시",       openHour: 8, closeHour: 21, baseMultiplier: 0.95, latitude: 37.4400, longitude: 126.8830, closureSchedule: .standard),
        Store(id: "hanam",     name: "하남점",   region: "경기", address: "경기 하남시",       openHour: 10, closeHour: 22, baseMultiplier: 1.20, latitude: 37.5457, longitude: 127.2068, closureSchedule: .standard),
        Store(id: "gongse",    name: "공세점",   region: "경기", address: "경기 용인시",       openHour: 10, closeHour: 21.5, baseMultiplier: 0.90, latitude: 37.2300, longitude: 127.1100, closureSchedule: .standard),
        Store(id: "uiwang",    name: "의왕점",   region: "경기", address: "경기 의왕시",       openHour: 10, closeHour: 22, baseMultiplier: 0.85, latitude: 37.3448, longitude: 126.9683, closureSchedule: .standard),
        Store(id: "songdo",    name: "송도점",   region: "인천", address: "인천 연수구",       openHour: 9, closeHour: 22, baseMultiplier: 1.00, latitude: 37.3832, longitude: 126.6558, closureSchedule: .standard),
        Store(id: "cheongna",  name: "청라점",   region: "인천", address: "인천 서구",         openHour: 10, closeHour: 22, baseMultiplier: 0.95, latitude: 37.5337, longitude: 126.6385, closureSchedule: .standard),
        Store(id: "daejeon",   name: "대전점",   region: "대전", address: "대전 서구",         openHour: 10, closeHour: 22, baseMultiplier: 0.95, latitude: 36.3587, longitude: 127.3544, closureSchedule: .standard),
        Store(id: "sejong",    name: "세종점",   region: "세종", address: "세종시",           openHour: 10, closeHour: 22, baseMultiplier: 0.80, latitude: 36.5058, longitude: 127.2583, closureSchedule: .standard),
        Store(id: "cheonan",   name: "천안점",   region: "충남", address: "충남 천안시",       openHour: 10, closeHour: 22, baseMultiplier: 0.85, latitude: 36.8151, longitude: 127.1139, closureSchedule: .standard),
        Store(id: "daegu",     name: "대구점",   region: "대구", address: "대구 동구",         openHour: 10, closeHour: 22, baseMultiplier: 1.20, latitude: 35.8810, longitude: 128.6756, closureSchedule: StoreClosureSchedule(secondWeekday: 2, fourthWeekday: 2)),
        Store(id: "daeguInno", name: "대구혁신점",region: "대구", address: "대구 동구 혁신도시", openHour: 10, closeHour: 22, baseMultiplier: 0.88, latitude: 35.8735, longitude: 128.7370, closureSchedule: StoreClosureSchedule(secondWeekday: 2, fourthWeekday: 2)),
        Store(id: "busan",     name: "부산점",   region: "부산", address: "부산 사상구",       openHour: 10, closeHour: 22, baseMultiplier: 1.15, latitude: 35.1564, longitude: 128.9887, closureSchedule: .standard),
        Store(id: "ulsan",     name: "울산점",   region: "울산", address: "울산 남구",         openHour: 10, closeHour: 22, baseMultiplier: 0.85, latitude: 35.5384, longitude: 129.3114, closureSchedule: StoreClosureSchedule(secondWeekday: 4, fourthWeekday: 1)),
        Store(id: "gimhae",    name: "김해점",   region: "경남", address: "경남 김해시",       openHour: 10, closeHour: 22, baseMultiplier: 0.80, latitude: 35.2342, longitude: 128.8811, closureSchedule: .standard),
        Store(id: "gwangju",   name: "광주점",   region: "광주", address: "광주 광산구",       openHour: 10, closeHour: 22, baseMultiplier: 0.85, latitude: 35.1595, longitude: 126.8526, closureSchedule: .standard),
    ]

    static let regions = ["서울", "경기", "인천", "대전", "세종", "충남", "대구", "부산", "울산", "경남", "광주"]

    static func stores(in region: String) -> [Store] {
        all.filter { $0.region == region }
    }
}