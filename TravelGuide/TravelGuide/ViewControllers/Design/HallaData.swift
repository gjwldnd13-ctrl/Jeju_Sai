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
        case .ridge: "윗세오름 능선"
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
    var difficultySections: [Place.TrailAccess.TrailSection] { access.sections ?? bundledPlace?.trailAccess?.sections ?? [] }
    var roundTripMinutes: Int? { place.summitRoute?.roundTripMinutes }
    var summary: String { place.openingHours.note ?? place.address }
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

struct HallaFacility {
    enum Kind: CaseIterable {
        case stay, food, store

        var title: String {
            switch self {
            case .stay: "숙박"
            case .food: "식당"
            case .store: "편의점"
            }
        }

        var category: String {
            switch self {
            case .stay: "lodging"
            case .food: "restaurant"
            case .store: "convenienceStore"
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
}

struct HallaEntry {
    let gate: String
    let gateName: String
    let left: Int?
    let early: Bool
    let afterCutoff: Bool
    let lateDescent: Bool
    let descentEstimate: String?

    var ok: Bool { !early && !afterCutoff && !lateDescent }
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
    var date = Date()

    static let startHours = [5, 7, 9, 11]

    func course(_ id: String) -> HallaCourse? { data.course(id) }

    func entry(for course: HallaCourse) -> HallaEntry {
        let season = course.season(on: date)
        let gate = course.cutoff(in: season)
        let start = startHour * 60 + startMinute
        let gateLimit = Self.minutes(gate)
        let gateArrival = course.checkpointName == nil ? start : course.place.usageTime?.minutesToCheckpoint.map { start + $0 }
        let left = gateArrival.map { gateLimit - $0 }
        let arrival = course.climbMinutes.map { start + $0 }
        let descentLimit = course.descent.map { Self.minutes(course.descentTime($0, in: season)) }
        let lateDescent = arrival.flatMap { time in descentLimit.map { time > $0 } } ?? false
        return HallaEntry(gate: gate, gateName: course.checkpointName ?? "입산", left: left,
                          early: start < Self.minutes(course.access.opensAt),
                          afterCutoff: (left ?? (gateLimit - start)) < 0,
                          lateDescent: lateDescent, descentEstimate: arrival.map(Self.clock))
    }

    func stages(for course: HallaCourse) -> [HallaStage] {
        let start = startHour * 60 + startMinute
        let season = course.season(on: date)
        let gate = course.cutoff(in: season)
        let startNote = course.checkpointName == nil ? "출발 \(Self.clock(start)) · 입산 마감 \(gate)" : "출발 \(Self.clock(start))"
        var stages = [HallaStage(name: course.trailhead, note: startNote, art: course.art)]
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
        let arrival = course.roundTripMinutes.map { "복귀 예상 \(Self.clock(start + $0))" } ?? "복귀 소요 시간 공식 안내 확인"
        stages.append(HallaStage(name: "\(course.trailhead) 복귀", note: arrival, art: course.art))
        return stages
    }

    func recommended() -> HallaCourse? {
        let order: [String]
        switch goal {
        case .summit: order = ["seongpanak", "gwaneumsa", "yeongsil", "eorimok"]
        case .short: order = ["eoseungsaengak", "seokguram"]
        case .ridge: order = isActivePace ? ["eorimok", "yeongsil", "donnaeko"] : ["yeongsil", "eorimok", "donnaeko"]
        }
        let candidates = order.compactMap(course)
        return candidates.first { entry(for: $0).ok } ?? candidates.first ?? data.courses.first
    }

    static func minutes(_ clock: String) -> Int {
        let parts = clock.split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }

    static func clock(_ total: Int) -> String {
        let day = ((total % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", day / 60, day % 60)
    }

    static func duration(_ minutes: Int) -> String {
        let hour = minutes / 60, rest = minutes % 60
        return hour > 0 ? "\(hour)시간\(rest > 0 ? " \(rest)분" : "")" : "\(rest)분"
    }
}
