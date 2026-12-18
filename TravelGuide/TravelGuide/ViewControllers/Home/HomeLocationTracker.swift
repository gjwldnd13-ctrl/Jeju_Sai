import CoreLocation

/// 홈 화면의 GPS 현재 위치. (담당: B · 메인 지도·위치)
///
/// 화면설계서 SC-02: GPS는 하단 위치 문구와 출발 좌표에만 쓴다. 지도를 움직이거나 권역을 대신 고르지 않는다.
final class HomeLocationTracker: NSObject, CLLocationManagerDelegate {
    enum State: Equatable {
        case locating
        /// 제주 안에서 위치를 찾았다. 값은 가장 가까운 권역.
        case found(TravelRegion)
        case denied
        case failed
        case outsideJeju
    }

    private(set) var state: State = .locating
    /// 제주 안에서 찾은 현재 위치. 권한이 없거나 제주 밖이면 nil.
    private(set) var coordinate: CLLocationCoordinate2D?
    /// 제주 밖에서 찾은 위치에서 가장 가까운 권역. 제주 밖일 때만 값이 있다.
    private var nearestFromOutside: TravelRegion?
    /// 상태가 바뀔 때마다 부른다.
    var onChange: (() -> Void)?

    private let manager = CLLocationManager()
    private var isRequesting = false

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        handleAuthorization(manager.authorizationStatus)
    }

    /// 위치 권한을 거부해 설정 앱에서 켜야 하는 상태.
    var needsPermission: Bool { state == .denied }

    /// 하단 시트에 보여 줄 위치 문구. `selected`는 지금 지도에서 고른 권역.
    func statusText(selected: TravelRegion) -> String {
        switch state {
        case .locating: "현재 위치 확인 중…"
        case .found(let region) where region == selected: "지금 여기 · GPS"
        case .found(let region): "지금 \(region.placeName) · GPS"
        case .denied, .failed: "제주 현지 위치 기반"
        case .outsideJeju: "제주 밖에서는 예시 위치로 보여 드려요"
        }
    }

    /// 코스 추천은 GPS 위치 기준이고, GPS가 없을 때만 권역의 기본 출발지를 쓴다.
    /// 권역을 골랐으면 그 권역, 제주전역이면 제주 밖은 가장 가까운 권역, 권한 거부·위치 실패는 기본 권역이다.
    func tripStart(selected: TravelRegion) -> TripStart {
        if let coordinate {
            return TripStart(region: selected, coordinate: coordinate, source: .gps)
        }
        let region = selected != .all ? selected : (nearestFromOutside ?? Self.defaultRegion)
        return .manual(in: region)
    }

    /// GPS가 없을 때의 기본 권역. 온보딩에서 정한 권역(예: "서부 · 애월/한림")이 있으면 그것, 없으면 서부.
    static var defaultRegion: TravelRegion {
        let saved = OnboardingStore.region
        return TravelRegion.areas.first { $0 != .hallasan && saved.contains($0.buttonTitle) } ?? .west
    }

    private func handleAuthorization(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:
            state = .locating
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // delegate 지정 직후 iOS가 권한 콜백을 한 번 더 부르므로 요청이 겹치지 않게 막는다.
            if coordinate == nil, !isRequesting {
                isRequesting = true
                state = .locating
                manager.requestLocation()
            }
        case .denied, .restricted:
            state = .denied
            coordinate = nil
        @unknown default:
            state = .failed
        }
        onChange?()
    }

    private func handleLocation(_ location: CLLocationCoordinate2D) {
        isRequesting = false
        if let region = TravelRegion.nearest(to: location) {
            coordinate = location
            nearestFromOutside = nil
            state = .found(region)
        } else {
            coordinate = nil
            nearestFromOutside = TravelRegion.nearestArea(to: location)
            state = .outsideJeju
        }
        onChange?()
    }

    private func handleError(_ error: Error) {
        isRequesting = false
        guard coordinate == nil else { return }
        state = (error as? CLError)?.code == .denied ? .denied : .failed
        onChange?()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated { handleAuthorization(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        MainActor.assumeIsolated { handleLocation(coordinate) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { handleError(error) }
    }
}

extension JejuRegion {
    /// 홈 화면 권역을 출발 정보·GPS 판정에 쓰는 권역으로 바꾼다.
    var travelRegion: TravelRegion {
        switch self {
        case .overview: .all
        case .east: .east
        case .north: .north
        case .west: .west
        case .south: .south
        case .hallasan: .hallasan
        }
    }

    /// 지도 핀 이름(화면설계서 SC-02: 애월/한림, 제주시/공항, 성산/구좌, 서귀포/중문, 한라산).
    var pinTitle: String { travelRegion.placeName }
}
