import Foundation
import CoreLocation

enum HallaSeason {
    case winter, summer

    var name: String { self == .winter ? "동절기" : "하절기" }

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .gmt
        return calendar
    }()
}

enum HallaGoal: String, CaseIterable {
    case summit, ridge, short

    var title: String {
        switch self {
        case .summit: "정상(백록담) 도전"
        case .ridge: "능선·남벽 탐방"
        case .short: "가벼운 산책"
        }
    }
}

struct HallaCourse {
    static let ids = ["seongpanak", "gwaneumsa", "eorimok", "yeongsil", "donnaeko", "eoseungsaengak", "seokguram"]

    let id: String
    let place: Place
    let access: Place.TrailAccess
    let bundledPlace: Place?

    var name: String { place.name }
    var requiresReservation: Bool { place.reservationPolicy != nil }
    var goal: HallaGoal {
        switch id {
        case "seongpanak", "gwaneumsa": .summit
        case "eoseungsaengak", "seokguram": .short
        default: .ridge
        }
    }
    var type: String {
        switch goal {
        case .summit: "정상 코스"
        case .ridge: "일반 코스"
        case .short: "짧은 코스"
        }
    }
    var trailhead: String {
        access.from ?? bundledPlace?.trailAccess?.from ?? place.reservationPolicy?.sections.first?.from ?? "\(name) 입구"
    }
    var checkpointName: String? { place.summitCheckpoint?.name }
    var officialDestination: String? { access.to ?? bundledPlace?.trailAccess?.to }
    var descent: Place.TrailAccess.Checkpoint? {
        guard let destination = officialDestination else { return access.descentPoints.first }
        return access.descentPoints.first { $0.name == destination }
    }
    var destination: String? { officialDestination ?? descent?.name }
    var climbMinutes: Int? {
        place.summitRoute?.oneWayMinutes ?? place.usageTime?.oneWayMinutes ?? place.usageTime?.ascentMinutes
            ?? bundledPlace?.usageTime?.oneWayMinutes
    }
    var difficultySections: [Place.TrailAccess.TrailSection] {
        for sections in [access.sections, bundledPlace?.trailAccess?.sections] {
            if let sections, !sections.isEmpty { return sections }
        }
        return HallaOfficialDifficulty.sections(for: id)
    }
    var difficultySourceURL: URL? {
        [HallaOfficialDifficulty.source(for: id), place.usageTime?.sourceURL, access.sourceURL]
            .compactMap { $0 }.compactMap { URL(string: $0) }
            .first { url in
                guard url.scheme == "https", let host = url.host else { return false }
                return host == "jeju.go.kr" || host.hasSuffix(".jeju.go.kr")
                    || host == "mpva.go.kr" || host.hasSuffix(".mpva.go.kr")
            }
    }
    var roundTripMinutes: Int? { place.summitRoute?.roundTripMinutes }
    var summary: String { place.openingHours.note ?? place.address }
    /// 목록에서는 운영 안내 전체 대신 이동 구간만 간단히 보여 준다.
    var shortSummary: String { routeLabels.joined(separator: " → ") }
    var hasContinuousDifficultySections: Bool {
        let sections = difficultySections
        guard sections.first?.from == trailhead, sections.last?.to == destination else { return false }
        return zip(sections, sections.dropFirst()).allSatisfy { pair in pair.0.to == pair.1.from }
    }
    var art: String { requiresReservation ? "ArtForest" : "ArtTerrain" }
    var mapCredit: String { ["한라산 · 카탈로그 등록 위치", place.coordinateCredit].compactMap { $0 }.joined(separator: "\n") }

    var routeLabels: [String] { [trailhead, checkpointName, destination].compactMap { $0 } }

    var durationFacts: [String] {
        let meters = place.summitRoute?.oneWayDistanceMeters ?? access.oneWayDistanceMeters ?? bundledPlace?.trailAccess?.oneWayDistanceMeters
        let distance = meters.map { "편도 \((Double($0) / 1_000).formatted())km" }
        let duration = roundTripMinutes.map { "왕복 약 \(HallaPlanner.duration($0))" }
            ?? climbMinutes.map { "편도 약 \(HallaPlanner.duration($0))" }
        let usageTime = place.usageTime
        let bounds = [usageTime?.minimumMinutes, usageTime?.maximumMinutes].compactMap { $0 }
        let range = Set(bounds).sorted().map(HallaPlanner.duration).joined(separator: "–")
        let direction = usageTime?.direction == "loop" ? "순환" : "편도"
        let publishedRange = range.isEmpty ? nil : "\(direction) \(range)"
        return [distance, duration ?? publishedRange].compactMap { $0 }
    }

    var durationSummary: String {
        durationFacts.isEmpty ? "거리·소요 시간 공식 안내 확인" : durationFacts.joined(separator: " · ")
    }

    func season(on date: Date) -> HallaSeason {
        var calendar = HallaSeason.calendar
        calendar.timeZone = TimeZone(identifier: access.timeZone) ?? calendar.timeZone
        return access.summerMonths.contains(calendar.component(.month, from: date)) ? .summer : .winter
    }

    func cutoff(in season: HallaSeason) -> String {
        season == .winter ? access.winterCutoff : access.summerCutoff
    }

    func descentTime(_ point: Place.TrailAccess.Checkpoint, in season: HallaSeason) -> String {
        season == .winter ? point.winterTime : point.summerTime
    }
}

/// DB에 구간 등급이 없는 정상 코스의 공식 안내 보완값(2026-12-17 확인).
/// 서버·번들에 구간이 있으면 그 값을 우선한다. 경계 이름은 공식 표기를 그대로 보존한다.
private enum HallaOfficialDifficulty {
    static func source(for id: String) -> String? {
        switch id {
        case "seongpanak": "https://visithalla.jeju.go.kr/contents/contents.do?id=61&language=ko_KR"
        case "gwaneumsa": "https://visithalla.jeju.go.kr/contents/contents.do?id=62&language=ko_KR"
        default: nil
        }
    }

    static func sections(for id: String) -> [Place.TrailAccess.TrailSection] {
        let points: [String]
        let grades: [String]
        switch id {
        case "seongpanak":
            points = ["탐방안내소", "속밭", "사라악샘", "진달래밭 대피소", "정상(백록담)"]
            grades = ["C", "C", "B", "A"]
        case "gwaneumsa":
            points = ["산악박물관", "탐라계곡", "삼각봉대피소", "용진각", "정상(백록담)"]
            grades = ["B", "A", "C", "A"]
        default:
            return []
        }
        return grades.indices.map {
            Place.TrailAccess.TrailSection(from: points[$0], to: points[$0 + 1], difficulty: grades[$0])
        }
    }
}

struct HallaFacility {
    enum Kind: CaseIterable {
        case stay, food, store, cafe

        var title: String {
            switch self {
            case .stay: "숙박"
            case .food: "식당"
            case .store: "편의점"
            case .cafe: "카페"
            }
        }

        var category: String {
            switch self {
            case .stay: "lodging"
            case .food: "restaurant"
            case .store: "convenienceStore"
            case .cafe: "cafe"
            }
        }
    }

    let place: Place
    let kind: Kind
    let distance: Double

    var type: String { kind.title }
    var distanceLabel: String {
        "직선거리 \(distance.formatted(.number.precision(.fractionLength(1))))km"
    }
}

struct HallaStage {
    let name: String
    let note: String
    let art: String
    let section: Place.TrailAccess.TrailSection?

    init(name: String, note: String, art: String, section: Place.TrailAccess.TrailSection? = nil) {
        self.name = name
        self.note = note
        self.art = art
        self.section = section
    }

    var difficultyText: String? { section?.difficultyLabel.map { "공식 구간 난이도 · \($0)" } }
}

extension Place.TrailAccess.TrailSection {
    nonisolated var difficultyLabel: String? {
        switch difficulty {
        case "A": "어려움(A)"
        case "B": "보통(B)"
        case "C": "쉬움(C)"
        default: nil
        }
    }
}

struct HallaTimeCheck {
    let name: String
    let cutoff: String
    let limit: Int
    let arrival: Int
    /// 구간별 시간이 없을 때 목적지까지의 전체 시간을 상한으로 썼는지 여부.
    let usesUpperBound: Bool
    var remaining: Int { limit - arrival }
}

struct HallaEntry {
    let gate: String
    let gateName: String
    let early: Bool
    let checks: [HallaTimeCheck]
    let missingChecks: [String]
    var minimumSlack: Int? { checks.map(\.remaining).min() }
    var ok: Bool {
        !early && missingChecks.isEmpty && !checks.isEmpty && checks.allSatisfy { $0.remaining > 0 }
    }
}

struct HallaRecommendationCandidate {
    let course: HallaCourse
    let entry: HallaEntry
    let preferenceMatches: Int
    let difficultyRank: Int?
    let distanceMeters: Double?

    var reason: String {
        ["예상 마감 여유 최소 \(HallaPlanner.duration(entry.minimumSlack ?? 0))", additionalReason]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var additionalReason: String {
        var parts = [String]()
        if preferenceMatches > 0 { parts.append("여행 성향 일치") }
        if let distanceMeters {
            parts.append("입구까지 직선 \((distanceMeters / 1_000).formatted(.number.precision(.fractionLength(1))))km")
        }
        return parts.joined(separator: " · ")
    }
}

protocol HallaDataSource {
    var courses: [HallaCourse] { get }
    func course(_ id: String) -> HallaCourse?
    func parking(for course: HallaCourse) -> [Place]
    func facilities(_ kind: HallaFacility.Kind, near course: HallaCourse) -> [HallaFacility]
}

struct CatalogHallaData: HallaDataSource {
    var courses: [HallaCourse] { HallaCourse.ids.compactMap(course) }

    func course(_ id: String) -> HallaCourse? {
        let key = "jeju-hallasan-\(id)"
        let bundled = PlaceCatalog.bundled.byID[key]
        if let place = PlaceCatalog.shared.byID[key], let access = place.trailAccess {
            return HallaCourse(id: id, place: place, access: access, bundledPlace: bundled)
        }
        guard let bundled, let access = bundled.trailAccess else { return nil }
        return HallaCourse(id: id, place: bundled, access: access, bundledPlace: nil)
    }

    func parking(for course: HallaCourse) -> [Place] {
        var lots = [String: Place]()
        for catalog in [PlaceCatalog.bundled, PlaceCatalog.shared] {
            for place in catalog.places where place.category == "parking" &&
                (place.trailPlaceId == course.place.id || place.id == course.access.parkingPlaceId) {
                lots[place.id] = place
            }
        }
        return lots.values.sorted {
            ($0.id == course.access.parkingPlaceId ? 0 : 1, $0.name, $0.id) <
                ($1.id == course.access.parkingPlaceId ? 0 : 1, $1.name, $1.id)
        }
    }

    func facilities(_ kind: HallaFacility.Kind, near course: HallaCourse) -> [HallaFacility] {
        let start = CLLocation(latitude: course.place.latitude, longitude: course.place.longitude)
        let facilities = PlaceCatalog.shared.places.lazy.filter {
            $0.category == kind.category || $0.additionalCategories?.contains(kind.category) == true
        }.map { place in
            let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
            return HallaFacility(place: place, kind: kind, distance: start.distance(from: location) / 1_000)
        }
        return Array(facilities.sorted { ($0.distance, $0.place.id) < ($1.distance, $1.place.id) }.prefix(5))
    }
}

struct HallaPlanner {
    let data: HallaDataSource
    var goal: HallaGoal
    var startHour: Int
    var startMinute = 0
    var isActivePace = false
    var preferences: Set<TravelPreference> = []
    var origin: CLLocationCoordinate2D?
    var date = Date()

    static let startHours = [5, 7, 9, 11]

    func course(_ id: String) -> HallaCourse? { data.course(id) }

    /// 안전 조건을 검증할 수 없으면 추천 가능으로 처리하지 않는다.
    func entry(for course: HallaCourse) -> HallaEntry {
        let season = course.season(on: date)
        let entranceGate = course.cutoff(in: season)
        let start = startHour * 60 + startMinute
        var checks: [HallaTimeCheck] = []
        var missing: [String] = []
        if !(0..<24).contains(startHour) || !(0..<60).contains(startMinute) { missing.append("출발 시각") }
        let opening = Self.validMinutes(course.access.opensAt)
        if opening == nil { missing.append("입산 시작 시각") }
        if TimeZone(identifier: course.access.timeZone) == nil { missing.append("탐방로 시간대") }
        if course.goal == .summit && course.place.summitCheckpoint == nil { missing.append("중간 통제소 기준") }
        if course.goal != .short && course.access.descentPoints.isEmpty { missing.append("하산 시작 마감 기준") }
        func add(_ name: String, cutoff: String, minutes: Int?, upperBound: Bool = false, allowZero: Bool = false) {
            guard let limit = Self.validMinutes(cutoff) else { missing.append("\(name) 마감 시각"); return }
            guard let minutes, minutes > 0 || (allowZero && minutes == 0) else { missing.append("\(name)까지 이동 시간"); return }
            checks.append(HallaTimeCheck(name: name, cutoff: cutoff, limit: limit,
                                         arrival: start + minutes, usesUpperBound: upperBound))
        }
        add("입구 입산", cutoff: entranceGate, minutes: 0, allowZero: true)
        var gate = entranceGate
        if let checkpoint = course.place.summitCheckpoint {
            var calendar = HallaSeason.calendar
            if TimeZone(identifier: checkpoint.timeZone) == nil { missing.append("\(checkpoint.name) 시간대") }
            calendar.timeZone = TimeZone(identifier: checkpoint.timeZone) ?? calendar.timeZone
            gate = checkpoint.summerMonths.contains(calendar.component(.month, from: date))
                ? checkpoint.summerCutoff : checkpoint.winterCutoff
            add("\(checkpoint.name) 통과", cutoff: gate, minutes: course.place.usageTime?.minutesToCheckpoint)
        }
        let climb = course.climbMinutes
        func key(_ value: String) -> String {
            value.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "대피소", with: "")
        }
        let path = course.difficultySections.first.map { [$0.from] + course.difficultySections.map(\.to) } ?? []
        func isKnownWaypoint(_ name: String) -> Bool {
            course.hasContinuousDifficultySections && path.contains { key($0) == key(name) }
        }
        if let cutoff = course.access.southWallCutoff {
            let endpoints = cutoff.name.components(separatedBy: "→").map(key)
            let positions = endpoints.compactMap { endpoint in path.firstIndex { key($0) == endpoint } }
            let isKnownSection = course.hasContinuousDifficultySections && endpoints.count == 2
                && positions.count == 2 && positions[0] < positions[1]
            add("\(cutoff.name) 통과", cutoff: course.descentTime(cutoff, in: season),
                minutes: isKnownSection ? climb : nil, upperBound: true)
        }
        for point in course.access.descentPoints {
            let isDestination = course.destination.map { key($0) == key(point.name) } ?? false
            let canBoundArrival = isDestination || isKnownWaypoint(point.name)
            add("\(point.name) 하산 시작", cutoff: course.descentTime(point, in: season),
                minutes: canBoundArrival ? climb : nil, upperBound: !isDestination)
        }
        return HallaEntry(gate: gate, gateName: course.checkpointName ?? "입산",
                          early: opening.map { start < $0 } ?? false, checks: checks,
                          missingChecks: Array(Set(missing)).sorted())
    }

    func stages(for course: HallaCourse) -> [HallaStage] {
        let start = startHour * 60 + startMinute
        let season = course.season(on: date)
        let gate = course.cutoff(in: season)
        let startNote = course.checkpointName == nil ? "출발 \(Self.clock(start)) · 입산 마감 \(gate)" : "출발 \(Self.clock(start))"
        var stages = [HallaStage(name: course.trailhead, note: startNote, art: course.art)]
        if course.hasContinuousDifficultySections {
            for section in course.difficultySections {
                var notes = ["\(section.from) → \(section.to)"]
                if section.to == course.checkpointName {
                    notes.append("통과 마감 \(gate)")
                }
                if section.to == course.destination, let minutes = course.climbMinutes {
                    notes.append("도착 예상 \(Self.clock(start + minutes))")
                }
                if let point = course.access.descentPoints.first(where: {
                    $0.name == section.to || "\($0.name)대피소" == section.to
                }) {
                    notes.append("하산 시작 마감 \(course.descentTime(point, in: season))")
                }
                stages.append(HallaStage(name: section.to, note: notes.joined(separator: " · "),
                                         art: section.to == course.destination ? "ArtTerrain" : "ArtForest", section: section))
            }
        } else {
            if let checkpoint = course.checkpointName {
                let estimate = course.place.usageTime?.minutesToCheckpoint.map { "도착 예상 \(Self.clock(start + $0)) · " } ?? ""
                stages.append(HallaStage(name: checkpoint, note: "\(estimate)통과 마감 \(gate)", art: "ArtForest"))
            }
            if let destination = course.destination {
                var details = [course.climbMinutes.map { "도착 예상 \(Self.clock(start + $0))" }].compactMap { $0 }
                if let descent = course.descent {
                    details.append("하산 시작 마감 \(course.descentTime(descent, in: season))")
                }
                stages.append(HallaStage(name: destination, note: details.joined(separator: " · "), art: "ArtTerrain"))
            }
        }
        let arrival = course.roundTripMinutes.map { "복귀 예상 \(Self.clock(start + $0))" } ?? "복귀 소요 시간 공식 안내 확인"
        stages.append(HallaStage(name: "\(course.trailhead) 복귀", note: arrival, art: course.art))
        return stages
    }

    /// 1시간 이하는 기존 화면의 마감 임박 구간이므로 비교는 허용하되 대표 추천은 하지 않는다.
    static let recommendationBufferMinutes = 60

    func candidates() -> [HallaRecommendationCandidate] {
        data.courses.filter { $0.goal == goal }.compactMap { course -> HallaRecommendationCandidate? in
            let entry = entry(for: course)
            guard entry.ok else { return nil }
            let ranks = course.difficultySections.compactMap { ["C": 0, "B": 1, "A": 2][$0.difficulty] }
            let difficulty = !ranks.isEmpty && ranks.count == course.difficultySections.count ? ranks.max() : nil
            let distance = origin.map {
                CLLocation(latitude: $0.latitude, longitude: $0.longitude)
                    .distance(from: CLLocation(latitude: course.place.latitude, longitude: course.place.longitude))
            }
            return HallaRecommendationCandidate(course: course, entry: entry,
                preferenceMatches: preferences.filter { $0.matches(course.place) }.count,
                difficultyRank: difficulty, distanceMeters: distance)
        }.sorted { lhs, rhs in
            if lhs.entry.minimumSlack != rhs.entry.minimumSlack { return (lhs.entry.minimumSlack ?? 0) > (rhs.entry.minimumSlack ?? 0) }
            if lhs.preferenceMatches != rhs.preferenceMatches { return lhs.preferenceMatches > rhs.preferenceMatches }
            // 미확인을 쉬운 등급으로 취급하지 않는다. 등급 미확인은 동점 시 확인된 후보 뒤에 둔다.
            if lhs.difficultyRank != rhs.difficultyRank { return (lhs.difficultyRank ?? 3) < (rhs.difficultyRank ?? 3) }
            if lhs.distanceMeters != rhs.distanceMeters { return (lhs.distanceMeters ?? .infinity) < (rhs.distanceMeters ?? .infinity) }
            return lhs.course.id < rhs.course.id
        }
    }

    func recommended() -> HallaCourse? {
        candidates().first { ($0.entry.minimumSlack ?? 0) > Self.recommendationBufferMinutes }?.course
    }

    nonisolated static func validMinutes(_ clock: String) -> Int? {
        let parts = clock.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    nonisolated static func minutes(_ clock: String) -> Int {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    nonisolated static func clock(_ total: Int) -> String {
        let day = ((total % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", day / 60, day % 60)
    }

    nonisolated static func duration(_ minutes: Int) -> String {
        let hour = minutes / 60, rest = minutes % 60
        return hour > 0 ? "\(hour)시간\(rest > 0 ? " \(rest)분" : "")" : "\(rest)분"
    }
}
