import UIKit

/// 공용 상세와 한라산에서 같은 지도 링크를 사용한다.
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
        kakao.contentInsets = .init(top: 12, leading: 6, bottom: 12, trailing: 6)
        kakao.baseBackgroundColor = UIColor(hex: 0xFEE500)
        kakao.baseForegroundColor = .black
        kakao.image = Self.icon("kakaoMapIcon")
        kakao.imagePlacement = .leading
        kakao.imagePadding = 6
        kakaoButton.configuration = kakao
        kakaoButton.accessibilityLabel = "\(place.name), 카카오맵 길찾기"
        kakaoButton.accessibilityTraits.insert(.link)
        var naver = JejuUI.actionStyle("네이버지도 열기", primary: false, size: 14)
        naver.contentInsets = .init(top: 12, leading: 6, bottom: 12, trailing: 6)
        naver.baseBackgroundColor = UIColor(hex: 0x03C75A)
        naver.baseForegroundColor = .black
        naver.background.strokeWidth = 0
        naver.image = Self.naverIcon
        naver.imagePlacement = .leading
        naver.imagePadding = 6
        naverButton.configuration = naver
        naverButton.accessibilityLabel = "\(place.name), 네이버지도 열기"
        naverButton.accessibilityTraits.insert(.link)
        for button in [naverButton, kakaoButton].compactMap({ $0 }) {
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.8
        }
    }

    // 녹색 버튼과 겹치는 핀 가장자리에만 흰색 윤곽을 그린다.
    private static let naverIcon: UIImage? = {
        guard let pin = icon("naverMapIcon") else { return nil }
        let outline = pin.withTintColor(.white, renderingMode: .alwaysOriginal)
        return UIGraphicsImageRenderer(size: pin.size).image { _ in
            for step in 0..<16 {
                let angle = CGFloat(step) * .pi / 8
                outline.draw(at: CGPoint(x: cos(angle) * 0.85, y: sin(angle) * 0.85))
            }
            pin.draw(at: .zero)
        }.withRenderingMode(.alwaysOriginal)
    }()

    private static func icon(_ name: String) -> UIImage? {
        guard let source = UIImage(named: name)?.cgImage else { return nil }
        return UIImage(cgImage: source, scale: CGFloat(source.width) / 22, orientation: .up)
            .withRenderingMode(.alwaysOriginal)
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
            guard (-90...90).contains(place.latitude), (-180...180).contains(place.longitude) else { return nil }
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

/// 한라산, 날씨, 일반 발견에서 동일한 장소 ID로 방문 평가를 읽고 쓴다.
final class PlaceVisitView: UIStackView {
    @IBOutlet private weak var linksContainer: UIStackView!
    private var place: Place?
    private var palette: PagePalette = .adaptive
    @IBOutlet private weak var feedbackCard: UIStackView!
    @IBOutlet private weak var feedbackTitle: UILabel!
    @IBOutlet private weak var feedbackMessage: UILabel!
    @IBOutlet private weak var voteOptions: UIStackView!
    @IBOutlet private weak var positiveVote: UIButton!
    @IBOutlet private weak var negativeVote: UIButton!
    private lazy var mapLinks = HallaPlaceMapLinksView.make()

    static func make() -> PlaceVisitView {
        let template = UIStoryboard(name: "Hallasan", bundle: nil)
            .instantiateViewController(withIdentifier: "placeVisit")
        let view = template.view as! PlaceVisitView
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func configure(place: Place, in screen: PageViewController, container: UIStackView) {
        if superview == nil { container.addArrangedSubview(self) }
        self.place = place
        palette = screen.pagePalette
        if mapLinks.superview == nil { linksContainer.addArrangedSubview(mapLinks) }
        mapLinks.configure(place: place, palette: palette) { [weak screen] in
            screen?.showToast("지도를 열 수 없어요. 잠시 후 다시 시도해 주세요.")
        }
        updateFeedback(for: place)
    }

    @IBAction private func recordVote(_ sender: UIButton) {
        guard let place else { return }
        JourneyStore.shared.recordRainyVote(sender === positiveVote, for: place.id)
        updateFeedback(for: place)
    }

    private func updateFeedback(for place: Place) {
        let store = JourneyStore.shared
        let vote = store.rainyVote(for: place.id)
        feedbackCard.backgroundColor = FlowPalette.hallasan.card
        feedbackCard.layer.cornerRadius = 16
        feedbackTitle.textColor = palette.ink
        feedbackMessage.textColor = palette.muted
        feedbackMessage.text = store.errorMessage ?? (vote == nil ? "다녀온 뒤 한 번 눌러 주세요." : "이 기기에 평가를 기록했어요.")
        voteOptions.backgroundColor = FlowPalette.hallasan.option
        voteOptions.layer.cornerRadius = 14
        styleVote(positiveVote, title: "좋았어요", selected: vote == true)
        styleVote(negativeVote, title: "별로였어요", selected: vote == false)
    }

    private func styleVote(_ button: UIButton, title: String, selected: Bool) {
        var config = JejuUI.actionStyle(title, primary: selected)
        config.baseBackgroundColor = selected ? PagePalette.cream.accent : .clear
        config.background.strokeWidth = 0
        button.configuration = config
        button.isSelected = selected
        button.accessibilityTraits = selected ? [.button, .selected] : .button
    }
}
