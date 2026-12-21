import CoreLocation
import Foundation

/// 메인 지도(화면설계서 SC-02)에서 "여행 코스 만들기"를 눌렀을 때 다음 화면으로 넘기는 출발 정보. (담당: B)
/// 규칙: GPS가 없으면 직접 고른 권역의 출발지 또는 공통 예시 좌표를 쓴다.
struct TripStart: Equatable {
    /// 출발 좌표를 어디서 얻었는지.
    enum Source: String {
        /// 출발 좌표가 GPS 현재 위치다. `region`은 지도에서 고른 권역(날씨 표시용)이라 위치와 다를 수 있다.
        case gps
        /// GPS가 없어(권한 거부·위치 실패·제주 밖) 권역의 기본 출발지를 썼다.
        case manual
        /// 기기에 저장한 공통 예시 좌표를 썼다.
        case example
    }

    /// GPS가 있으면 지도에서 고른 권역(지도·날씨 표시용, 고르지 않았으면 제주전역 `.all`).
    /// GPS가 없으면 직접 고른 권역 또는 공통 예시 좌표가 속한 권역.
    let region: TravelRegion
    /// 출발 좌표. 실제 GPS, 직접 고른 권역의 기본 출발지 또는 저장된 예시 좌표.
    let coordinate: CLLocationCoordinate2D
    let source: Source

    /// 현재 위치와 예시·수동 선택을 화면에서 구분하는 공통 문구.
    var locationLabel: String {
        switch source {
        case .gps: return "현재 위치"
        case .example: return ExampleLocationStore.current.displayLabel
        case .manual: return "선택한 권역 · \(region.placeName)"
        }
    }

    static func manual(in region: TravelRegion) -> TripStart {
        TripStart(region: region, coordinate: region.defaultDeparture, source: .manual)
    }

    static func == (lhs: TripStart, rhs: TripStart) -> Bool {
        lhs.region == rhs.region && lhs.source == rhs.source
            && lhs.coordinate.latitude == rhs.coordinate.latitude
            && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}

/// 출발 정보를 받을 화면이 채택하는 프로토콜.
/// 홈은 다음 화면을 띄우기 직전에 이 프로토콜을 채택한 화면이면 `tripStart`를 넣어 준다.
protocol TripStartReceiving: AnyObject {
    var tripStart: TripStart? { get set }
}

/// 마지막으로 넘긴 출발 정보를 앱 안에서 꺼내 볼 수 있는 곳.
/// 홈 다음의 어느 화면(C·D·E)에서도 `TripStartStore.current`로 읽을 수 있다.
enum TripStartStore {
    /// 출발 정보가 바뀔 때 보내는 알림. `object`는 새 `TripStart`.
    static let didChangeNotification = Notification.Name("TripStartStore.didChange")

    private static let lastRegionKey = "home.lastRegionCode"
    private static let lastManualKey = "home.lastStartWasManual"

    /// 이번 실행에서 마지막으로 넘긴 출발 정보. 아직 코스 만들기를 누르지 않았으면 nil.
    private(set) static var current: TripStart?

    /// 마지막으로 코스 만들기를 누른 권역(UserDefaults에 저장되어 앱을 다시 켜도 남는다).
    /// 메인 지도는 항상 제주전역으로 열리므로 이 값으로 시작 권역을 정하지 않는다. GPS가 없을 때 다른 화면이 참고하는 값이다.
    static var lastRegion: TravelRegion? {
        UserDefaults.standard.string(forKey: lastRegionKey).flatMap { TravelRegion(code: $0) }
    }

    /// 홈을 거치지 않고 코스를 열어도 추천과 장소 거리 표시에 같은 출발지를 쓴다.
    static var resolved: TripStart {
        if let gps = DeviceLocationStore.current {
            let selected = current.flatMap { $0.source == .example ? nil : $0.region } ?? .all
            return TripStart(region: selected, coordinate: gps.coordinate, source: .gps)
        }
        if let current, current.source != .gps { return current }
        return ExampleLocationStore.current.start
    }

    /// 마이에는 마지막으로 코스에 진입한 권역만 표시한다. GPS 좌표는 저장하지 않는다.
    static var profileStart: TripStart {
        if DeviceLocationStore.current == nil, current == nil, UserDefaults.standard.bool(forKey: lastManualKey), let lastRegion {
            return .manual(in: lastRegion)
        }
        return resolved
    }

    static func reset() {
        current = nil
        UserDefaults.standard.removeObject(forKey: lastRegionKey)
        UserDefaults.standard.removeObject(forKey: lastManualKey)
    }

    /// 코스 만들기를 누를 때마다 부른다. 같은 값으로 다시 눌러도 알림이 다시 간다.
    static func save(_ start: TripStart) {
        current = start
        UserDefaults.standard.set(start.source == .manual, forKey: lastManualKey)
        UserDefaults.standard.set(start.region.code, forKey: lastRegionKey)
        NotificationCenter.default.post(name: didChangeNotification, object: start)
    }
}

/// 실제 위치를 쓸 수 없을 때 모든 화면이 공유하는 예시 위치.
/// 취향 초기화와 별도로 보관해 화면 재진입·앱 재실행 후에도 지역과 좌표가 달라지지 않는다.
enum ExampleLocationStore {
    struct Location: Codable {
        let name: String
        let region: TravelRegion
        let latitude: Double
        let longitude: Double

        var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
        var regionLabel: String { "\(region.buttonTitle) · \(name)" }
        var displayLabel: String { "예시 위치 · \(regionLabel)" }
        var start: TripStart { TripStart(region: region, coordinate: coordinate, source: .example) }
    }

    private static let key = "jejusai-example-location-v1"

    static var current: Location {
        if let data = UserDefaults.standard.data(forKey: key),
           let value = try? JSONDecoder().decode(Location.self, from: data),
           !value.name.isEmpty, value.region != .all,
           CLLocationCoordinate2DIsValid(value.coordinate),
           (32...35).contains(value.latitude), (125...128).contains(value.longitude) {
            return value
        }
        let places = PlaceCatalog.bundled.places.filter {
            $0.district?.isEmpty == false && ["jejuCity", "seogwipoCity"].contains($0.region)
        }
        let districts = Dictionary(grouping: places, by: { $0.district! })
        let value: Location
        if let district = districts.keys.sorted().randomElement(), let place = districts[district]?.randomElement() {
            let point = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
            value = Location(name: district, region: .nearestArea(to: point),
                             latitude: point.latitude, longitude: point.longitude)
        } else {
            let point = TravelRegion.west.defaultDeparture
            value = Location(name: "애월/한림", region: .west, latitude: point.latitude, longitude: point.longitude)
        }
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
        return value
    }
}
