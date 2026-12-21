import MapKit

/// 버스 한 대의 노선은 여러 선으로 나뉠 수 있다. 환승 핀은 첫 선에만 둔다.
final class BusLine: MKPolyline {
    var ride = 0
    var transfer: MKPointAnnotation?
}

/// 같은 버스의 노선 데이터가 끊어진 곳은 정류장 간 도보 이동과 구분한다.
final class BusConnector: MKPolyline {
    var isWalk = false
}

struct ODsayBus {
    let minutes: Int
    let steps: [(text: String, ride: Int?)]
    let lines: [MKPolyline]

    private struct Response<T: Decodable>: Decodable {
        let result: T?
        let error: [String: String]?
    }
    private struct Search: Decodable { let path: [Path] }
    private struct Path: Decodable {
        struct Info: Decodable {
            let totalTime: Int
            let mapObj: String?
        }
        let pathType: Int
        let info: Info
        let subPath: [Step]
    }
    private struct Step: Decodable {
        struct Lane: Decodable { let busNo: String? }
        let trafficType: Int
        let sectionTime: Int?
        let startName, endName: String?
        let lane: [Lane]?
        var number: String { lane?.first?.busNo.map { $0.hasSuffix("번") ? $0 : $0 + "번" } ?? "버스" }
    }

    private struct Geometry: Decodable {
        struct Point: Decodable { let x, y: Double }
        struct Section: Decodable { let graphPos: [Point] }
        struct Lane: Decodable { let section: [Section] }
        let lane: [Lane]

        func lines(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D, steps: [Step]) -> [MKPolyline] {
            let rides = steps.enumerated().filter { $0.element.trafficType == 2 }
            guard lane.count == rides.count, lane.allSatisfy({ !$0.section.isEmpty }) else { return [] }
            var lines: [MKPolyline] = []
            var last = start
            func connect(to next: CLLocationCoordinate2D, isWalk: Bool) {
                guard MKMapPoint(last).distance(to: MKMapPoint(next)) > 1 else { return }
                let line = BusConnector(coordinates: [last, next], count: 2)
                line.isWalk = isWalk
                line.subtitle = "직선"
                lines.append(line)
            }
            for (index, route) in lane.enumerated() {
                let ride = rides[index]
                let walksToStop = ride.offset > 0 && steps[ride.offset - 1].trafficType == 3
                for (part, section) in route.section.enumerated() {
                    let points = section.graphPos.map { CLLocationCoordinate2D(latitude: $0.y, longitude: $0.x) }
                    guard points.count > 1, points.allSatisfy({ TravelRegion.isInJeju($0) }),
                          let first = points.first, let final = points.last else { return [] }
                    connect(to: first, isWalk: part == 0 && walksToStop)
                    let line = BusLine(coordinates: points, count: points.count)
                    line.ride = index
                    if index > 0, part == 0 {
                        let next = ride.element
                        line.transfer = MKPointAnnotation(coordinate: first, title: "\(next.number) 환승", subtitle: next.startName)
                    }
                    lines.append(line)
                    last = final
                }
            }
            connect(to: end, isWalk: steps.last?.trafficType == 3)
            return lines
        }
    }

    nonisolated private static let client = URLSession(configuration: .ephemeral)

    static func route(from: SavedCourse.Origin, to: SavedCourse.Origin, session: URLSession = client) async -> ODsayBus? {
        #if DEBUG
        let key = ProcessInfo.processInfo.environment["ODSAY_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let key, !key.isEmpty else { return nil }
        func request<T: Decodable>(_ endpoint: String, _ parameters: [String: String]) async throws -> T {
            try Task.checkCancellation()
            var form = URLComponents()
            form.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
            form.queryItems?.append(URLQueryItem(name: "apiKey", value: key))
            let url = URL(string: "https://api.odsay.com/v1/api/")!.appendingPathComponent(endpoint)
            var request = URLRequest(url: url, timeoutInterval: 5)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let payload = try JSONDecoder().decode(Response<T>.self, from: data)
            if payload.error?["code"] == "ApiKeyAuthFailed" { print("ODsay 인증 실패 · 등록한 키와 플랫폼을 확인해 주세요.") }
            guard let result = payload.result else { throw URLError(.cannotParseResponse) }
            return result
        }

        let search: Search? = try? await request("searchPubTransPathT", [
            "SX": String(from.longitude), "SY": String(from.latitude),
            "EX": String(to.longitude), "EY": String(to.latitude), "SearchPathType": "2"
        ])
        guard let path = search?.path.first(where: { $0.pathType == 2 && $0.info.totalTime > 0 }) else { return nil }
        let rides = path.subPath.filter { $0.trafficType == 2 }
        guard !rides.isEmpty else { return nil }
        var lines: [MKPolyline] = []
        if let map = path.info.mapObj, !map.isEmpty {
            let object = map.hasPrefix("0:0@") ? map : "0:0@" + map
            let geometry: Geometry? = try? await request("loadLane", ["mapObject": object])
            lines = geometry?.lines(from: from.location.coordinate, to: to.location.coordinate, steps: path.subPath) ?? []
        }
        var steps: [(String, Int?)] = [(rides.count == 1 ? "환승 없음" : "환승 \(rides.count - 1)회", nil)]
        var ride = 0
        for step in path.subPath {
            let time = step.sectionTime.flatMap { $0 > 0 ? "\($0)분" : nil }
            if step.trafficType == 3, let time { steps.append(("도보 \(time)", nil)) }
            if step.trafficType == 2 {
                steps.append(("\(step.number) \(ride == 0 ? "탑승" : "환승") · \(step.startName ?? "정류장 확인 필요")", ride))
                steps.append(("↓ \(time.map { $0 + " 이동 · " } ?? "")\(step.endName ?? "정류장 확인 필요") 하차", nil))
                ride += 1
            }
        }
        return ODsayBus(minutes: path.info.totalTime, steps: steps, lines: lines)
        #else
        return nil
        #endif
    }
}
