import UIKit

/// 기존 날씨 스토리보드를 사용하는 비 오는 날 장소 목록 템플릿.
@MainActor
enum RainyPlacesTemplate {
    enum Section: String {
        case enjoy = "비 오는 날 즐기기"
        case rest = "비 오는 날 쉬기"
    }

    static func make(section: Section = .enjoy) -> PlaceListViewController {
        if section == .rest {
            let screen: DiscoverListViewController = UIStoryboard(name: "Discover", bundle: nil)
                .instantiateViewController(identifier: "discover")
            screen.initialScope = .indoor
            return screen
        }
        let screen: RainyPlacesViewController = UIStoryboard(name: "Weather", bundle: nil)
            .instantiateViewController(identifier: "rainyPlaces")
        screen.updateHeading(section.rawValue)
        return screen
    }
}

/// 지정한 비 오는 날 장소를 기존 상세 레이아웃으로 여는 템플릿.
@MainActor
enum RainyDetailTemplate {
    static func make(placeID: String) -> RainyDetailViewController? {
        let places = JejuSample.rainEntries
        guard let place = (places.enjoy + places.rest).first(where: { $0.id == placeID })?.place else {
            return nil
        }

        let screen: RainyDetailViewController = UIStoryboard(name: "Weather", bundle: nil)
            .instantiateViewController(identifier: "rainyDetail")
        screen.place = place
        return screen
    }
}
