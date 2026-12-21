import UIKit
import CoreLocation

struct HallaSaved: Codable, Equatable {
    let courseID: String
    let startHour: Int
    let before: [String]
    let after: [String]
}

/// 저장한 코스. JourneyStore가 Core Data에 저장한다.
struct SavedCourse: Codable, Equatable {
    struct Origin: Codable, Hashable {
        let latitude: Double
        let longitude: Double
        var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    }

    var key: String
    var title: String
    let mode: String
    let transport: String
    let ids: [String]
    /// 한라산 코스일 때만 있다. 이전에 저장한 코스에는 없으므로 옵셔널이다.
    var halla: HallaSaved? = nil
    // 이전 버전 코스도 그대로 읽도록 새 메타데이터는 선택값으로 둔다.
    var savedAt: Date?
    var savedArea: String?
    var savedPlan: String?
    var departureMinutes: Int?
    var travelMinutes: Int?
    var categoryIndex: Int?
    var origin: Origin?

    var weatherPlan: String {
        savedPlan ?? (key.hasPrefix("weather:B:") ? "B" : "A")
    }

    var availableIDs: [String] { PlaceCatalog.shared.resolve(ids).map(\.id) }

    func matchesRoute(_ other: SavedCourse) -> Bool {
        mode == other.mode && transport == other.transport && ids == other.ids &&
        halla == other.halla && (mode != "weather" || weatherPlan == other.weatherPlan)
    }

    static var currentMinute: Int { minute(of: .now) }

    static func minute(of date: Date, in calendar: Calendar = OpeningHoursWarning.jejuCalendar) -> Int {
        return calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }
}

extension SavedCourse {
    var displayTitle: String {
        guard mode == "weather", title.hasPrefix("제주 ") else { return title }
        for option in CoursePlan.allCases {
            let suffix = " · 플랜 \(option.key)"
            if title.hasSuffix(" 코스" + suffix) {
                return String(title.dropLast(suffix.count)) + " · " + option.displayName
            }
        }
        return title
    }

    /// 저장 목록과 마이 화면에 보여 주는 경로 요약.
    var routeSummary: String {
        guard let halla, let course = CatalogHallaData().course(halla.courseID) else {
            return PlaceCatalog.shared.resolve(ids).map(\.name).joined(separator: " → ")
        }
        func names(_ ids: [String]) -> String { ids.compactMap { HallaExtras.resolve($0)?.title }.joined(separator: " → ") }
        var lines: [String] = []
        if !halla.before.isEmpty { lines.append("산행 전 · \(names(halla.before))") }
        lines.append(course.routeLabels.joined(separator: " → "))
        if !halla.after.isEmpty { lines.append("하산 후 · \(names(halla.after))") }
        return lines.joined(separator: "\n")
    }

    /// 요약 아래 한 줄. 한라산은 출발 시각과 거리, 그 밖의 코스는 이동수단과 이동 시간.
    var factsLine: String {
        halla == nil ? courseDetails : "한라산 · " + courseDetails
    }

    var courseDetails: String {
        guard let halla, let course = CatalogHallaData().course(halla.courseID) else {
            return "\(transport) · 이동 약 \(travelMinutes ?? JejuSample.totalMinutes(ids: ids, transport: transport))분 · \(ids.count)곳"
        }
        return "\(String(format: "%02d", halla.startHour)):00 출발 · \(course.durationSummary)"
    }
}


extension Place {
    fileprivate var hasVisitDetails: Bool {
        openingHours.status != "unknown" || !recommendedTimeSlots.isEmpty || courseVisitMinutes != nil || isIndoor != nil
    }

    var courseVisitMinutes: Int? {
        if let expectedVisitMinutes, expectedVisitMinutes > 0 { return Int(expectedVisitMinutes) }
        guard category == "walkingTrail", let usageTime, usageTime.direction == "loop" else { return nil }
        return [usageTime.maximumMinutes, usageTime.minimumMinutes].compactMap { $0 }.first { $0 > 0 }
    }

    func distance(from origin: CLLocation) -> Double {
        CLLocation(latitude: latitude, longitude: longitude).distance(from: origin)
    }

    func distance(to other: Place) -> Double {
        distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude))
    }
}

struct JejuWeatherPreview {
    enum Sky { case rain, wind, clear, cloud, snow }
    let sky: Sky
    let temperatureText: String
    let detail: String
    /// 추천 플랜. A는 야외, B는 실내 대체.
    let plan: String
    let headline: String
    let guide: (title: String, subtitle: String, avoid: String)
}

enum JejuSample {
    static var selectedPlace: Place?
    // 기존 화면의 표시 형식을 유지하고 장소 원본은 ID로 다시 찾는다.
    static var selectedEntry: PlaceEntry? {
        get {
            guard let place = selectedPlace else { return nil }
            return PlaceEntry(place: PlaceCatalog.shared.byID[place.id] ?? place)
        }
        set { selectedPlace = newValue?.place }
    }
    static var discoverEntries: [PlaceEntry] {
        [PlaceEntry(place: catalogPlaces.first)]
    }
    static var categoryIndex = 0
    static var routeDraft: [String]?

    static var catalogPlaces: [Place] { PlaceCatalog.shared.places }
    static let discoverFilters = ["전체", "맛집·카페", "자연·관광", "문화·시장", "산책·액티비티", "숙박", "편의시설", "교통·주차", "한라산"]
    static var rainEntries: (enjoy: [PlaceEntry], rest: [PlaceEntry]) {
        (rainPlaces.map { PlaceEntry(place: $0) }, indoorEntries.map { PlaceEntry(place: $0) })
    }
    static var rainPlaces: [Place] { catalogPlaces.filter { $0.moodTags.contains("비 오는 날에 좋음") } }
    static var indoorEntries: [Place] { catalogPlaces.filter { $0.isIndoor == true } }

    private static var destinations: [Place] {
        catalogPlaces.filter {
            !["편의시설", "교통·주차"].contains($0.filter) && $0.area != "central" && $0.category != "lodging"
        }
    }

    // 이름만으로 방문 목적을 알기 어려운 행정 번호 공원은 자동 추천에서만 제외한다.
    private static func isMoodDestination(_ place: Place) -> Bool {
        guard place.category == "park" || place.name.hasSuffix("공원") else { return true }
        let name = place.name.replacingOccurrences(of: " ", with: "")
        if ["공원", "소공원", "근린공원", "어린이공원"].contains(name) { return false }
        return name.range(of: #"[0-9]+호(근린|어린이|소)?공원$"#, options: .regularExpression) == nil
    }

    /// 출발 권역 안에서 취향이 맞는 가까운 곳부터 보여 준다.
    static func moodFeatures(start: TripStart, preferences: Set<TravelPreference>) -> [Place] {
        let region = start.source == .gps ? TravelRegion.nearestArea(to: start.coordinate) : start.region
        let categories: Set<String> = ["beach", "park", "walkingTrail", "cafe", "restaurant", "museum"]
        let origin = CLLocation(latitude: start.coordinate.latitude, longitude: start.coordinate.longitude)
        let candidates = destinations.filter { categories.contains($0.category) && isMoodDestination($0) }
        let local = candidates.filter { $0.area == region.code }
        let pool = local.isEmpty ? candidates : local
        let nearest = pool.map { ($0, $0.distance(from: origin)) }.sorted { $0.1 < $1.1 }
        // 공항이나 번화가에서 같은 업종만 이어지지 않게 업종별 후보를 번갈아 제시한다.
        let ordered = TravelPreference.ranked(nearest.map { $0.0 }, by: preferences)
        var rounds = [[Place]]()
        var counts = [String: Int]()
        for place in ordered {
            let index = counts[place.category, default: 0]
            if index == rounds.count { rounds.append([]) }
            rounds[index].append(place)
            counts[place.category] = index + 1
        }
        return rounds.flatMap { $0 }
    }

    // 앱 실행 중에는 동일한 후보가 화면을 다시 그릴 때마다 바뀌지 않게 한다.
    private static let discoverySeed = UInt64.random(in: .min ... .max)

    private static func discoveryPick(_ ranked: [Place], preferences: Set<TravelPreference>) -> Place? {
        guard let first = ranked.first else { return nil }
        let best = preferences.filter { $0.matches(first) }.count
        // 취향 일치 수가 같은 상위 5곳만 대상으로 한다. 위치가 없으면 목록 순서를 따른다.
        let pool = ranked.prefix(5).prefix { place in
            preferences.filter { $0.matches(place) }.count == best
        }
        func priority(_ place: Place) -> Int {
            var hash = Hasher()
            hash.combine(discoverySeed)
            hash.combine(place.id)
            return hash.finalize()
        }
        return pool.min { priority($0) < priority($1) }
    }

    // 카드와 더 보기 목록은 같은 출발지·취향·활동 성향을 사용한다.
    struct DiscoveryContext: Equatable {
        let origin: SavedCourse.Origin
        let preferences: Set<TravelPreference>
        let active: Bool
        let revision: UUID

        init(origin: SavedCourse.Origin? = nil) {
            let start = TripStartStore.resolved.coordinate
            self.origin = origin ?? .init(latitude: start.latitude, longitude: start.longitude)
            preferences = TravelPreference.selected
            active = JourneyDefaults.isActive
            revision = PlaceCatalog.shared.revision
        }

        var cards: [Place] {
            Array(JejuSample.rankedPlaces(active: active, preferences: preferences, origin: origin).prefix(2))
        }

        func recommendations(page: Int, indoor: Bool) -> [Place] {
            var ranked = JejuSample.rankedPlaces(active: active, preferences: preferences, origin: origin)
            if indoor {
                let inside = ranked.filter { $0.isIndoor == true }
                if inside.count >= 2 { ranked = inside }
            }
            guard ranked.count > 2 else { return ranked }
            let start = (page * 2) % ranked.count
            return Array(ranked[start...] + ranked[..<start])
        }

        func list() -> [Place] {
            let featured = cards
            let ids = Set(featured.map(\.id))
            let remaining = PlaceCatalog.shared.places.filter { !ids.contains($0.id) }
            let complete = remaining.filter { $0.expectedVisitMinutes != nil && $0.isIndoor != nil }
            let others = remaining.filter { $0.expectedVisitMinutes == nil || $0.isIndoor == nil }
            return featured + TravelPreference.ranked(complete + others, by: preferences)
        }
    }

    static func rankedPlaces(active: Bool, preferences: Set<TravelPreference> = [], origin: SavedCourse.Origin? = nil,
                             choose: (([Place]) -> Place?)? = nil) -> [Place] {
        let activeCategories = ["walkingTrail", "beach", "park", "touristAttraction"]
        let calmCategories = ["restaurant", "cafe", "museum", "market"]
        var categories = active ? activeCategories : calmCategories
        if !preferences.isEmpty {
            categories += (active ? calmCategories : activeCategories) + ["sportsFacility"]
        }
        var destinations = self.destinations
        if let location = origin?.location {
            destinations = destinations.map { ($0, $0.distance(from: location)) }
                .sorted { $0.1 < $1.1 }.map { $0.0 }
        }
        destinations = TravelPreference.ranked(destinations, by: preferences)
        let groups = Dictionary(grouping: destinations, by: \.category)
        let places = categories.compactMap { category -> Place? in
            let candidates = groups[category] ?? []
            // 코스 생성은 전체 후보를 검사하며, 선택 불가(nil)도 그대로 유지한다.
            if let choose { return choose(candidates) }
            return discoveryPick(candidates, preferences: preferences)
        }
        return TravelPreference.ranked(places, by: preferences)
    }

    /// 같은 행정구역의 방문 후보 중 취향에 맞고 가까운 곳을 우선한다.
    static func proposal(active: Bool, hours: Int, transport: String = "자동차",
                         preferences: Set<TravelPreference> = [], origin: SavedCourse.Origin? = nil,
                         departingAt: Date? = nil, excluding excluded: Set<String> = [],
                         diversifyMood: Bool = false, weather: (category: Int, plan: String)? = nil) -> [String] {
        if needsNearbyStops(transport), origin == nil { return [] }
        let start = departingAt.map { SavedCourse.minute(of: $0) } ?? 0
        let day = departingAt.map(OpeningHoursWarning.jejuCalendar.startOfDay(for:))
        let deadline = start + hours * 60
        func canVisit(_ stop: Stop) -> Bool {
            guard stop.arrive + stop.stay <= deadline else { return false }
            guard let day else { return true }
            let warning = stop.openingWarning(on: day, includeClosingSoon: false)
            return warning != .closedAtArrival && warning != .closesDuringVisit
        }
        func chooseStop(from candidates: [Place], after ids: [String]) -> Place? {
            func visit(_ place: Place) -> Stop? {
                if ids.isEmpty, needsNearbyStops(transport), let origin, estimatedMinutes(meters: place.distance(from: origin.location), transport: transport) > firstLegLimit { return nil }
                let route = schedule(ids: ids + [place.id], transport: transport, start: start, origin: origin)
                guard route.excessStop(transport: transport, hours: hours) == nil else { return nil }
                return route.stops.last.flatMap { canVisit($0) ? $0 : nil }
            }
            guard var best = candidates.lazy.compactMap(visit).first else { return nil }
            guard let day else { return best.place }
            let matches = preferences.filter { $0.matches(best.place) }.count
            for candidate in candidates where candidate.hasVisitDetails && candidate.id != best.place.id {
                guard preferences.filter({ $0.matches(candidate) }).count == matches, let stop = visit(candidate) else { continue }
                if stop.visitEvidence(on: day) > best.visitEvidence(on: day) { best = stop }
            }
            return best.place
        }
        if let weather, let origin {
            guard weatherTypes.indices.contains(weather.category) else { return [] }
            let indoor = weather.plan == "B"
            let categories = indoor ? weatherTypes[weather.category].indoor : weatherTypes[weather.category].outdoor
            let candidates = destinations.filter { categories.contains($0.category) && (!indoor || $0.isIndoor == true) && !excluded.contains($0.id) }
            func nearest(from location: CLLocation, after ids: [String]) -> Place? {
                let limit = ids.isEmpty ? firstLegLimit : nextLegLimit
                let nearby = candidates.map { ($0, $0.distance(from: location)) }
                    .filter { !ids.contains($0.0.id) && estimatedMinutes(meters: $0.1, transport: transport) <= limit }
                return chooseStop(from: nearby.sorted { $0.1 < $1.1 }.map { $0.0 }, after: ids)
            }
            guard let first = nearest(from: origin.location, after: []) else { return [] }
            let next = nearest(from: CLLocation(latitude: first.latitude, longitude: first.longitude), after: [first.id])
            return [first, next].compactMap { $0?.id }
        }
        let ranked = rankedPlaces(active: active, preferences: preferences, origin: origin) { candidates in
            let candidates = diversifyMood ? candidates.filter { isMoodDestination($0) } : candidates
            if origin == nil, day == nil { return candidates.first }
            return chooseStop(from: candidates.filter { !excluded.contains($0.id) }, after: [])
        }
        let firstEligible = origin == nil && day == nil ? ranked.first : chooseStop(from: ranked, after: [])
        guard let first = firstEligible else { return [] }
        let count = [2: 2, 4: 3, 6: 5][hours] ?? 3
        let nearby = destinations.filter { !excluded.contains($0.id) && $0.id != first.id && $0.category != first.category && $0.region == first.region
            && (!diversifyMood || isMoodDestination($0)) }
            .map { ($0, first.distance(to: $0)) }.sorted { $0.1 < $1.1 }
        var ids = [first.id]
        var candidates = TravelPreference.ranked(nearby.map { $0.0 }, by: preferences)
        var usedCategories = [first.category]
        while ids.count < count {
            // 취향·거리 순서를 유지하며 시간 안에 방문 가능한 새 유형부터 선택한다.
            let fresh = diversifyMood ? candidates.filter { !usedCategories.contains($0.category) } : candidates
            let alternative = chooseStop(from: fresh, after: ids)
            guard let place = alternative ?? (fresh.count < candidates.count ? chooseStop(from: candidates, after: ids) : nil) else { break }
            usedCategories.append(place.category)
            ids.append(place.id)
            candidates.removeAll { $0.id == place.id }
        }
        return ids
    }

    static let transports = ["자동차", "버스", "도보", "자전거"]
    static let cyclingSpeedKmh = 15
    static let firstLegLimit = 30, nextLegLimit = 20
    static func needsNearbyStops(_ transport: String) -> Bool { transport == "도보" || transport == "자전거" }

    static func durationText(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes)분" }
        return "\(minutes / 60)시간" + (minutes % 60 == 0 ? "" : " \(minutes % 60)분")
    }

    /// ODsay는 출발지와 도착지 사이가 700m 이내면 경로 대신 -98을 반환한다.
    static func walksInsteadOfBus(_ transport: String, meters: Double) -> Bool {
        transport == "버스" && meters > 0 && meters <= 700
    }

    static func estimatedMinutes(meters: Double, transport: String) -> Int {
        let minutes: Double
        switch transport {
        case "자전거": minutes = meters * 60 / (Double(cyclingSpeedKmh) * 1000)
        case "버스" where walksInsteadOfBus(transport, meters: meters): minutes = meters * 60 / 4500
        case "버스": minutes = meters / 500 * 1.7
        case "도보": minutes = meters * 60 / 4500
        default: minutes = meters / 500
        }
        return Int(ceil(minutes))
    }

    static func clockText(_ minutes: Int) -> String {
        let clock = String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
        let dayOffset = minutes / (24 * 60)
        if dayOffset == 0 { return clock }
        return dayOffset == 1 ? "다음 날 \(clock)" : "+\(dayOffset)일 \(clock)"
    }

    struct Stop {
        let place: Place
        let travel: Int
        let stay: Int
        let arrive: Int

        func visitEvidence(on day: Date) -> (Int, Int, Int) {
            let hour = (arrive / 60) % 24
            let slot = hour < 12 ? "morning" : (hour < 18 ? "afternoon" : "evening")
            let recommended = hour >= 6 && place.recommendedTimeSlots.contains(slot)
            let hours = openingWarning(on: day, includeClosingSoon: false) == nil ? 1 : 0
            return (hours, recommended ? 1 : 0,
                    (place.courseVisitMinutes == nil ? 0 : 1) + (place.isIndoor == nil ? 0 : 1))
        }

        func openingWarning(on day: Date, includeClosingSoon: Bool) -> OpeningHoursWarning? {
            let arrival = day.addingTimeInterval(TimeInterval(arrive) * 60)
            let departure = arrival.addingTimeInterval(TimeInterval(stay) * 60)
            return OpeningHoursWarning.evaluate(place.openingHours, arrival: arrival, departure: departure,
                                                includeClosingSoon: includeClosingSoon)
        }
    }

    struct Schedule {
        let stops: [Stop]

        /// 추천 전 추정치와 길찾기 후 실제 구간 시간에 같은 기준을 적용한다.
        func excessStop(transport: String, hours: Int) -> Stop? {
            guard JejuSample.needsNearbyStops(transport), let first = stops.first else { return nil }
            let start = first.arrive - first.travel
            let budget = [2: 40, 4: 70, 6: 100][hours] ?? 70
            var travel = 0
            for (index, stop) in stops.enumerated() {
                travel += stop.travel
                if stop.travel > (index == 0 ? firstLegLimit : nextLegLimit) || travel > budget ||
                    stop.arrive + stop.stay - start > hours * 60 { return stop }
            }
            return nil
        }

        var travelMinutes: Int {
            stops.reduce(0) { total, stop in total + stop.travel }
        }
    }

    /// 추천 후보와 길찾기 결과가 없는 구간만 직선거리로 추정한다.
    static func schedule(ids: [String], transport: String, start: Int, origin: SavedCourse.Origin? = nil,
                         legMinutes: [Int: Int] = [:]) -> Schedule {
        var clock = start
        var previous: Place?
        let originLocation = origin?.location
        let stops = PlaceCatalog.shared.resolve(ids).enumerated().map { index, place in
            let meters = previous?.distance(to: place) ?? originLocation.map { place.distance(from: $0) } ?? 0
            let travel = legMinutes[index] ?? estimatedMinutes(meters: meters, transport: transport)
            let stay = place.courseVisitMinutes ?? 55
            let stop = Stop(place: place, travel: travel, stay: stay, arrive: clock + travel)
            previous = place
            clock = stop.arrive + stay
            return stop
        }
        return Schedule(stops: stops)
    }

    static func totalMinutes(ids: [String], transport: String, origin: SavedCourse.Origin? = nil) -> Int {
        schedule(ids: ids, transport: transport, start: 0, origin: origin).travelMinutes
    }

    static let weatherPreviews: [JejuWeatherPreview] = [
        JejuWeatherPreview(sky: .rain, temperatureText: "14°C", detail: "비와 강풍", plan: "B", headline: "지금 여기는 비",
                           guide: ("비가 반가운 제주", "폭포와 숲길에서 만나는 비 오는 날의 풍경", "권역별 비 여부 비교")),
        JejuWeatherPreview(sky: .wind, temperatureText: "15°C", detail: "돌풍", plan: "B", headline: "지금 여기는 강풍",
                           guide: ("바람을 피해 즐기는 제주", "전시와 카페에서 둘러보는 제주", "권역별 돌풍 비교")),
        JejuWeatherPreview(sky: .clear, temperatureText: "18°C", detail: "맑음", plan: "A", headline: "지금 여기는 맑음",
                           guide: ("맑아서 좋은 제주", "바다와 숲길이 또렷하게 보이는 풍경", "권역별 현재 날씨 비교")),
        JejuWeatherPreview(sky: .cloud, temperatureText: "16°C", detail: "흐림", plan: "A", headline: "지금 여기는 흐림",
                           guide: ("흐려도 좋은 제주", "잔잔한 바다와 숲길에서 만나는 풍경", "권역별 현재 날씨 비교")),
        JejuWeatherPreview(sky: .snow, temperatureText: "1°C", detail: "눈", plan: "B", headline: "지금 여기는 눈",
                           guide: ("눈 오는 날 즐기는 제주", "따뜻한 전시 공간과 카페", "권역별 눈 소식 확인")),
    ]

    private static let weatherTypes: [(name: String, outdoor: [String], indoor: [String])] = [
        ("액티비티", ["walkingTrail", "beach"], ["museum", "cafe"]),
        ("웰니스", ["park", "walkingTrail"], ["museum", "cafe"]),
        ("맛집 탐방", ["restaurant", "market"], ["restaurant", "cafe"])
    ]
    static let weatherCategories: [(name: String, planA: [String], planB: [String])] = {
        func picks(_ categories: [String], indoor: Bool) -> [String] {
            let candidates = destinations.filter { categories.contains($0.category) && (!indoor || $0.isIndoor == true) }
            guard let first = candidates.first else { return [] }
            let next = candidates.dropFirst().min { first.distance(to: $0) < first.distance(to: $1) }
            return [first, next].compactMap { $0?.id }
        }
        return weatherTypes.map { ($0.name, picks($0.outdoor, indoor: false), picks($0.indoor, indoor: true)) }
    }()
}

/// 기존 샘플 모델을 참조하는 화면의 호환용 값. 목록 전체를 복제하지 않는다.
struct PlaceEntry {
    let place: Place?
    var id: String { place?.id ?? "" }
    var title: String { place?.name ?? "장소 정보 없음" }
    var image: UIImage? { place?.image }
    static func find(_ id: String) -> PlaceEntry? {
        PlaceCatalog.shared.byID[id].map { PlaceEntry(place: $0) }
    }
    var filter: String { place?.filter ?? "" }
    var badge: String { place?.categoryName ?? "미확인" }
    var isIndoor: Bool { place?.isIndoor == true }
    var stayMinutes: Int64 { place?.expectedVisitMinutes ?? 55 }
    var summary: String { place?.address ?? "" }
    var story: String { place?.details ?? "장소 목록을 확인해 주세요." }
}

enum Itinerary {
    static func contains(_ id: String) -> Bool { JourneyStore.shared.ids(.itinerary).contains(id) }
    static func toggle(_ id: String) {
        guard PlaceCatalog.shared.byID[id] != nil else { return }
        JourneyStore.shared.toggle(.itinerary, id: id)
    }
}

/// 한라산과 일반 코스가 같은 저장 목록을 사용한다.
enum SavedCourses {
    enum Action {
        case save, viewCourses, update

        init(saved: Bool, modified: Bool) {
            self = modified ? .update : saved ? .viewCourses : .save
        }

        var title: String {
            switch self {
            case .save: "코스 저장"
            case .viewCourses: "저장한 코스 보기"
            case .update: "수정 내용 저장"
            }
        }

        var symbol: String {
            switch self {
            case .save: "heart"
            case .viewCourses: "arrow.right"
            case .update: "checkmark"
            }
        }
    }

    static var all: [SavedCourse] { JourneyStore.shared.courses }

    // 복원한 코스도 원래 저장 시각을 사용하고, 시각이 같으면 나중에 등록된 항목을 먼저 표시한다.
    static func recentFirst(_ courses: [SavedCourse]) -> [SavedCourse] {
        courses.reversed().sorted {
            ($0.savedAt ?? .distantPast) > ($1.savedAt ?? .distantPast)
        }
    }

    static func match(_ course: SavedCourse) -> SavedCourse? {
        all.first { $0.matchesRoute(course) }
    }

    static func save(_ course: SavedCourse, from owner: UIViewController, completion: @escaping () -> Void) {
        let store = JourneyStore.shared
        var record = course
        if record.savedAt == nil {
            record.savedAt = Date()
            record.savedArea = TripStartStore.current?.region.buttonTitle
        }
        func write(replacing oldest: SavedCourse?) {
            if store.saveCourse(record, replacing: oldest) {
                completion()
            } else {
                let alert = UIAlertController(title: "저장하지 못했어요", message: store.errorMessage ?? "코스에 포함된 장소를 확인해 주세요.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "확인", style: .default))
                owner.present(alert, animated: true)
            }
        }
        let records = all
        if records.count >= JourneyStore.courseLimit, !records.contains(where: { $0.key == record.key }),
           let oldest = records.min(by: { ($0.savedAt ?? .distantPast) < ($1.savedAt ?? .distantPast) }) {
            let alert = UIAlertController(title: "가장 오래된 코스를 지울까요?", message: "최대 30개까지 저장할 수 있어요. ‘\(oldest.title)’을 삭제하고 저장합니다.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "취소", style: .cancel))
            alert.addAction(UIAlertAction(title: "삭제하고 저장", style: .destructive) { _ in write(replacing: oldest) })
            owner.present(alert, animated: true)
        } else {
            write(replacing: nil)
        }
    }
}

enum FavoritePlaces {
    static var ids: [String] { JourneyStore.shared.ids(.favorite) }
    static var entries: [PlaceEntry] { ids.compactMap { PlaceEntry.find($0) } }
}
