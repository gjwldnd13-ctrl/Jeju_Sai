import UIKit
import MapKit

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
        nearbyCheck = nil
        sheet.content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buildSheetContent().forEach { sheet.content.addArrangedSubview($0) }
        let summary = children.compactMap { ($0 as? CourseAddPlacesViewController)?.courseSummary }.first
        let title = [primaryTitle, summary].compactMap { $0 }.joined(separator: " · ")
        sheet.setPrimary(title: title, symbol: primarySymbol)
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
        nearbyCheck = nil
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
            let linkColor = palette.accent == UIColor(hex: 0xA9D4FF) ? UIColor(hex: 0x2E6FD0) : palette.accent
            config.baseForegroundColor = UIColor(light: linkColor, dark: UIColor(hex: 0xB4C6FF))
            config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
            let button = UIButton(configuration: config)
            button.addAction(UIAction { _ in link() }, for: .touchUpInside)
            button.setContentHuggingPriority(.required, for: .horizontal)
            row.addArrangedSubview(UIView())
            row.addArrangedSubview(button)
        }
        return row
    }

    private var nearbyCheck: CourseDirections?
    func offerNearby(_ course: SavedCourse, schedule: JejuSample.Schedule, departure: Date,
                     apply: @escaping ([String]) -> Void) {
        let hours = JourneyDefaults.hours
        guard let excess = schedule.excessStop(transport: course.transport, hours: hours) else { return }
        guard let origin = course.origin else { return showToast("출발지를 먼저 선택해 주세요.", bottomOffset: 110) }
        let message = "\(excess.place.name)까지 이동에 약 \(JejuSample.durationText(excess.travel))이 걸려요. 첫 구간 \(JejuSample.firstLegLimit)분, 이후 각 \(JejuSample.nextLegLimit)분 이내로 \(hours)시간 일정에 맞춰 다시 찾을까요?\n편집 중인 장소와 순서는 바뀌지만 저장된 코스는 그대로 남아요."
        let alert = UIAlertController(title: "추천 시간 범위를 넘었어요", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "기존 코스 유지", style: .cancel))
        alert.addAction(UIAlertAction(title: "\(course.transport) 코스 재추천", style: .default) { [weak self] _ in
            let weather = course.categoryIndex.map { (category: $0, plan: course.weatherPlan) }
            @MainActor func search(excluding skipped: Set<String>) {
                let ids = JejuSample.proposal(active: JourneyDefaults.isActive, hours: hours, transport: course.transport,
                    preferences: TravelPreference.selected, origin: origin, departingAt: departure,
                    excluding: skipped, diversifyMood: true, weather: weather)
                if course.transport != "도보", !ids.isEmpty { return apply(ids) }
                let check = CourseDirections()
                self?.nearbyCheck = check
                let finish: () -> Void = { [weak check] in
                    guard let check, self?.nearbyCheck === check else { return }
                    let trip = JejuSample.schedule(ids: ids, transport: course.transport, start: SavedCourse.minute(of: departure),
                                                   origin: origin, legMinutes: check.minutes)
                    if let first = ids.first, trip.stops.count == ids.count, check.hasCompleteRoute {
                        if trip.excessStop(transport: course.transport, hours: hours) == nil { return apply(ids) }
                        if skipped.count < 3 { return search(excluding: skipped.union([first])) }
                    }
                    self?.showToast("가까운 경로를 찾지 못해 기존 코스를 유지했어요.", bottomOffset: 110)
                }
                check.update(places: PlaceCatalog.shared.resolve(ids), origin: origin, transport: course.transport,
                             isDragging: { false }, completed: finish)
                if !check.loading { finish() }
            }
            if course.transport == "도보" { self?.showToast("도보 경로를 확인하고 있어요.", bottomOffset: 110, duration: 1.5) }
            search(excluding: [excess.place.id])
        })
        present(alert, animated: true)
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
    var prefersIndoor: Bool { false }
    private(set) var recommendationPage = 0

    func refreshRecommendations(message: String = "추천 장소를 새로 불러왔어요.") {
        recommendationPage += 1
        let scroll = sheet.scrollView!
        let offset = scroll.contentOffset.y
        reloadSheet()
        view.layoutIfNeeded()
        scroll.contentOffset.y = max(0, min(offset, scroll.contentSize.height - scroll.bounds.height))
        showToast(message, bottomOffset: 110, duration: 1.5)
    }

    func localDiscoveryCards(detailSegue: String) -> UIView {
        let context = JejuSample.DiscoveryContext()
        let cards = context.recommendations(page: recommendationPage, indoor: prefersIndoor).prefix(2).map { place in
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

/// 로컬 무드와 날씨 지도의 발견 카드에서 상세를 열었을 때만 위치를 유지한다.
class DiscoverySheetViewController: ImmersiveFlowViewController {
    private weak var openedDetail: RainyDetailViewController?
    private var returnPosition: DiscoveryPosition?
    private var savedOffset: CGFloat?

    private var discoveryRow: (context: JejuSample.DiscoveryContext, page: Int, indoor: Bool, view: UIView)?

    override func localDiscoveryCards(detailSegue: String) -> UIView {
        let context = JejuSample.DiscoveryContext()
        // 동일한 조건이면 기존 카드의 순서와 사진을 그대로 쓴다.
        if let discoveryRow, discoveryRow.context == context, discoveryRow.page == recommendationPage,
           discoveryRow.indoor == prefersIndoor { return discoveryRow.view }
        let row = super.localDiscoveryCards(detailSegue: detailSegue)
        discoveryRow = (context, recommendationPage, prefersIndoor, row)
        return row
    }

    // 두 카드는 같은 가로 행에 있다. 위쪽 코스 요약의 높이가 바뀌어도 행의 위치를 맞춘다.
    private struct DiscoveryPosition {
        let origin: SavedCourse.Origin
        let rowY: CGFloat
    }

    private var discoveryPosition: DiscoveryPosition? {
        guard isSheetExpanded, let discoveryRow else { return nil }
        let row = discoveryRow.view
        let y = row.convert(row.bounds, to: view).minY
        return DiscoveryPosition(origin: discoveryRow.context.origin, rowY: y)
    }

    func openingDiscoveryDetail(_ detail: RainyDetailViewController) {
        openedDetail = detail
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        reorder.cancel()
        previewDirections.cancel()
        returnPosition = openedDetail != nil ? discoveryPosition : nil
        openedDetail = nil
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 탭 복귀가 끝나면 실제 시트 높이를 기준으로 목록 위치를 복원한다.
        if let savedOffset {
            view.layoutIfNeeded()
            let scroll = sheet.scrollView!
            let bottom = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            scroll.setContentOffset(CGPoint(x: 0, y: max(0, min(savedOffset, bottom))), animated: false)
            self.savedOffset = nil
        }
        // 뒤로 가기 제스처가 취소되면 다음 복귀에서도 같은 기준을 사용한다.
        returnPosition = nil
    }

    func restoreDiscoveryIfNeeded() -> Bool {
        guard let position = returnPosition,
              position.origin == JejuSample.DiscoveryContext().origin else { return false }
        reloadDiscovery(at: position)
        return true
    }

    // 부분 높이로 띄운 상세는 원래 화면의 viewWillAppear를 호출하지 않는다.
    func reloadAfterDraftChange() {
        reloadDiscovery(at: returnPosition ?? discoveryPosition)
    }

    private func reloadDiscovery(at position: DiscoveryPosition?) {
        reloadSheet()
        view.layoutIfNeeded()
        guard let position, let current = discoveryPosition, current.origin == position.origin else { return }
        let scroll = sheet.scrollView!
        let minY = -scroll.adjustedContentInset.top
        let maxY = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
        let target = scroll.contentOffset.y + current.rowY - position.rowY
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: max(minY, min(maxY, target))), animated: false)
    }

    // 추천 화면과 지도 편집 화면에서 동일한 장소 추가 패널을 사용한다.
    private lazy var inlinePanel = CourseAddPlacesViewController.make(in: self)
    private var displayedIDs: [String] = []
    private lazy var reorder = CourseStopReorder(sheet: sheet) { [weak self] from, to in
        self?.moveStop(from: from, to: to)
    }

    func editStops(_ ids: [String]) {}
    func openMorePlaces() {}
    func openStop(_ place: Place) {}

    override func reloadSheet() {
        reorder.cancel()
        super.reloadSheet()
    }

    private var previewExpanded = false
    private let previewDirections = CourseDirections()
    private var previewSchedule: JejuSample.Schedule?
    private var walkNotice: UILabel?
    var isWalkUnavailable: Bool { walkNotice != nil }
    var hasEditedStops: Bool { weatherCourse?.selectedPlaceIDs != nil }

    func courseHeader(_ course: SavedCourse?, fullMap: @escaping () -> Void) -> [UIView] {
        previewSchedule = nil
        walkNotice = nil
        guard let course, !course.ids.isEmpty else {
            previewDirections.cancel()
            return [sectionTitle("오늘의 맞춤 코스")]
        }
        let heading = sectionTitle("오늘의 맞춤 코스", linkTitle: previewExpanded ? "지도 접기" : "지도 미리보기") { [weak self] in
            guard let self else { return }
            previewExpanded.toggle()
            reloadSheet()
            view.layoutIfNeeded()
            if let row = sheet.content.arrangedSubviews.first(where: { $0.accessibilityIdentifier == "course-map-heading" }) {
                let scroll = sheet.scrollView!
                let target = min(row.convert(.zero, to: scroll).y, scroll.contentSize.height - scroll.bounds.height)
                scroll.contentOffset.y = max(0, target)
            }
        }
        heading.accessibilityIdentifier = "course-map-heading"
        let review = sectionTitle("이동 시간 초과", linkTitle: "가까운 코스 찾기 ›") { [weak self] in
            guard let self, let previewSchedule else { return }
            offerNearby(course, schedule: previewSchedule, departure: .now) { [weak self] in self?.editStops($0) }
        }
        review.isHidden = true
        if JejuSample.needsNearbyStops(course.transport) {
            previewDirections.update(places: PlaceCatalog.shared.resolve(course.ids), origin: course.origin, transport: course.transport,
                                     isDragging: { [weak self] in self?.reorder.isDragging == true }) { [weak self] in
                guard let self else { return }
                if previewDirections.hasCompleteRoute { reloadSheet() }
                else { walkNotice?.text = "도보 경로를 확인하지 못했어요. 잠시 후 다시 시도해 주세요." }
            }
            let route = JejuSample.schedule(ids: course.ids, transport: course.transport, start: SavedCourse.currentMinute,
                                            origin: course.origin, legMinutes: previewDirections.minutes)
            previewSchedule = route
            review.isHidden = previewDirections.loading || route.excessStop(transport: course.transport, hours: JourneyDefaults.hours) == nil
            if course.transport == "도보", !hasEditedStops, previewDirections.loading || !review.isHidden {
                let text = previewDirections.loading ? "도보 경로를 확인하고 있어요." : "이 출발지에서 걸어서 갈 만한 코스가 없어요. 이동수단이나 출발지를 바꿔 보세요."
                walkNotice = JejuUI.label(text, size: 14, color: palette.muted, lines: 0)
                return [sectionTitle("오늘의 맞춤 코스")]
            }
        } else { previewDirections.cancel() }
        guard previewExpanded else { return [heading, review] }

        let box = UIStoryboard(name: "Course", bundle: nil)
            .instantiateViewController(withIdentifier: "courseInlineMap").view!
        box.translatesAutoresizingMaskIntoConstraints = false
        let map = box.viewWithTag(151) as! CourseMapView
        map.usesNumberPins = true
        let credit = box.viewWithTag(152) as! UILabel
        let center = box.viewWithTag(153) as! UIButton
        center.accessibilityLabel = "지도 중심으로"
        center.addAction(UIAction { [weak map] _ in map?.recenterOnCourse() }, for: .touchUpInside)
        let places = PlaceCatalog.shared.resolve(course.ids)
        map.onStopSelected = { [weak self] index in
            if places.indices.contains(index) { self?.openStop(places[index]) }
        }
        let render = { [weak self, weak map, weak credit] in
            guard let self, let map, let credit else { return }
            let schedule = JejuSample.schedule(ids: course.ids, transport: course.transport,
                                              start: SavedCourse.currentMinute, origin: course.origin,
                                              legMinutes: previewDirections.minutes)
            previewSchedule = schedule
            review.isHidden = previewDirections.loading || schedule.excessStop(transport: course.transport, hours: JourneyDefaults.hours) == nil
            let day = OpeningHoursWarning.jejuCalendar.startOfDay(for: Date())
            let pins = schedule.stops.enumerated().map { index, stop in
                CourseStopPin(index: index, place: stop.place, warning: stop.openingWarning(on: day, includeClosingSoon: true))
            }
            map.showCourse(places, origin: course.origin, lines: previewDirections.lines, stopPins: pins)
            var labels = ["이동 약 \(JejuSample.durationText(schedule.travelMinutes))", previewDirections.summary]
            if previewDirections.usesODsay { labels.append("powered by www.ODsay.com") }
            credit.text = HallaMapCaption.join(labels + places.compactMap(\.coordinateCredit))
        }
        previewDirections.update(places: places, origin: course.origin, transport: course.transport,
                                 isDragging: { [weak self] in self?.reorder.isDragging == true }, completed: render)
        render()
        return [heading, review, box, sectionTitle("이동 경로", linkTitle: "전체 지도 보기 ›", link: fullMap)]
    }

    private var editorStart: TripStart?

    func showEditor() {
        let start = TripStartStore.resolved
        if editorStart != start {
            inlinePanel.collapse()
            previewExpanded = false
            sheet.scrollView.contentOffset = .zero
            editorStart = start
        }
        setSheetExpanded(true, animated: false)
        reloadSheet()
        inlinePanel.restoreAfterDiscovery()
    }

    private func moveStop(from: Int, to: Int) {
        var next = displayedIDs
        guard next.indices.contains(from), next.indices.contains(to), from != to else { return }
        let id = next.remove(at: from)
        next.insert(id, at: to)
        editStops(next)
    }

    private var saveAction = SavedCourses.Action.save
    override var primaryTitle: String { saveAction.title }
    override var primarySymbol: String? { saveAction.symbol }

    func editorRows(course: SavedCourse?) -> [UIView] {
        let ids = walkNotice == nil ? course?.ids ?? [] : []
        saveAction = .init(saved: course.flatMap { SavedCourses.match($0) } != nil, modified: false)
        let stops = JejuSample.schedule(ids: ids, transport: course?.transport ?? "자동차",
                                        start: SavedCourse.currentMinute, origin: course?.origin).stops
        let places = stops.map(\.place)
        let day = OpeningHoursWarning.jejuCalendar.startOfDay(for: Date())
        displayedIDs = places.map(\.id)
        sheet.footerButton.isEnabled = !places.isEmpty
        var rows: [UIView] = []
        for (index, place) in places.enumerated() {
            let row = CourseStopRow()
            row.backgroundColor = palette.card
            row.layer.cornerRadius = 14
            let handle = reorder.makeHandle(title: place.name, index: index, tint: palette.muted)
            handle.isUserInteractionEnabled = places.count > 1
            handle.isAccessibilityElement = places.count > 1
            handle.alpha = places.count > 1 ? 1 : 0.35
            handle.accessibilityCustomActions = [(-1, "앞으로 이동"), (1, "뒤로 이동")].compactMap { delta, title in
                guard places.indices.contains(index + delta) else { return nil }
                return UIAccessibilityCustomAction(name: title) { [weak self] _ in
                    self?.moveStop(from: index, to: index + delta)
                    return true
                }
            }
            let title = UIButton(type: .system)
            let warning = stops[index].openingWarning(on: day, includeClosingSoon: true)
            let note = warning.map { "\n⚠ " + $0.text } ?? ""
            title.setTitle("\(index + 1). \(place.name)\(note)", for: .normal)
            title.titleLabel?.font = .systemFont(ofSize: 16, weight: .heavy)
            title.contentHorizontalAlignment = .leading
            title.tintColor = palette.ink
            title.addAction(UIAction { [weak self] _ in self?.openStop(place) }, for: .touchUpInside)
            let remove = UIButton(type: .system)
            remove.setImage(UIImage(systemName: "xmark"), for: .normal)
            remove.accessibilityLabel = "\(place.name) 삭제"
            remove.tintColor = palette.ink
            remove.isEnabled = places.count > 1
            remove.addAction(UIAction { [weak self] _ in
                guard let self, displayedIDs.count > 1 else { return }
                let previous = displayedIDs
                editStops(previous.filter { $0 != place.id })
                let after = displayedIDs
                showToast("코스에서 뺐어요.", actionTitle: "되돌리기", action: { [weak self] in
                    guard let self, displayedIDs == after else { return }
                    editStops(previous)
                }, bottomOffset: 110)
            }, for: .touchUpInside)
            arrangeStop(row, handle: handle, title: title, remove: remove)
            rows.append(row)
        }
        if places.isEmpty {
            let text = course?.transport == "도보" ? "이 출발지에서 걸어서 갈 만한 코스가 없어요. 이동수단이나 출발지를 바꿔 보세요." : "조건을 바꾸거나 장소를 직접 추가해 보세요."
            rows.append(walkNotice ?? JejuUI.label(text, size: 14, color: palette.muted, lines: 0))
        }
        rows.append(inlinePanel.content(excluding: Set(ids), palette: palette) { id in
            guard let place = PlaceCatalog.shared.byID[id] else { return nil }
            return candidateCard(place: place) { [weak self] in
                guard let self, !displayedIDs.contains(id), PlaceCatalog.shared.byID[id] != nil else { return }
                inlinePanel.addKeepingPosition { self.editStops(self.displayedIDs + [id]) }
                if displayedIDs.contains(id) {
                    showToast("\(place.name) 추가 · 총 \(displayedIDs.count)곳", bottomOffset: 110, duration: 1.5)
                }
            }
        })
        return rows
    }

    func saveRecommendation(_ course: SavedCourse) {
        guard !course.ids.isEmpty else { return }
        if SavedCourses.match(course) != nil {
            savedOffset = sheet.scrollView.contentOffset.y
            (tabBarController as? JourneyTabBarController)?.showSaved(.courses, returningToCourse: true)
            return
        }
        var course = course
        if let previewSchedule, previewSchedule.stops.map(\.place.id) == course.ids {
            guard !isWalkUnavailable, !previewDirections.loading else { return showToast("경로 조회 후 저장할 수 있어요.", bottomOffset: 110) }
            course.travelMinutes = previewSchedule.travelMinutes
        }
        SavedCourses.save(course, from: self) { [weak self] in
            self?.reloadSheet()
            self?.showToast("코스를 저장했어요.", bottomOffset: 110)
        }
    }

    private func arrangeStop(_ row: UIControl, handle: UIView, title: UIButton, remove: UIButton) {
        let stack = UIStackView(arrangedSubviews: [handle, title, remove])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        title.titleLabel?.numberOfLines = 2
        title.titleLabel?.lineBreakMode = .byWordWrapping
        row.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: row.topAnchor, constant: 6),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -6),
            remove.widthAnchor.constraint(equalToConstant: 44),
            remove.heightAnchor.constraint(equalToConstant: 44),
            title.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }
}
