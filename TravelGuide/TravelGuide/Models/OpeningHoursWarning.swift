import Foundation

/// 제주 현지 시각으로 예상 방문 구간과 장소의 주간 운영시간을 비교한다.
enum OpeningHoursWarning: Equatable {
    case unverified
    case closedAtArrival
    case closesDuringVisit
    case closingSoon(minutes: Int)

    var text: String {
        switch self {
        case .unverified: return "운영시간 확인 필요"
        case .closedAtArrival: return "도착 시 운영시간 아님"
        case .closesDuringVisit: return "체류 중 마감"
        case .closingSoon(let minutes): return "마감까지 \(minutes)분 남음"
        }
    }

    private static let closingSoonSeconds: TimeInterval = 120 * 60

    static let jejuCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()

    private static let weekdays = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]

    static func registeredHoursText(_ hours: Place.OpeningHours) -> String {
        if hours.status == "alwaysOpen" { return "상시 개방" }
        let names = ["일", "월", "화", "수", "목", "금", "토"]
        let intervals = hours.intervals.map { interval in
            let days = interval.weekdays.compactMap { weekdays.firstIndex(of: $0).map { names[$0] } }
            let label = Set(days).count == weekdays.count ? "매일" : days.joined(separator: "·")
            return "\(label) \(interval.opensAt)–\(interval.closesAt)"
        }
        return intervals.isEmpty ? Self.unverified.text : intervals.joined(separator: "\n")
    }

    static func evaluate(_ hours: Place.OpeningHours?, arrival: Date, departure: Date, includeClosingSoon: Bool = false) -> Self? {
        guard let hours else { return .unverified }
        if hours.status == "alwaysOpen" { return nil }
        guard hours.status == "weekly", !hours.intervals.isEmpty, arrival <= departure else { return .unverified }

        let horizon = includeClosingSoon ? max(departure, arrival.addingTimeInterval(closingSoonSeconds)) : departure
        guard let windows = windows(hours, from: arrival, through: horizon) else { return .unverified }
        var openUntil = arrival
        for window in windows {
            if window.start > openUntil { break }
            openUntil = max(openUntil, window.end)
        }
        if openUntil == arrival { return .closedAtArrival }
        if openUntil < departure { return .closesDuringVisit }
        let remaining = openUntil.timeIntervalSince(arrival)
        guard includeClosingSoon, remaining <= closingSoonSeconds else { return nil }
        return .closingSoon(minutes: Int((remaining / 60).rounded(.up)))
    }

    /// 발견에서는 제주 현지 시각을 기준으로 전날부터 이어진 영업과 중간 휴식도 구분한다.
    static func discoveryStatus(_ hours: Place.OpeningHours, at time: Date, stay: Int64?) -> (text: String, warning: Bool) {
        if hours.status == "alwaysOpen" { return ("상시 개방", false) }
        let calendar = jejuCalendar
        guard hours.status == "weekly", !hours.intervals.isEmpty,
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: time),
              let periods = windows(hours, from: time, through: tomorrow) else {
            return (Self.unverified.text, false)
        }
        func clock(_ date: Date) -> String {
            String(format: "%02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
        }
        var end = time
        for period in periods {
            if period.start > end {
                if end == time && calendar.isDate(period.start, inSameDayAs: time) {
                    return ("운영 전 · \(clock(period.start)) 시작", true)
                }
                break
            }
            end = max(end, period.end)
        }
        guard end > time else { return ("운영 종료 또는 휴무", true) }
        let seconds = end.timeIntervalSince(time)
        let short = stay.map { TimeInterval($0) * 60 > seconds } ?? false
        if seconds <= closingSoonSeconds || short {
            let remaining = seconds < 60 ? "1분 미만" : "\(Int(seconds / 60))분"
            return ("마감까지 " + remaining + (short ? " · 체류 시간 부족" : ""), true)
        }
        return ("운영 중 · \(clock(end))까지", false)
    }

    private static func windows(_ hours: Place.OpeningHours, from arrival: Date, through departure: Date) -> [DateInterval]? {
        let calendar = jejuCalendar
        let firstDay = calendar.startOfDay(for: arrival)
        let lastDay = calendar.startOfDay(for: departure)
        let dayCount = calendar.dateComponents([.day], from: firstDay, to: lastDay).day ?? 0
        var windows: [DateInterval] = []
        for interval in hours.intervals {
            guard !interval.weekdays.isEmpty, interval.weekdays.allSatisfy(weekdays.contains),
                  let opening = clockMinutes(interval.opensAt), opening < 24 * 60,
                  let closing = clockMinutes(interval.closesAt), opening != closing else { return nil }
            let endMinutes = closing < opening ? closing + 24 * 60 : closing

            // 전날 개장해 자정을 넘기는 운영 구간도 도착일에 적용한다.
            for offset in -1...dayCount {
                guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                      interval.weekdays.contains(weekdays[calendar.component(.weekday, from: day) - 1]),
                      let start = calendar.date(byAdding: .minute, value: opening, to: day),
                      let end = calendar.date(byAdding: .minute, value: endMinutes, to: day) else { continue }
                windows.append(DateInterval(start: start, end: end))
            }
        }

        return windows.sorted { $0.start < $1.start }
    }

    private static func clockMinutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ $0.utf8.count == 2 && $0.utf8.allSatisfy((48...57).contains) }),
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...59).contains(minute),
              (0...23).contains(hour) || (hour == 24 && minute == 0) else { return nil }
        return hour * 60 + minute
    }
}
