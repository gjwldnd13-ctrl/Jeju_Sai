import UIKit

/// 전체 화면 사진·지도 위에 머리글과 바텀 시트를 올리는 화면의 공통 뼈대.
/// 발견(로컬 무드), 날씨 지도, 코스 화면이 이 클래스를 상속한다.
class ImmersiveFlowViewController: ViewController {
    /// 전체 화면 위에는 공통 탭 바를 띄우지 않는다.
    override var hidesJourneyBar: Bool { true }
    var showsSheetTabBar: Bool { true }

    // MARK: 하위 클래스가 정하는 값

    var palette: FlowPalette { .warm }
    /// 머리글 오른쪽 버튼의 (SF Symbol 이름, 접근성 설명). `nil`이면 숨긴다.
    var trailingButtonSpec: (symbol: String, label: String)? { nil }
    var primaryTitle: String { "" }
    var primarySymbol: String? { "arrow.right" }

    func buildSheetContent() -> [UIView] { [] }
    func primaryTapped() {}
    func trailingTapped() {}

    // MARK: 스토리보드에 있는 요소

    @IBOutlet weak var backgroundContainer: UIView!
    @IBOutlet weak var backgroundImageView: UIImageView!
    @IBOutlet weak var backButton: UIButton!
    @IBOutlet weak var trailingButton: UIButton!
    @IBOutlet weak var eyebrowLabel: UILabel?
    @IBOutlet weak var titleLabel: UILabel!
    @IBOutlet weak var titleStack: UIStackView!
    @IBOutlet weak var sheet: FlowSheetView!
    /// 접힌 시트의 높이. 펼치면 끈다.
    @IBOutlet var sheetHeight: NSLayoutConstraint!
    /// 스토리보드의 시트 아래 제약(안전 영역 기준). 시트를 화면 맨 아래에 붙이려고 끄고 대신 아래 제약을 쓴다.
    @IBOutlet var sheetBottom: NSLayoutConstraint!
    private var tabBarChild: JourneyBarViewController?
    /// 펼친 시트의 위쪽 간격. 펼칠 때만 켠다.
    private var sheetTop: NSLayoutConstraint!

    private(set) var isSheetExpanded = false

    override func viewDidLoad() {
        super.viewDidLoad()
        sheetTop = sheet.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 64)
        sheetBottom.isActive = false
        sheet.bottomAnchor.constraint(equalTo: view.bottomAnchor).isActive = true
        if showsSheetTabBar { embedTabBar() }
        sheet.apply(palette)
        sheet.onToggle = { [weak self] in self?.toggleSheet() }
        sheet.onPrimary = { [weak self] in self?.primaryTapped() }
        sheet.setPrimary(title: primaryTitle, symbol: primarySymbol)

        backButton.configuration?.image = UIImage(systemName: "chevron.left")
        backButton.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        if let spec = trailingButtonSpec {
            trailingButton.configuration?.image = UIImage(systemName: spec.symbol)
            trailingButton.accessibilityLabel = spec.label
            trailingButton.addAction(UIAction { [weak self] _ in self?.trailingTapped() }, for: .touchUpInside)
        } else {
            trailingButton.isHidden = true
        }
        reloadSheet()
    }

    /// 시트 내용을 다시 만든다. 선택 상태가 바뀔 때 호출한다.
    func reloadSheet() {
        sheet.content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buildSheetContent().forEach { sheet.content.addArrangedSubview($0) }
        sheet.setPrimary(title: primaryTitle, symbol: primarySymbol)
    }

    func toggleSheet() { setSheetExpanded(!isSheetExpanded, animated: true) }

    func setSheetExpanded(_ expanded: Bool, animated: Bool) {
        isSheetExpanded = expanded
        sheetHeight.isActive = !expanded
        sheetTop.isActive = expanded
        sheet.setExpanded(expanded, showsTabBar: showsSheetTabBar)
        sheetStateChanged(expanded)
        let changes = { self.view.layoutIfNeeded() }
        if animated {
            UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.92, initialSpringVelocity: 0,
                           options: [.allowUserInteraction], animations: changes)
        } else {
            changes()
        }
    }

    /// 시트 안 탭 바 자리에 하단 바 화면을 넣는다. 일반 화면 아래의 바와 같은 화면이다.
    private func embedTabBar() {
        guard let child = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "journeyBar") as? JourneyBarViewController else { return }
        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        sheet.tabNav.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: sheet.tabNav.topAnchor),
            child.view.leadingAnchor.constraint(equalTo: sheet.tabNav.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: sheet.tabNav.trailingAnchor),
            child.view.heightAnchor.constraint(equalToConstant: FlowSheetView.tabNavExpandedHeight),
        ])
        child.didMove(toParent: self)
        child.useSheetStyle(palette)
        child.onSelect = { [weak self] index in
            (self?.tabBarController as? JourneyTabBarController)?.barTapped(index)
        }
        tabBarChild = child
    }

    /// 접힌 시트 높이에 아래 안전 영역(홈 인디케이터)을 더한다.
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        sheetHeight.constant = Self.collapsedSheetHeight + view.safeAreaInsets.bottom
    }

    private static let collapsedSheetHeight: CGFloat = 122

    /// 시트가 펼쳐지거나 접힐 때 화면 위 요소를 정리한다.
    func sheetStateChanged(_ expanded: Bool) {
        titleStack.alpha = expanded ? 0 : 1
    }

    // MARK: 이동

    func goBack() {
        if let navigation = navigationController, navigation.viewControllers.count > 1 {
            navigation.popViewController(animated: true)
        } else if let presenter = navigationController?.presentingViewController ?? presentingViewController {
            _ = presenter
            (navigationController ?? self).dismiss(animated: true)
        } else {
            tabBarController?.selectedIndex = 0
        }
    }

    /// 스토리보드에 연결해 둔 이동(segue)을 실행한다.
    func go(_ segueIdentifier: String) {
        performSegue(withIdentifier: segueIdentifier, sender: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        tabBarChild?.update(selectedIndex: tabBarController?.selectedIndex ?? 0)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        sheet.setSheetVisible(true)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        sheet.setSheetVisible(false)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if navigationController?.topViewController !== self {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    // MARK: 시트 안에서 쓰는 부품

    func sectionTitle(_ text: String, linkTitle: String? = nil, link: (() -> Void)? = nil, hint: String? = nil) -> UIView {
        let title = JejuUI.label(text, size: 20, weight: .heavy, color: palette.ink)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = JejuUI.stack(.horizontal, spacing: 8, [title])
        row.alignment = .center
        if let hint {
            row.addArrangedSubview(UIView())
            let pill = PaddedLabel(text: hint, size: 11, weight: .heavy, color: UIColor(hex: 0x8F3C14), background: UIColor(hex: 0xFFEBDD))
            row.addArrangedSubview(pill)
        }
        if let linkTitle, let link {
            var config = UIButton.Configuration.plain()
            var text = AttributedString(linkTitle)
            text.font = .systemFont(ofSize: 14, weight: .heavy)
            config.attributedTitle = text
            config.baseForegroundColor = palette.accent == UIColor(hex: 0xA9D4FF) ? UIColor(hex: 0x2E6FD0) : palette.accent
            config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
            let button = UIButton(configuration: config)
            button.addAction(UIAction { _ in link() }, for: .touchUpInside)
            button.setContentHuggingPriority(.required, for: .horizontal)
            row.addArrangedSubview(UIView())
            row.addArrangedSubview(button)
        }
        return row
    }

    func locationChip(themesSegue: String, location: String? = nil) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = palette.option
        config.baseForegroundColor = palette.ink
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)
        let start = TripStartStore.resolved
        let placeName = location ?? (start.source == .gps ? "현재 위치" : start.region.placeName)
        var title = AttributedString("⌖ \(placeName) ›")
        title.font = .systemFont(ofSize: 13, weight: .heavy)
        config.attributedTitle = title
        let button = UIButton(configuration: config)
        button.addAction(UIAction { [weak self] _ in self?.go(themesSegue) }, for: .touchUpInside)
        button.accessibilityLabel = "\(placeName), 테마 선택으로 돌아가기"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        return button
    }

    /// 두 화면에서 선택한 코스의 첫 장소와 이동 정보를 같은 순서로 표시한다.
    func coursePreview(_ name: String, ids: [String], transport: String, emptyText: String) -> UIView {
        let places = PlaceCatalog.shared.resolve(ids)
        let title = JejuUI.label(name, size: 21, weight: .heavy, color: .white, lines: 0)
        let route = places.isEmpty ? emptyText : places.map(\.name).joined(separator: " → ")
        let subtitle = JejuUI.label(route, size: 14, color: .white.withAlphaComponent(0.9), lines: 0)
        let text = JejuUI.stack(.vertical, spacing: 6, [title, subtitle])
        let header = JejuUI.stack(.horizontal, spacing: 12, [text])
        header.alignment = .center
        let card = JejuUI.stack(.vertical, spacing: 12, [header])
        card.backgroundColor = palette.hero
        card.layer.cornerRadius = 19
        card.isLayoutMarginsRelativeArrangement = true
        card.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 16)
        card.isAccessibilityElement = true
        card.accessibilityLabel = "\(name), \(route)"
        guard let first = places.first else { return card }
        header.addArrangedSubview(placeThumbnail(first))

        let start = TripStartStore.resolved.coordinate
        let origin = SavedCourse.Origin(latitude: start.latitude, longitude: start.longitude)
        let minutes = JejuSample.totalMinutes(ids: ids, transport: transport, origin: origin)
        let facts = [transport, "약 \(minutes)분 이동 · 직선 추정", "\(places.count)곳 방문"]
        let badges = facts.map { fact in
            let badge = PaddedLabel(text: fact, size: 12, weight: .bold, color: .white, background: .white.withAlphaComponent(0.16))
            badge.allowShrink()
            return badge
        }
        card.addArrangedSubview(JejuUI.stack(.horizontal, spacing: 6, badges + [UIView()]))
        card.accessibilityLabel = ([name, route] + facts).joined(separator: ", ")
        return card
    }

    /// 같은 출발지와 취향이면 로컬 무드와 날씨 지도에서 같은 장소를 보여 준다.
    func localDiscoveryCards(detailSegue: String) -> UIView {
        let cards = JejuSample.DiscoveryContext().cards.map { place in
            spotCard(place, detail: place.locality, nameLines: 2) { [weak self] in
                self?.performSegue(withIdentifier: detailSegue, sender: place)
            }
        }
        return JejuUI.stack(.horizontal, spacing: 8, cards).distributed()
    }

    /// 사진 위에 이름·부제를 얹은 장소 카드. 탭하면 `onTap`을 호출한다.
    func spotCard(_ place: Place, detail: String, nameLines: Int = 1, onTap: @escaping () -> Void) -> UIView {
        let card = UIControl()
        card.backgroundColor = palette.card
        card.layer.cornerRadius = 14
        card.layer.borderWidth = 1
        card.layer.borderColor = palette.line.cgColor
        card.clipsToBounds = true
        card.accessibilityLabel = "\(place.name), \(detail)"

        let image = UIImageView()
        PlacePhoto.show(place, in: image)
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.translatesAutoresizingMaskIntoConstraints = false
        image.isUserInteractionEnabled = false
        let name = JejuUI.label(place.name, size: 14, weight: .heavy, color: palette.ink, lines: nameLines)
        let sub = JejuUI.label(detail, size: 12, color: palette.muted)
        let text = JejuUI.stack(.vertical, spacing: 2, [name, sub])
        text.isUserInteractionEnabled = false
        card.addSubview(image)
        card.addSubview(text)
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: card.topAnchor),
            image.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            image.heightAnchor.constraint(equalToConstant: 112),
            text.topAnchor.constraint(equalTo: image.bottomAnchor, constant: 8),
            text.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            text.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
        ])
        card.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        return card
    }
}

/// 안쪽 여백이 있는 둥근 알약 라벨. 글자 크기만큼만 자리를 차지한다.
final class PaddedLabel: UIView {
    func setText(_ text: String) {
        label.text = text
        invalidateIntrinsicContentSize()
    }

    private let label: UILabel
    private let insets = UIEdgeInsets(top: 4, left: 9, bottom: 4, right: 9)

    init(text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor, background: UIColor) {
        label = JejuUI.label(text, size: size, weight: weight, color: color)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = background
        layer.cornerRadius = 11
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 자리가 모자라면 글자를 줄여 한 줄에 맞춘다. 태그를 한 줄에 여러 개 놓을 때 쓴다.
    func allowShrink() {
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.75
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    override var intrinsicContentSize: CGSize {
        let size = label.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }
}
