import CoreLocation
import CoreGraphics

/// 메인 지도(화면설계서 SC-02)에서 고르는 여행 권역 6개. (담당: B · 메인 지도·위치)
///
/// - 권역 선택은 지도·날씨 표시용이다. 코스 추천은 GPS 위치 기준이고, GPS가 없을 때만 고른 권역을 쓴다.
/// - 앱을 열면 항상 제주전역(`.all`)에서 시작한다.
/// - `code`는 화면 사이에서 권역을 주고받을 때 쓰는 문자열이다.
///   `Place.region`의 권역 코드(F 담당)가 확정되기 전까지 쓰는 **임시 코드**다.
///   `Place.region`의 예시 값 `seogwipoCity`는 행정구역(시) 단위라 이 권역과 1:1로 맞지 않는다.
/// - 중심 좌표는 대략값이다.
enum TravelRegion: String, CaseIterable, Codable {
    case all
    case west
    case north
    case east
    case south
    case hallasan

    /// 화면 사이에서 주고받는 권역 코드(임시). `TravelRegion(code:)`로 되돌린다.
    /// 코드가 바뀌어도 case 이름은 그대로 두고, 이 프로퍼티와 `init?(code:)`만 함께 고친다.
    var code: String { rawValue }

    /// 권역 코드로 되돌린다. 모르는 코드면 nil.
    init?(code: String) {
        guard let region = Self.allCases.first(where: { $0.code == code }) else { return nil }
        self = region
    }

    /// 권역 버튼과 코스 버튼("서부 여행 코스 만들기")에 쓰는 짧은 이름.
    var buttonTitle: String {
        switch self {
        case .all: "제주전역"
        case .west: "서부"
        case .north: "북부"
        case .east: "동부"
        case .south: "남부"
        case .hallasan: "한라산"
        }
    }

    /// 지도 핀과 하단 권역 표기("서부 · 애월/한림")에 쓰는 지명.
    var placeName: String {
        switch self {
        case .all: "제주 전역"
        case .west: "애월/한림"
        case .north: "제주시/공항"
        case .east: "성산/구좌"
        case .south: "서귀포/중문"
        case .hallasan: "한라산"
        }
    }

    /// GPS가 없을 때 쓰는 도로 위 출발지. 제주 전역은 공항 앞, 한라산은 성판악 주차장 진입로다.
    var defaultDeparture: CLLocationCoordinate2D {
        switch self {
        case .all: CLLocationCoordinate2D(latitude: 33.5066005, longitude: 126.4930999)
        case .west: CLLocationCoordinate2D(latitude: 33.4596487, longitude: 126.3301131)
        case .north: CLLocationCoordinate2D(latitude: 33.4998678, longitude: 126.5297512)
        case .east: CLLocationCoordinate2D(latitude: 33.4595408, longitude: 126.9198748)
        case .south: CLLocationCoordinate2D(latitude: 33.2499901, longitude: 126.5599620)
        case .hallasan: CLLocationCoordinate2D(latitude: 33.3848032, longitude: 126.6200464)
        }
    }

    /// 홈 지도에서 권역 날씨를 받아 올 때 쓰는 좌표(권역 중심).
    var weatherCoordinate: CLLocationCoordinate2D { center }

    /// GPS 위치가 어느 권역에 속하는지 판정할 때 쓰는 중심 좌표.
    private var center: CLLocationCoordinate2D {
        switch self {
        case .all: CLLocationCoordinate2D(latitude: 33.38, longitude: 126.55)
        case .west: CLLocationCoordinate2D(latitude: 33.46, longitude: 126.33)
        case .north: CLLocationCoordinate2D(latitude: 33.50, longitude: 126.53)
        case .east: CLLocationCoordinate2D(latitude: 33.46, longitude: 126.92)
        case .south: CLLocationCoordinate2D(latitude: 33.25, longitude: 126.56)
        case .hallasan: CLLocationCoordinate2D(latitude: 33.36, longitude: 126.53)
        }
    }

    /// 섬 일러스트(JejuIslandMap, 3:2) 위에서 지명을 놓을 위치. 이미지 너비·높이에 대한 비율(0...1).
    /// 서·북·동·남은 시안의 핀 위치, 한라산은 일러스트의 산 위치에 맞췄다.
    /// 권역을 고르면 지도가 이 위치를 가운데로 확대한다. 제주전역은 확대하지 않으므로 값이 없다.
    var mapAnchor: CGPoint? {
        switch self {
        case .all: nil
        case .west: CGPoint(x: 0.24, y: 0.60)
        case .north: CGPoint(x: 0.48, y: 0.34)
        case .east: CGPoint(x: 0.77, y: 0.42)
        case .south: CGPoint(x: 0.52, y: 0.69)
        case .hallasan: CGPoint(x: 0.50, y: 0.50)
        }
    }

    /// 제주전역을 뺀 실제 권역 5개. 지도 핀과 GPS 위치 판정에 쓴다.
    static let areas: [TravelRegion] = allCases.filter { $0 != .all }

    /// 제주도 대략 범위. 이 밖이면 "제주 밖"으로 본다. 마라도·우도는 안, 추자도는 밖이다.
    static func isInJeju(_ coordinate: CLLocationCoordinate2D) -> Bool {
        (33.10...33.60).contains(coordinate.latitude) && (126.10...127.00).contains(coordinate.longitude)
    }

    /// 한라산으로 판정하는 반경(m). 영실·어리목·관음사·성판악 탐방로 입구(약 4~9km)를 포함한다.
    static let hallasanRadius: CLLocationDistance = 10_000

    /// 좌표에서 가장 가까운 권역. 제주 밖이면 nil.
    /// 하단 위치 문구("지금 성산/구좌 · GPS")에만 쓴다. 지도를 움직이거나 권역을 대신 고르지 않는다.
    /// 한라산 중심에서 `hallasanRadius` 안이면 한라산, 그 밖이면 동·서·남·북 중 중심이 가장 가까운 곳이다.
    static func nearest(to coordinate: CLLocationCoordinate2D) -> TravelRegion? {
        guard isInJeju(coordinate) else { return nil }
        if distance(from: coordinate, to: .hallasan) <= hallasanRadius { return .hallasan }
        return nearestArea(to: coordinate)
    }

    /// 동·서·남·북 중 중심이 가장 가까운 권역. 제주 밖 좌표도 받는다(제주 밖이면 가장 가까운 권역으로 보여 준다).
    static func nearestArea(to coordinate: CLLocationCoordinate2D) -> TravelRegion {
        areas.filter { $0 != .hallasan }.min {
            distance(from: coordinate, to: $0) < distance(from: coordinate, to: $1)
        } ?? .west
    }

    private static func distance(from coordinate: CLLocationCoordinate2D, to region: TravelRegion) -> CLLocationDistance {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            .distance(from: CLLocation(latitude: region.center.latitude, longitude: region.center.longitude))
    }
}
