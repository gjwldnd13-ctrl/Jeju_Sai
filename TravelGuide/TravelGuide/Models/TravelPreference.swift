import Foundation

/// 온보딩과 마이에서 같은 값을 읽는다. 선택을 모두 해제하면 기존 순서를 사용한다.
enum TravelPreference: String, CaseIterable {
    case food, rest, activity, culture

    var title: String {
        switch self {
        case .food: return "로컬 맛집"
        case .rest: return "힐링 · 웰니스"
        case .activity: return "트레킹 · 액티비티"
        case .culture: return "문화 · 공간"
        }
    }

    private static let key = "travelguide.preferences.v1"
    static var selected: Set<Self> {
        get {
            guard let values = UserDefaults.standard.stringArray(forKey: key) else { return [.food, .rest] }
            return Set(values.compactMap(Self.init(rawValue:)))
        }
        set { UserDefaults.standard.set(allCases.filter(newValue.contains).map(\.rawValue), forKey: key) }
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    func matches(_ place: Place) -> Bool {
        switch self {
        case .food:
            return ["restaurant", "market"].contains(place.category)
                || place.moodTags.contains { ["지역 맛집", "localFood", "market"].contains($0) }
        case .rest:
            return ["cafe", "park", "beach"].contains(place.category)
                || place.moodTags.contains { ["quiet", "sunset", "coffee", "노을 감상에 좋음"].contains($0) }
        case .activity:
            return ["walkingTrail", "sportsFacility"].contains(place.category)
                || place.moodTags.contains { ["walk", "한라산 등반"].contains($0) }
        case .culture:
            return ["museum", "touristAttraction"].contains(place.category) || place.moodTags.contains("culture")
        }
    }

    /// 여러 취향에 맞는 장소부터 표시하고 동점이면 기존 순서를 유지한다.
    static func ranked(_ places: [Place], by preferences: Set<Self>) -> [Place] {
        guard !preferences.isEmpty else { return places }
        var groups = Array(repeating: [Place](), count: preferences.count + 1)
        for place in places {
            let score = preferences.filter { $0.matches(place) }.count
            groups[score].append(place)
        }
        return groups.reversed().flatMap { $0 }
    }
}
