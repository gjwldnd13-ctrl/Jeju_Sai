import MapKit

/// 확정된 코스만 구간별로 조회한다. 출발지가 없으면 첫 장소부터 시작한다.
@MainActor
final class CourseDirections {
    private struct Leg: Hashable {
        let from: SavedCourse.Origin
        let to: SavedCourse.Origin
        let transport: String
        let walksInsteadOfBus: Bool

        var usesTransit: Bool { transport == "버스" && !walksInsteadOfBus }

        var request: MKDirections.Request {
            let request = MKDirections.Request()
            request.source = MKMapItem(location: from.location, address: nil)
            request.destination = MKMapItem(location: to.location, address: nil)
            switch transport {
            case "도보", "자전거": request.transportType = .walking
            case "버스": request.transportType = usesTransit ? .transit : .walking
            default: request.transportType = .automobile
            }
            return request
        }
    }

    private struct Result {
        let minutes: Int
        let path: MKPolyline?
        var bus: ODsayBus?
        let fetched = Date()
        var hasPath: Bool { path != nil || bus?.lines.isEmpty == false }
    }

    // 구간별 조회 결과만 공유한다. 화면을 떠날 때 다른 화면의 요청까지 취소하지 않는다.
    private static var recent: [Leg: Result] = [:]
    private var cache: [Leg: Result] = [:]

    private func remember(_ result: Result?, for leg: Leg) {
        // 같은 구간을 동시에 조회한 경우 먼저 도착한 결과를 유지한다.
        if Self.recent[leg] == nil { Self.recent[leg] = result }
        cache[leg] = Self.recent[leg]
    }

    private var legs: [Int: Leg] = [:]
    private var task: Task<Void, Never>?
    private var current: MKDirections?
    private var busRequest: Task<ODsayBus?, Never>?
    var hasCompleteRoute: Bool { minutes.count == legs.count }
    var loading: Bool { task != nil }
    var minutes: [Int: Int] { legs.compactMapValues { cache[$0]?.minutes } }

    func bus(at index: Int) -> ODsayBus? { legs[index].flatMap { cache[$0]?.bus } }
    var usesODsay: Bool { legs.values.contains { cache[$0]?.bus != nil } }
    var includesShortWalk: Bool { legs.values.contains(where: \.walksInsteadOfBus) }

    func travelNote(at index: Int) -> String? {
        guard let leg = legs[index] else { return nil }
        if leg.walksInsteadOfBus { return "직선거리 700m 이내 · 도보 이동" }
        if leg.transport == "자전거", cache[leg]?.path != nil { return "도보 경로 기준" }
        return nil
    }

    var summary: String {
        if legs.isEmpty { return "첫 장소에서 시작" }
        if loading { return "경로 조회 중" }
        let hasGaps = minutes.count < legs.count
        if legs.values.first?.transport == "자전거" {
            if minutes.isEmpty { return "직선거리 기준" }
            return hasGaps ? "도보 경로 참고 · 점선은 직선 표시" : "도보 경로 기준"
        }
        if includesShortWalk || usesODsay {
            let label: String
            if !legs.values.contains(where: \.usesTransit) { label = "700m 이내 · 도보" }
            else { label = includesShortWalk ? "버스 + 도보" : "버스 노선" }
            guard legs.values.allSatisfy({ cache[$0]?.hasPath == true }) else {
                return label + " · 점선은 직선 표시"
            }
            let connectors = lines.compactMap { $0 as? BusConnector }
            if connectors.isEmpty { return label }
            return label + (connectors.allSatisfy(\.isWalk) ? " · 점선은 도보 구간" : " · 점선은 직선 표시")
        }
        if hasGaps { return "점선 구간은 직선거리 기준" }
        if legs.values.first?.transport == "버스" { return "대중교통 시간 · 직선 표시" }
        return "지도 경로 기준"
    }

    var lines: [MKPolyline] {
        legs.sorted { $0.key < $1.key }.flatMap { _, leg -> [MKPolyline] in
            if let lines = cache[leg]?.bus?.lines, !lines.isEmpty { return lines }
            if let path = cache[leg]?.path { return [path] }
            let line = MKPolyline(coordinates: [leg.from.location.coordinate, leg.to.location.coordinate], count: 2)
            line.subtitle = "직선"
            return [line]
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        busRequest?.cancel()
        busRequest = nil
        current?.cancel()
        current = nil
    }

    func update(places: [Place], origin: SavedCourse.Origin?, transport: String,
                fetchMissing: Bool = true, isDragging: @escaping () -> Bool,
                completed: @escaping () -> Void) {
        cancel()
        let cutoff = Date().addingTimeInterval(-300)
        Self.recent = Self.recent.filter { $0.value.fetched > cutoff }
        cache.removeAll(keepingCapacity: true)
        legs.removeAll()
        var previous = origin
        for (index, place) in places.enumerated() {
            let next = SavedCourse.Origin(latitude: place.latitude, longitude: place.longitude)
            if let previous, previous != next {
                let walk = JejuSample.walksInsteadOfBus(transport, meters: place.distance(from: previous.location))
                let leg = Leg(from: previous, to: next, transport: transport, walksInsteadOfBus: walk)
                legs[index] = leg
                cache[leg] = Self.recent[leg]
            }
            previous = next
        }
        guard fetchMissing else { return }
        let pending = legs.keys.sorted().compactMap { legs[$0] }.filter { cache[$0] == nil }
        guard !pending.isEmpty else { return }
        task = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            // 연결이 불안정해도 저장을 오래 막지 않고 남은 구간은 추정값을 쓴다.
            let deadline = ContinuousClock.now + .seconds(12)
            let timeout = Task { [weak self] in
                do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
                self?.current?.cancel()
                self?.busRequest?.cancel()
            }
            defer { timeout.cancel() }
            for leg in pending where ContinuousClock.now < deadline {
                guard !Task.isCancelled else { return }
                if let cached = Self.recent[leg] {
                    self?.cache[leg] = cached
                    continue
                }
                if leg.usesTransit {
                    let lookup = Task { await ODsayBus.route(from: leg.from, to: leg.to) }
                    self?.busRequest = lookup
                    let bus = await lookup.value
                    guard !Task.isCancelled else { return }
                    self?.busRequest = nil
                    if let bus {
                        self?.remember(Result(minutes: bus.minutes, path: nil, bus: bus), for: leg)
                        continue
                    }
                    if ContinuousClock.now >= deadline { break }
                }
                let directions = MKDirections(request: leg.request)
                self?.current = directions
                let result: Result?
                if leg.usesTransit {
                    // MapKit은 대중교통의 경로선 없이 예상 시간만 제공한다.
                    result = (try? await directions.calculateETA()).map {
                        Result(minutes: Int(ceil($0.expectedTravelTime / 60)), path: nil)
                    }
                } else {
                    result = (try? await directions.calculate())?.routes.first.map { route in
                        let minutes = leg.transport == "자전거"
                            ? JejuSample.estimatedMinutes(meters: route.distance, transport: leg.transport)
                            : Int(ceil(route.expectedTravelTime / 60))
                        return Result(minutes: minutes, path: route.polyline)
                    }
                }
                guard !Task.isCancelled else { return }
                self?.remember(result, for: leg)
                self?.current = nil
            }
            while isDragging() {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
            self?.task = nil
            completed()
        }
    }

    deinit {
        task?.cancel()
        busRequest?.cancel()
    }
}
