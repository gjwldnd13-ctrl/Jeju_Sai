import Foundation

/// 여행 기간을 한국어로 표시하는 공통 형식.
enum TripDateText {
    static func summary(_ trip: ClosedRange<Date>) -> String {
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: "ko_KR"), timeZone: OnboardingStore.calendar.timeZone)
        let nights = OnboardingStore.calendar.dateComponents([.day], from: trip.lowerBound, to: trip.upperBound).day ?? 0
        let length = nights == 0 ? "당일치기" : "\(nights)박 \(nights + 1)일"
        let start = trip.lowerBound.formatted(style)
        return (nights == 0 ? start : start + " ~ " + trip.upperBound.formatted(style)) + " · " + length
    }
}
