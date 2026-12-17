import CoreLocation
import Foundation

/// 메인 지도(화면설계서 SC-02)에서 "여행 코스 만들기"를 눌렀을 때 다음 화면으로 넘기는 출발 정보. (담당: B)
/// 규칙: 코스 추천은 GPS 위치 기준이고, GPS가 없을 때만 고른 권역을 쓴다.
struct TripStart: Equatable {
    /// 출발 좌표를 어디서 얻었는지.
    enum Source: String {
        /// 출발 좌표가 GPS 현재 위치다. `region`은 지도에서 고른 권역(날씨 표시용)이라 위치와 다를 수 있다.
        case gps
        /// GPS가 없어(권한 거부·위치 실패·제주 밖) 권역의 기본 출발지를 썼다.
        case manual
    }

    /// GPS가 있으면 지도에서 고른 권역(지도·날씨 표시용, 고르지 않았으면 제주전역 `.all`).
    /// GPS가 없으면 출발 좌표를 정한 권역(고른 권역, 제주전역이면 기본 권역 서부나 제주 밖에서 가장 가까운 권역).
    let region: TravelRegion
    /// 출발 좌표. GPS가 있으면 실제 현재 위치, 없으면 `region`의 기본 출발지.
    let coordinate: CLLocationCoordinate2D
    let source: Source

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

    /// 이번 실행에서 마지막으로 넘긴 출발 정보. 아직 코스 만들기를 누르지 않았으면 nil.
    private(set) static var current: TripStart?

    /// 마지막으로 코스 만들기를 누른 권역(UserDefaults에 저장되어 앱을 다시 켜도 남는다).
    /// 메인 지도는 항상 제주전역으로 열리므로 이 값으로 시작 권역을 정하지 않는다. GPS가 없을 때 다른 화면이 참고하는 값이다.
    static var lastRegion: TravelRegion? {
        UserDefaults.standard.string(forKey: lastRegionKey).flatMap { TravelRegion(code: $0) }
    }

    /// 홈을 거치지 않고 코스를 열어도 추천과 장소 거리 표시에 같은 출발지를 쓴다.
    static var resolved: TripStart {
        current ?? .manual(in: lastRegion ?? .all)
    }

    /// 코스 만들기를 누를 때마다 부른다. 같은 값으로 다시 눌러도 알림이 다시 간다.
    static func save(_ start: TripStart) {
        current = start
        UserDefaults.standard.set(start.region.code, forKey: lastRegionKey)
        NotificationCenter.default.post(name: didChangeNotification, object: start)
    }
}
