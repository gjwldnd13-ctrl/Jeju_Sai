import CoreLocation
import Foundation

/// 홈·My·온보딩이 공유하는 최근 기기 좌표. 실제 GPS는 디스크에 저장하지 않는다.
@MainActor
enum DeviceLocationStore {
    static let didChange = Notification.Name("DeviceLocationStore.didChange")
    private static var latest: CLLocation?

    /// 권한과 수신 시각을 검사한다. 제주 밖 좌표도 상태 안내를 위해 보관한다.
    static var recent: CLLocation? {
        guard LocationAccess.state == .allowed, let latest,
              abs(latest.timestamp.timeIntervalSinceNow) < 120 else { return nil }
        return latest
    }

    static var current: CLLocation? {
        recent.flatMap { TravelRegion.isInJeju($0.coordinate) ? $0 : nil }
    }

    @discardableResult
    static func update(_ location: CLLocation) -> Bool {
        guard LocationAccess.state == .allowed,
              CLLocationCoordinate2DIsValid(location.coordinate), location.horizontalAccuracy >= 0,
              abs(location.timestamp.timeIntervalSinceNow) < 120 else { return false }
        if let latest, location.timestamp < latest.timestamp { return false }
        if let latest, latest.timestamp == location.timestamp,
           latest.coordinate.latitude == location.coordinate.latitude,
           latest.coordinate.longitude == location.coordinate.longitude { return false }
        latest = location
        NotificationCenter.default.post(name: didChange, object: nil)
        return true
    }

    static func clear() {
        guard latest != nil else { return }
        latest = nil
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
