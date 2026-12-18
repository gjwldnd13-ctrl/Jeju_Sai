import UIKit

/// 한라산의 주변 시설·로컬 발견 상세에서 공유한다. 한라산 전용 스토리보드에 둔다.
final class HallaPlaceMapLinksView: UIStackView {
    @IBOutlet private weak var kakaoButton: UIButton!
    @IBOutlet private weak var naverButton: UIButton!
    private var place: Place?
    private var onFailure: (() -> Void)?

    static func make() -> HallaPlaceMapLinksView {
        let template = UIStoryboard(name: "Hallasan", bundle: nil)
            .instantiateViewController(withIdentifier: "hallaPlaceMapLinks")
        let links = template.view as! HallaPlaceMapLinksView
        links.translatesAutoresizingMaskIntoConstraints = false
        return links
    }

    func configure(place: Place?, palette: PagePalette, onFailure: @escaping () -> Void) {
        self.place = place
        self.onFailure = onFailure
        isHidden = place == nil
        guard let place else { return }
        var kakao = JejuUI.actionStyle("카카오맵 길찾기", primary: true, size: 14)
        kakao.contentInsets = .init(top: 12, leading: 10, bottom: 12, trailing: 10)
        kakao.baseBackgroundColor = palette.accent
        kakao.baseForegroundColor = .white
        kakaoButton.configuration = kakao
        kakaoButton.accessibilityLabel = "\(place.name), 카카오맵 길찾기"
        kakaoButton.accessibilityTraits.insert(.link)
        var naver = JejuUI.actionStyle("네이버지도 열기", primary: false, size: 14)
        naver.contentInsets = .init(top: 12, leading: 10, bottom: 12, trailing: 10)
        naver.baseBackgroundColor = .clear
        naver.baseForegroundColor = palette.ink
        naver.background.strokeColor = palette.ink
        naver.background.strokeWidth = 1.5
        naverButton.configuration = naver
        naverButton.accessibilityLabel = "\(place.name), 네이버지도 열기"
        naverButton.accessibilityTraits.insert(.link)
    }

    @IBAction private func openKakao(_ sender: UIButton) { open(.kakao) }
    @IBAction private func openNaver(_ sender: UIButton) { open(.naver) }

    private func open(_ map: HallaPlaceMap) {
        guard let place, let url = map.url(for: place) else {
            onFailure?()
            return
        }
        let failure = onFailure
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { failure?() }
        }
    }
}

enum HallaPlaceMap {
    case kakao, naver

    func url(for place: Place) -> URL? {
        var components = URLComponents()
        switch self {
        case .kakao:
            // https://apis.map.kakao.com/web/guide/#routeurl
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            guard let name = place.name.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
            components.scheme = "https"
            components.host = "map.kakao.com"
            components.percentEncodedPath = "/link/to/\(name),\(place.latitude),\(place.longitude)"
        case .naver:
            // 네이버 공식 담당자가 안내한 웹 검색 주소. 앱이 없어도 브라우저에서 열린다.
            // https://forum.whale.naver.com/topic/57381/
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            let query = "\(place.name) \(place.address)"
            guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
            components.scheme = "https"
            components.host = "map.naver.com"
            components.percentEncodedPath = "/p/search/\(encoded)"
        }
        return components.url
    }
}
