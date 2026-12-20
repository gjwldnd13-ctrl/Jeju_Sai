import UIKit
import MapKit

/// 장소 카드 목록 화면의 공통 구현. 제목, 검색, 분류 칩, 카드 목록으로 구성된다.
/// `DiscoverListViewController`(내 취향의 로컬 발견)와 `RainyPlacesViewController`(비 오는 날 갈 곳)가 상속한다.
class PlaceListViewController: PageViewController {
    // MARK: 하위 클래스가 정하는 값

    var eyebrow: String { "" }
    var headline: String { "" }
    var subtitle: String { "" }
    var searchPlaceholder: String { "" }
    var filters: [String] { [] }
    var listHint: String { "" }
    var detailSegue: String { "" }
    /// 위쪽 범위 전환 버튼. 없으면 `nil`.
    var segmentTitles: [String]? { nil }
    func entries(forSegment index: Int) -> [Place] { [] }

    func showDetail(_ place: Place) {
        performSegue(withIdentifier: detailSegue, sender: place)
    }

    // MARK: 상태

    var segmentIndex = 0
    fileprivate var photoSeed = 0
    private var filterIndex = 0 {
        didSet {
            if oldValue != filterIndex { photoSeed = Int.random(in: 0...Int.max) }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        photoSeed = Int.random(in: 0...Int.max)
        super.viewWillAppear(animated)
    }
    private var query = ""
    private var page = 0

    func resetPage() { page = 0 }
    private var discovery: DiscoverListViewController? { self as? DiscoverListViewController }
    private var pageSize: Int { discovery == nil ? 12 : 10 }
    private var currentTheme: TravelPreference? {
        guard discovery != nil, filterIndex > 0 else { return nil }
        return TravelPreference.allCases[filterIndex - 1]
    }
    private var photoHeights: [NSLayoutConstraint] = []
    private var cardPhotoHeight: CGFloat {
        guard discovery != nil else { return 190 }
        return view.bounds.width >= 730 && view.bounds.height <= 850 ? 118 : 158
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // iPad 가로에서 첫 카드의 버튼까지 보이게 하고 회전해도 이미지 선택은 유지한다.
        let height = cardPhotoHeight
        for constraint in photoHeights where constraint.constant != height { constraint.constant = height }
    }

    private let listStack = JejuUI.stack(.vertical, spacing: 16)
    private let countLabel = JejuUI.label(size: 20, weight: .heavy, color: .black)

    private var visibleEntries: [Place] {
        let name = filters.isEmpty ? "전체" : filters[filterIndex]
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let entries = entries(forSegment: segmentIndex)
        if let discovery {
            let theme = currentTheme
            if theme == nil && trimmed.isEmpty { return entries }
            return entries.filter { place in
                guard theme?.matches(place) ?? true else { return false }
                return trimmed.isEmpty || discovery.matches(place, query: trimmed)
            }
        }
        return entries.filter { entry in
            (name == "전체" || entry.filter == name) &&
            entry.matches(trimmed)
        }
    }

    // MARK: 내용

    override func buildContent() -> [UIView] {
        var views = [UIView]()
        if discovery == nil {
            let eyebrowLabel = JejuUI.label(eyebrow, size: 13, weight: .heavy, color: pagePalette.highlight)
            eyebrowLabel.attributedText = NSAttributedString(string: eyebrow, attributes: [
                .kern: 2.2, .font: UIFont.systemFont(ofSize: 13, weight: .heavy), .foregroundColor: pagePalette.highlight,
            ])
            views = [eyebrowLabel, heading(headline, size: 32), bodyText(subtitle, size: 14)]
        }
        if let titles = segmentTitles { views.append(segment(titles)) }
        views.append(searchBox())
        if filters.count > 1 { views.append(chipScroller()) }
        views.append(countHeader())
        views.append(listStack)
        updateList()
        return views
    }

    private func segment(_ titles: [String]) -> UIView {
        let buttons = titles.enumerated().map { index, title in
            let button = OptionButton(title: title, palette: flowPalette, height: 44)
            button.isSelected = index == segmentIndex
            button.addAction(UIAction { [weak self] _ in
                self?.segmentIndex = index
                self?.page = 0
                self?.reload()
            }, for: .touchUpInside)
            return button
        }
        let row = JejuUI.stack(.horizontal, spacing: 6, buttons).distributed()
        return cardContainer(row, padding: 6, radius: 18)
    }

    /// 선택 버튼 색은 시안의 파란색을 쓴다.
    private var flowPalette: FlowPalette {
        FlowPalette(sheet: pagePalette.background, ink: pagePalette.ink, muted: pagePalette.muted, line: pagePalette.line,
                    option: FlowPalette.warm.option, card: pagePalette.card, accent: pagePalette.accent, accentText: .white,
                    cta: pagePalette.cta, ctaText: .white, hero: pagePalette.accent)
    }

    private func searchBox() -> UIView {
        let field = UITextField()
        field.placeholder = searchPlaceholder
        if discovery != nil {
            field.attributedPlaceholder = NSAttributedString(string: searchPlaceholder,
                                                             attributes: [.foregroundColor: pagePalette.muted])
        }
        field.font = .systemFont(ofSize: 15)
        field.textColor = pagePalette.ink
        field.text = query
        field.returnKeyType = .search
        field.clearButtonMode = .whileEditing
        field.leftViewMode = .always
        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = pagePalette.muted
        icon.contentMode = .center
        icon.frame = CGRect(x: 0, y: 0, width: 30, height: 20)
        if discovery != nil {
            let spacer = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 22))
            spacer.addSubview(icon)
            icon.frame = CGRect(x: 0, y: 2, width: 18, height: 18)
            icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 13)
            field.leftView = spacer
        }
        if discovery == nil { field.leftView = icon }
        field.accessibilityLabel = searchPlaceholder
        field.addAction(UIAction { [weak self, weak field] _ in
            self?.page = 0
            self?.query = field?.text ?? ""
            self?.updateList()
        }, for: .editingChanged)
        field.addAction(UIAction { [weak field] _ in field?.resignFirstResponder() }, for: .editingDidEndOnExit)
        let box = cardContainer(field, padding: discovery == nil ? 14 : 11, radius: discovery == nil ? 26 : 16)
        box.heightAnchor.constraint(greaterThanOrEqualToConstant: discovery == nil ? 54 : 48).isActive = true
        return box
    }

    private var chipButtons = [UIButton]()

    private func chipScroller() -> UIView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        let row = JejuUI.stack(.horizontal, spacing: 8)
        var buttons = [UIButton]()
        for (index, name) in filters.enumerated() {
            var config = UIButton.Configuration.filled()
            config.cornerStyle = .capsule
            config.baseBackgroundColor = index == filterIndex ? FlowPalette.warm.accent : FlowPalette.warm.option
            config.baseForegroundColor = index == filterIndex ? .white : pagePalette.ink
            config.contentInsets = NSDirectionalEdgeInsets(top: 9, leading: 13, bottom: 9, trailing: 13)
            config.background.strokeColor = index == filterIndex ? FlowPalette.warm.accent : pagePalette.line
            config.background.strokeWidth = 1
            var title = AttributedString(name)
            title.font = .systemFont(ofSize: 13, weight: .heavy)
            config.attributedTitle = title
            let button = UIButton(configuration: config)
            let width = (name as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 13, weight: .heavy)]).width
            button.widthAnchor.constraint(equalToConstant: ceil(width) + 28).isActive = true
            button.addAction(UIAction { [weak self, weak scroll, weak button] _ in
                guard let self else { return }
                if let scroll, let button {
                    scroll.scrollRectToVisible(button.convert(button.bounds, to: scroll).insetBy(dx: -4, dy: 0), animated: true)
                }
                self.page = 0
                self.filterIndex = index
                for (position, item) in self.chipButtons.enumerated() {
                    let selected = position == index
                    item.configuration?.baseBackgroundColor = selected ? FlowPalette.warm.accent : FlowPalette.warm.option
                    item.configuration?.baseForegroundColor = selected ? .white : self.pagePalette.ink
                    item.configuration?.background.strokeColor = selected ? FlowPalette.warm.accent : self.pagePalette.line
                    item.accessibilityTraits = selected ? [.button, .selected] : .button
                }
                self.updateList()
            }, for: .touchUpInside)
            button.accessibilityTraits = index == filterIndex ? [.button, .selected] : .button
            buttons.append(button)
            row.addArrangedSubview(button)
        }
        chipButtons = buttons
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            scroll.heightAnchor.constraint(equalToConstant: 40),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        return scroll
    }

    private func countHeader() -> UIView {
        if discovery != nil {
            return JejuUI.stack(.vertical, spacing: 3, [countLabel, bodyText(listHint, size: 12)])
        }
        countLabel.textColor = pagePalette.ink
        return JejuUI.stack(.vertical, spacing: 4, [countLabel, bodyText(listHint, size: 14)])
    }

    fileprivate func updateList() {
        var items = visibleEntries
        if discovery != nil {
            // 예: 성산일출봉을 검색하면 주변 상점도 나오므로 정확히 일치하는 지명을 우선한다.
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let exact = term.isEmpty ? [] : Array(items.indices.lazy.filter { items[$0].name == term }.prefix(2))
            if exact.count == 1, let index = exact.first, index != 0 {
                let match = items.remove(at: index)
                items.insert(match, at: 0)
            }
        }
        let lastPage = max(0, (items.count - 1) / pageSize)
        page = min(page, lastPage)
        let visible = items.dropFirst(page * pageSize).prefix(pageSize)
        let count = items.count
        let size: CGFloat = discovery == nil ? 22 : 18
        let text = NSMutableAttributedString(string: "당신을 위한 장소 ", attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: pagePalette.ink,
        ])
        text.append(NSAttributedString(string: "\(count)", attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: pagePalette.highlight,
        ]))
        countLabel.attributedText = text
        photoHeights.removeAll()
        listStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let error = JourneyStore.shared.errorMessage { listStack.addArrangedSubview(bodyText(error)) }
        if PlaceCatalog.shared.places.isEmpty {
            listStack.addArrangedSubview(bodyText("장소 데이터를 불러올 수 없어요."))
            return
        }
        if items.isEmpty {
            if discovery != nil {
                let reset = actionButton("검색어와 테마 초기화", filled: false) { [weak self] in
                    guard let self else { return }
                    self.query = ""
                    self.filterIndex = 0
                    self.resetPage()
                    self.reload()
                    self.scrollView.setContentOffset(.zero, animated: false)
                }
                let empty = JejuUI.stack(.vertical, spacing: 14, [bodyText("검색 결과가 없어요", size: 17), reset])
                listStack.addArrangedSubview(cardContainer(empty))
            } else {
                listStack.addArrangedSubview(bodyText("조건에 맞는 장소가 없어요. 다른 분류를 골라 보세요."))
            }
            return
        }
        let cards = visible.map(placeCard)
        let rows = self is DiscoverListViewController ? AdaptiveCardRow.rows(cards) : cards
        rows.forEach { listStack.addArrangedSubview($0) }
        if lastPage > 0 {
            let previous = actionButton("이전", filled: false) { [weak self] in self?.movePage(-1) }
            let next = actionButton("다음", filled: true) { [weak self] in self?.movePage(1) }
            previous.isEnabled = page > 0
            next.isEnabled = page < lastPage
            let label = bodyText("\(page + 1) / \(lastPage + 1)")
            label.textAlignment = .center
            let controls = JejuUI.stack(.horizontal, spacing: 8, [previous, label, next]).distributed()
            listStack.addArrangedSubview(discovery == nil ? controls : cardContainer(controls, padding: 10))
        }
    }

    private func movePage(_ offset: Int) {
        page += offset
        updateList()
        scrollView.setContentOffset(.zero, animated: false)
    }

    // MARK: 카드

    private func placeCard(_ entry: Place) -> UIView {
        let card = UIView()
        card.backgroundColor = pagePalette.card
        card.layer.cornerRadius = 22
        card.layer.borderWidth = 1
        card.layer.borderColor = pagePalette.line.cgColor
        card.clipsToBounds = true

        let photo = UIImageView()
        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        photo.translatesAutoresizingMaskIntoConstraints = false

        let theme = currentTheme ?? TravelPreference.allCases.first { $0.matches(entry) }
        let badgeTitle = discovery == nil ? entry.categoryName : (theme?.badgeTitle ?? entry.categoryName)
        let badge = PaddedLabel(text: discovery == nil ? entry.categoryName + " · 대표 이미지" : badgeTitle, size: 13, weight: .heavy, color: pagePalette.ink, background: UIColor(light: UIColor(hex: 0xF7F1C9), dark: UIColor(hex: 0x50452C)))
        let credit = PaddedLabel(text: "대표 이미지", size: 10, weight: .medium, color: .white, background: .black.withAlphaComponent(0.55))
        credit.translatesAutoresizingMaskIntoConstraints = false
        credit.isHidden = discovery == nil
        PlacePhoto.show(entry, in: photo, seed: photoSeed) { [weak badge, weak credit] in
            badge?.setText(badgeTitle)
            credit?.isHidden = true
        }
        badge.layer.cornerRadius = 16
        badge.translatesAutoresizingMaskIntoConstraints = false
        let heart = favoriteButton(entry)

        let title = JejuUI.label(entry.name, size: discovery == nil ? 20 : 17, weight: .heavy, color: pagePalette.ink, lines: 0)
        let place = PaddedLabel(text: entry.indoorLabel, size: 12, weight: .heavy,
                                color: UIColor(hex: 0x8F3C14), background: UIColor(hex: 0xFFEBDD))
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let titleRow = JejuUI.stack(.horizontal, spacing: 8, [title, place])
        titleRow.alignment = .center
        let summary = bodyText(discovery?.summary(for: entry) ?? entry.address, size: discovery == nil ? 14 : 13)
        if discovery != nil { summary.numberOfLines = 2 }
        let secondaryTag = discovery == nil ? (entry.district ?? entry.categoryName) : "로컬 큐레이션"
        let tags = JejuUI.stack(.horizontal, spacing: 6, [
            PaddedLabel(text: entry.visitLabel, size: 12, weight: .heavy, color: pagePalette.ink, background: UIColor(light: UIColor(hex: 0xEFE9E0), dark: UIColor(hex: 0x314350))),
            PaddedLabel(text: secondaryTag, size: 12, weight: .heavy, color: pagePalette.accent, background: UIColor(light: UIColor(hex: 0xE8EBFF), dark: UIColor(hex: 0x263454))),
            UIView(),
        ])

        let openDetail: () -> Void = { [weak self] in self?.showDetail(entry) }
        let discover = self is DiscoverListViewController
        let why = JejuUI.placeButton("왜 추천해요? ›", primary: false, action: openDetail)
        let ids = discovery?.courseIDs ?? weatherCourse?.ids ?? JourneyStore.shared.ids(.itinerary)
        let added = ids.contains(entry.id)
        let addedTitle = discover ? "코스에서 빼기" : "✓ 코스에 담김"
        let add = JejuUI.placeButton(added ? addedTitle : "＋ 코스에 담기", primary: true) { [weak self] in
            if let discovery = self?.discovery {
                discovery.changeCourse(entry.id)
            } else if let route = self?.weatherCourse {
                route.togglePlace(entry.id)
                self?.updateList()
            } else {
                JourneyStore.shared.toggle(.itinerary, id: entry.id)
                self?.updateList()
            }
        }
        why.configuration?.baseForegroundColor = PagePalette.adaptive.accent
        why.configuration?.background.strokeColor = PagePalette.adaptive.accent
        add.configuration?.baseBackgroundColor = PagePalette.cream.accent
        add.isEnabled = !((discover || weatherCourse != nil) && added && ids.count == 1 && discovery?.allowsEmptyCourse != true)
        let buttons = JejuUI.stack(.horizontal, spacing: 8, [why, add]).distributed()

        let body = JejuUI.stack(.vertical, spacing: 10, [titleRow, summary, tags])
        if discover { body.addArrangedSubview(DiscoveryHoursLabel(entry, muted: pagePalette.muted)) }
        body.addArrangedSubview(buttons)
        body.isLayoutMarginsRelativeArrangement = true
        body.layoutMargins = discover ? UIEdgeInsets(top: 14, left: 15, bottom: 14, right: 15)
            : UIEdgeInsets(top: 16, left: 18, bottom: 18, right: 18)

        let photoHeight = photo.heightAnchor.constraint(equalToConstant: cardPhotoHeight)
        if discover { photoHeights.append(photoHeight) }
        [photo, badge, heart, body, credit].forEach(card.addSubview)
        if discover {
            let detail = UIButton(type: .custom)
            detail.accessibilityLabel = entry.name + " 왜 추천해요?"
            detail.addAction(UIAction { _ in openDetail() }, for: .touchUpInside)
            detail.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(detail)
            card.bringSubviewToFront(heart)
            NSLayoutConstraint.activate([
                detail.topAnchor.constraint(equalTo: card.topAnchor),
                detail.leadingAnchor.constraint(equalTo: card.leadingAnchor),
                detail.trailingAnchor.constraint(equalTo: card.trailingAnchor),
                detail.bottomAnchor.constraint(equalTo: buttons.topAnchor)
            ])
        }
        NSLayoutConstraint.activate([
            photo.topAnchor.constraint(equalTo: card.topAnchor),
            photo.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            photo.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            photoHeight,
            credit.trailingAnchor.constraint(equalTo: photo.trailingAnchor, constant: -10),
            credit.bottomAnchor.constraint(equalTo: photo.bottomAnchor, constant: -8),
            badge.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            badge.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            heart.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            heart.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            body.topAnchor.constraint(equalTo: photo.bottomAnchor),
            body.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: card.bottomAnchor),
        ])
        return card
    }

    private func favoriteButton(_ entry: Place) -> UIButton {
        var config = UIButton.Configuration.filled()
        let liked = JourneyStore.shared.ids(.favorite).contains(entry.id)
        config.image = UIImage(systemName: liked ? "heart.fill" : "heart", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .bold))
        config.baseBackgroundColor = pagePalette.card.withAlphaComponent(0.92)
        config.baseForegroundColor = liked ? (discovery == nil ? UIColor(hex: 0xD6336C) : pagePalette.highlight) : pagePalette.ink
        config.cornerStyle = .capsule
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: 46), button.heightAnchor.constraint(equalToConstant: 46)])
        button.accessibilityLabel = liked ? "\(entry.name) 좋아요 취소" : "\(entry.name) 좋아요"
        button.addAction(UIAction { [weak self] _ in
            JourneyStore.shared.toggle(.favorite, id: entry.id)
            self?.updateList()
        }, for: .touchUpInside)
        return button
    }

    private func actionButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> UIButton {
        var config = filled ? UIButton.Configuration.filled() : UIButton.Configuration.plain()
        config.cornerStyle = .large
        config.baseBackgroundColor = pagePalette.accent
        config.baseForegroundColor = filled ? .white : pagePalette.accent
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: discovery == nil ? 15 : 13, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: discovery == nil ? 52 : 44).isActive = true
        if !filled {
            button.layer.cornerRadius = 16
            button.layer.borderWidth = 1.5
            button.layer.borderColor = pagePalette.accent.cgColor
        }
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}

// 목록과 추천 팝업에서 검색 상태와 스크롤 위치를 유지한 채 시간 문구만 갱신한다.
private final class DiscoveryHoursLabel: UILabel {
    private let place: Place
    private let muted: UIColor
    private var nextRefresh: Task<Void, Never>?

    init(_ place: Place, muted: UIColor) {
        self.place = place
        self.muted = muted
        super.init(frame: .zero)
        font = .systemFont(ofSize: 13, weight: .semibold)
        numberOfLines = 0
        refresh()
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        nextRefresh?.cancel()
        nextRefresh = nil
        NotificationCenter.default.removeObserver(self, name: UIApplication.didBecomeActiveNotification, object: nil)
        guard window != nil, place.openingHours.status == "weekly" else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        refresh()
    }

    @objc private func refresh() {
        let now = Date()
        let calendar = OpeningHoursWarning.jejuCalendar
        let status = OpeningHoursWarning.discoveryStatus(place.openingHours, at: now, stay: place.expectedVisitMinutes)
        textColor = status.warning ? UIColor(hex: 0xAE302A) : muted
        guard place.openingHours.status == "weekly", status.text != OpeningHoursWarning.unverified.text else {
            text = status.text
            return
        }
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        text = "제주 " + JejuSample.clockText(minute) + " 기준 · " + status.text
        guard window != nil, let next = calendar.dateInterval(of: .minute, for: now)?.end else { return }
        nextRefresh?.cancel()
        nextRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow)))
            if !Task.isCancelled { self?.refresh() }
        }
    }
}

private extension TravelPreference {
    var badgeTitle: String {
        switch self {
        case .food: return "🍊 " + title
        case .rest: return "🌿 " + title
        case .activity: return "🥾 " + title
        case .culture: return "🎨 " + title
        }
    }
}

/// 발견 탭의 "내 취향의 로컬 발견" 목록.
final class DiscoverListViewController: PlaceListViewController {
    enum Scope: Int { case all, indoor }

    var initialScope: Scope?

    @IBOutlet private weak var backdrop: UIImageView!
    @IBOutlet private weak var backdropShade: ScrimView!
    override var hidesJourneyBar: Bool { true }
    weak var editingMood: MoodViewController?
    weak var editingRoute: RouteFlowViewController?
    var addBeforeHike: Bool?
    weak var editingHalla: HallasanCourseViewController?
    fileprivate var allowsEmptyCourse: Bool { editingHalla != nil }

    @IBOutlet private weak var discoveryHeadline: UILabel!
    @IBOutlet private weak var contextLabel: UILabel!
    @IBOutlet private weak var kicker: UILabel!

    @IBOutlet private weak var courseNotice: UIButton!
    @IBOutlet private weak var noticeTop: NSLayoutConstraint!
    private var noticeTask: Task<Void, Never>?
    var moodIDs: [String]?
    var moodTransport: String?
    var moodOrigin: SavedCourse.Origin?
    var onMoodChange: (([String]) -> Void)?
    private lazy var suggestedIDs = JejuSample.proposal(active: false, hours: 4)

    // 저장 목록에서 따로 연 일정은 바꾸지 않는다.
    private var activeCourse: RouteFlowViewController? {
        if let editingRoute { return editingRoute }
        let stacks = tabBarController?.viewControllers?.compactMap { $0 as? UINavigationController } ?? []
        return stacks.flatMap(\.viewControllers).compactMap { $0 as? LocalCourseViewController }
            .first { $0.itineraryIDs == nil }
    }

    fileprivate var courseIDs: [String] {
        if let editingHalla { return editingHalla.extraIDs }
        if let moodIDs { return moodIDs }
        return activeCourse?.ids ?? JejuSample.routeDraft ?? suggestedIDs
    }

    fileprivate func changeCourse(_ id: String, from sheet: RecommendationViewController? = nil) {
        let ids = courseIDs
        let remove = ids.contains(id)
        if let editingHalla {
            editingHalla.changeExtra(id, from: sheet ?? self, before: addBeforeHike) { [weak self, weak sheet] in
                self?.courseChanged(remove: remove, sheet: sheet)
            }
            return
        }
        let next = remove ? ids.filter { $0 != id } : ids + [id]
        guard !next.isEmpty else { return }
        if moodIDs != nil {
            moodIDs = next
            onMoodChange?(next)
        } else if let route = activeCourse {
            route.replacePlaceIDs(with: next)
        } else {
            JejuSample.routeDraft = next
        }
        courseChanged(remove: remove, sheet: sheet)
    }

    private func courseChanged(remove: Bool, sheet: RecommendationViewController?) {
        updateList()
        sheet?.reload()
        let button: UIButton = sheet?.courseNotice ?? courseNotice
        noticeTask?.cancel()
        courseNotice.isHidden = true
        let message = remove ? "코스에서 뺐어요." : "코스에 추가했어요."
        button.configuration?.baseBackgroundColor = pagePalette.ink
        button.configuration?.baseForegroundColor = pagePalette.background
        let action = editingMood == nil ? "코스 보기" : "편집으로 돌아가기"
        button.configuration?.title = message + "   " + action + " →"
        button.accessibilityLabel = action
        button.accessibilityValue = message
        button.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: message + " " + action)
        let duration: Duration = editingMood == nil ? .milliseconds(3200) : .seconds(5)
        noticeTask = Task { [weak button] in
            try? await Task.sleep(for: duration)
            if !Task.isCancelled { button?.isHidden = true }
        }
    }

    fileprivate func showCourse() {
        noticeTask?.cancel()
        courseNotice.isHidden = true
        if let editor = (editingMood as UIViewController?) ?? editingRoute ?? editingHalla {
            if let target = editor.navigationController, target !== navigationController {
                navigationController?.popViewController(animated: false)
                target.popToViewController(editor, animated: false)
                target.tabBarController?.selectedViewController = target
            } else {
                navigationController?.popToViewController(editor, animated: true)
            }
        } else {
            go("DIS-VC-002-button-2-segue")
        }
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        if let detail = segue.destination as? RecommendationViewController, let place = sender as? Place {
            detail.entry = place
            detail.seed = photoSeed
            detail.owner = self
            detail.changed = { [weak self] in self?.updateList() }
        }
        if let destination = segue.destination as? LocalCourseViewController {
            if let moodTransport {
                destination.transport = moodTransport
                destination.origin = moodOrigin
                destination.draftDeparture = Date()
            } else if let route = activeCourse {
                destination.transport = route.transport
                destination.origin = route.origin
                destination.draftDeparture = route.draftDeparture
            }
            destination.replacePlaceIDs(with: courseIDs)
        }
    }

    private var context: JejuSample.DiscoveryContext?
    private var rankedPlaces = [Place]()
    private var searchText = [String: String]()

    fileprivate func matches(_ place: Place, query: String) -> Bool {
        if searchText[place.id] == nil {
            let themes = TravelPreference.allCases.filter { $0.matches(place) }.map(\.title)
            searchText[place.id] = ([place.name, summary(for: place), place.address, place.filter] + place.moodTags + themes)
                .joined(separator: "\n")
        }
        return searchText[place.id]?.localizedCaseInsensitiveContains(query) == true
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let initialScope { segmentIndex = initialScope.rawValue }
        if initialScope == .indoor { discoveryHeadline.text = "잠시 쉬어 갈 곳" }
        // 스토리보드의 기존 상단 페이지 영역은 여백까지 제거하고 하단에서만 이동한다.
        view.viewWithTag(1314)?.removeFromSuperview()
        // 무드에서 열린 목록은 상세와 같이 하단에서 편집으로 복귀한다.
        if editingMood != nil { noticeTop.isActive = false }
        courseNotice.addAction(UIAction { [weak self] _ in self?.showCourse() }, for: .touchUpInside)
        view.backgroundColor = pagePalette.background
        backdrop.isHidden = true
        backdropShade.isHidden = true
        kicker.attributedText = NSAttributedString(string: initialScope == .indoor ? "TAKE A BREAK" : "LOCAL DISCOVERY", attributes: [.kern: 1.8])
        contextLabel.textColor = pagePalette.muted
        contextLabel.text = initialScope == .indoor ? "제주 전역 · 날씨에 맞춰 쉬어 가세요" : "제주 · 취향에 맞는 장소"
        if initialScope != .indoor, let start = TripStartStore.current, start.source == .gps {
            let point = CLLocation(latitude: start.coordinate.latitude, longitude: start.coordinate.longitude)
            Task { [weak self] in
                guard let request = MKReverseGeocodingRequest(location: point),
                      let items = try? await request.mapItems,
                      let city = items.first?.addressRepresentations?.cityName else { return }
                self?.contextLabel.text = city + " · 취향에 맞는 장소"
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated),
                                               name: PlaceCatalog.didChange, object: nil)
    }

    @objc private func catalogUpdated() {
        guard viewIfLoaded?.window != nil else { return }
        rankPlaces()
        updateList()
    }

    private func rankPlaces() {
        let current = JejuSample.DiscoveryContext(origin: moodOrigin)
        if context?.revision != current.revision { searchText.removeAll() }
        context = current
        rankedPlaces = current.list()
    }

    override func buildContent() -> [UIView] {
        if context != JejuSample.DiscoveryContext(origin: moodOrigin) {
            rankPlaces()
            resetPage()
            scrollView.setContentOffset(.zero, animated: false)
        }
        return super.buildContent()
    }

    /// 소개 문장이 없는 장소는 확인된 지명, 분류와 태그만 사용한다.
    fileprivate func summary(for place: Place) -> String {
        let facts = place.displayTags.joined(separator: " · ")
        let locality = place.locality
        return facts.isEmpty ? "\(locality)의 \(place.categoryName)" : "\(locality) · \(place.categoryName) · \(facts)"
    }

    override var searchPlaceholder: String {
        initialScope == .indoor ? "카페, 미술관, 박물관을 찾아보세요" : "책방, 카페, 시장을 찾아보세요"
    }
    override var filters: [String] { ["전체"] + TravelPreference.allCases.map(\.title) }
    override var segmentTitles: [String]? { initialScope == nil ? nil : ["모든 장소", "실내만"] }
    override var listHint: String {
        if initialScope == .indoor {
            return segmentIndex == Scope.indoor.rawValue ? "실내 카페와 문화공간을 먼저 보여드려요." : "야외와 실내외 미확인 장소도 포함돼요."
        }
        return "인기 순위가 아닌 여행 맥락으로 골랐어요."
    }
    override var detailSegue: String { "DIS-VC-002-button-1-segue" }
    override func entries(forSegment index: Int) -> [Place] {
        guard index == Scope.indoor.rawValue else { return rankedPlaces }
        let indoor = rankedPlaces.filter { $0.isIndoor == true }
        guard initialScope == .indoor else { return indoor }
        // 같은 그룹 안에서는 기존 취향과 거리 순위를 유지한다.
        func isRestStop(_ place: Place) -> Bool {
            place.category == "cafe" || place.category == "museum" ||
                (place.category == "publicFacility" && place.name.hasSuffix("전시실"))
        }
        return indoor.filter { isRestStop($0) } + indoor.filter { !isRestStop($0) }
    }
}

/// 날씨 지도에서 선택한 날씨에 맞는 즐기기 장소 목록.
final class RainyPlacesViewController: PlaceListViewController {
    var weather: JejuWeatherPreview?
    private var sky: JejuWeatherPreview.Sky { weather?.sky ?? .rain }
    private var usesIndoorPlaces: Bool { sky == .wind || sky == .snow }

    override var eyebrow: String { "제주 · 즐기기" }
    override var headline: String { weather?.guide.title ?? "비가 반가운 제주" }
    override var subtitle: String { weather?.guide.subtitle ?? "비 오는 날 추천 장소" }
    override var searchPlaceholder: String {
        if usesIndoorPlaces { return "미술관, 카페, 실내 관광지를 찾아보세요" }
        return sky == .rain ? "폭포, 숲길, 미술관을 찾아보세요" : "해안, 공원, 숲길을 찾아보세요"
    }
    override var filters: [String] { ["전체"] }
    override var listHint: String {
        sky == .rain ? "비가 많이 오면 숲길이나 전망대가 통제될 수 있어요." : "방문 전 운영 여부를 확인해 주세요."
    }
    override var detailSegue: String { "WEA-VC-003-button-1-segue" }
    override func entries(forSegment index: Int) -> [Place] {
        if sky == .rain { return JejuSample.rainPlaces }
        let places: [Place]
        if usesIndoorPlaces {
            let categories = ["museum", "cafe", "market", "touristAttraction"]
            places = JejuSample.indoorEntries.filter { categories.contains($0.category) }
        } else {
            let categories = ["beach", "park", "walkingTrail", "touristAttraction"]
            places = JejuSample.catalogPlaces.filter { $0.isIndoor == false && categories.contains($0.category) }
        }
        return TravelPreference.ranked(places, by: TravelPreference.selected)
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard let detail = segue.destination as? RainyDetailViewController, let place = sender as? Place else { return }
        detail.place = place
        detail.enjoySky = sky
    }
}

/// 장소 상세. 목록에서 고른 장소의 설명과 이유를 보여 준다.
class PlaceDetailViewController: PageViewController {
    struct CourseVisit {
        let stop: JejuSample.Stop
        let warning: OpeningHoursWarning?
    }

    private lazy var actions = PlaceActionBar(in: self, scroll: scrollView)
    weak var discovery: DiscoverListViewController?
    var courseVisit: CourseVisit?
    var canRemoveCourseStop = false
    var removeCourseStop: (() -> Bool)?

    override func buildContent() -> [UIView] {
        let entry = courseVisit.map { PlaceEntry(place: $0.stop.place) }
            ?? JejuSample.selectedEntry ?? JejuSample.discoverEntries[0]
        let photo = UIImageView(image: entry.image)
        let localPlace = self is LocalDetailViewController ? entry.place : nil
        if let localPlace { PlacePhoto.show(localPlace, in: photo) }
        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        photo.layer.cornerRadius = 22
        photo.translatesAutoresizingMaskIntoConstraints = false
        photo.heightAnchor.constraint(equalToConstant: 240).isActive = true

        let indoor = localPlace?.indoorLabel ?? (entry.isIndoor ? "실내" : "야외")
        let knownStay = localPlace?.courseVisitMinutes
        let stayLabel = knownStay == nil ? "체류 예시" : "예상 체류"
        let stay = courseVisit?.stop.stay ?? knownStay ?? Int(entry.stayMinutes)
        let tags = JejuUI.stack(.horizontal, spacing: 6, [
            PaddedLabel(text: entry.badge, size: 12, weight: .heavy, color: pagePalette.ink, background: UIColor(light: UIColor(hex: 0xF7F1C9), dark: UIColor(hex: 0x50452C))),
            PaddedLabel(text: indoor, size: 12, weight: .heavy, color: UIColor(hex: 0x8F3C14), background: UIColor(hex: 0xFFEBDD)),
            PaddedLabel(text: "◷ \(stayLabel) \(stay)분", size: 12, weight: .heavy, color: pagePalette.ink, background: UIColor(light: UIColor(hex: 0xEFE9E0), dark: UIColor(hex: 0x314350))),
            UIView(),
        ])
        let why = JejuUI.stack(.vertical, spacing: 6, [
            JejuUI.label("왜 추천해요?", size: 16, weight: .heavy, color: pagePalette.ink),
            bodyText(entry.story, size: 15),
        ])
        let note = bodyText(courseVisit == nil
            ? "운영 시간과 날씨는 시연용 예시예요. 방문 전에 공식 안내를 확인해 주세요."
            : "운영시간은 등록된 정보 기준이에요. 방문 전에 공식 안내를 확인해 주세요.", size: 13)

        var views: [UIView] = [photo, heading(entry.title, size: 28), tags]
        if let visit = courseVisit {
            let hours = visit.stop.place.openingHours
            let arrival = JejuSample.clockText(visit.stop.arrive)
            let departure = JejuSample.clockText(visit.stop.arrive + visit.stop.stay)
            let registered = bodyText("등록된 운영시간\n" + OpeningHoursWarning.registeredHoursText(hours), size: 15)
            views.append(cardContainer(registered))
            if let note = hours.note, !note.isEmpty { views.append(bodyText(note, size: 13)) }
            views.append(bodyText("예상 방문 시간 \(arrival) ~ \(departure)", size: 15))
            let status = visit.warning?.text ?? "예상 방문 시간에 운영 중"
            views.append(bodyText("도착 \(arrival) 기준 · \(status)", size: 15))
        }
        views.append(contentsOf: [bodyText(entry.summary), cardContainer(why), note])

        let ids = discovery?.courseIDs ?? JourneyStore.shared.ids(.itinerary)
        let visiting = courseVisit != nil
        let added = visiting || ids.contains(entry.id)
        let canToggle = visiting ? canRemoveCourseStop : !(discovery?.allowsEmptyCourse == false && added && ids.count == 1)
        actions.update(id: entry.id, added: added, canToggle: canToggle, course: { [weak self] in
            guard let self else { return }
            if visiting {
                if self.removeCourseStop?() == true { self.goBack() }
            } else if let discovery = self.discovery {
                discovery.changeCourse(entry.id)
                self.reload()
            } else {
                Itinerary.toggle(entry.id)
                self.reload()
            }
        }, favoriteChanged: { [weak self] in self?.reload() })
        return views
    }
}

final class LocalDetailViewController: PlaceDetailViewController {}

final class RecommendationViewController: PageViewController {
    var entry: Place?
    @IBOutlet private weak var actions: PlaceActionBar!
    var addFromSaved: (() -> Void)?
    weak var owner: DiscoverListViewController?
    @IBOutlet fileprivate weak var courseNotice: UIButton!
    var seed = 0
    var changed: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        courseNotice.addAction(UIAction { [weak self] _ in
            guard let self, let owner = self.owner else { return }
            self.dismiss(animated: true) { owner.showCourse() }
        }, for: .touchUpInside)
        preferredContentSize = CGSize(width: 490, height: 720)
        if let entry {
            PlacePhoto.show(entry, in: photo, seed: seed) { [weak self] in self?.photoCaption.isHidden = true }
        }
    }

    @IBOutlet private weak var photo: UIImageView!
    @IBOutlet private weak var photoCaption: UILabel!
    @IBOutlet private weak var placeName: UILabel!
    @IBOutlet private weak var locationLabel: UILabel!
    @IBOutlet private weak var recommendation: UIStackView!
    @IBOutlet private weak var reasonTitle: UILabel!
    @IBOutlet private weak var reasonText: UILabel!
    @IBOutlet private weak var visitDetails: UIStackView!
    @IBOutlet private weak var visitContainer: UIStackView!
    private lazy var visitView = PlaceVisitView.make()

    var facility: FacilityDetail?

    override func reload() {
        placeName.textColor = pagePalette.ink
        photoCaption.textColor = pagePalette.muted
        locationLabel.textColor = pagePalette.muted
        if let target = facility?.item.place ?? entry {
            visitView.configure(place: target, in: self, container: visitContainer)
        }
        if let facility {
            let item = facility.item
            let place = item.place
            photo.image = HallaExtras.tile(for: item.type)
            photo.contentMode = .scaleAspectFit
            photo.backgroundColor = HallaExtras.tileColor(for: item.type)
            photoCaption.isHidden = true
            placeName.text = place.name
            locationLabel.text = "\(facility.course.trailhead) 기준 · \(item.distanceLabel)"
            showInfo(reason: "탐방로 주변의 \(item.type)입니다.", card: visitCard(for: place))
            actions.update(id: place.id, added: facility.current != nil, course: { [weak self] in
                self?.choosePosition(for: facility)
            }, favoriteChanged: { [weak self] in self?.changed?(); self?.reload() })
            return
        }
        guard let place = entry else { return }
        placeName.text = place.name
        locationLabel.text = locationText(for: place)
        let selected = TravelPreference.selected
        let matching = TravelPreference.allCases.filter { selected.contains($0) && $0.matches(place) }.map(\.title)
        let reason = matching.isEmpty
            ? "\(place.locality)에서 찾을 수 있는 \(place.categoryName)입니다. 전체 목록에서 둘러볼 수 있어요."
            : "선택한 취향 ‘\(matching.joined(separator: ", "))’에 맞는 \(place.categoryName)입니다."
        let note = place.weatherNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        showInfo(reason: note.isEmpty ? reason : note, card: visitCard(for: place))
        let ids = owner?.courseIDs ?? []
        let added = ids.contains(place.id)
        actions.update(id: place.id, added: added, canToggle: !(added && ids.count == 1 && owner?.allowsEmptyCourse != true), course: { [weak self] in
            guard let self else { return }
            if let addFromSaved = self.addFromSaved {
                self.dismiss(animated: true, completion: addFromSaved)
            } else {
                self.owner?.changeCourse(place.id, from: self)
            }
        }, favoriteChanged: { [weak self] in
            self?.changed?()
            self?.reload()
        })
    }

    private func showInfo(reason: String, card: UIView) {
        recommendation.backgroundColor = pagePalette.card
        reasonTitle.textColor = pagePalette.ink
        reasonText.textColor = pagePalette.muted
        reasonText.text = reason
        replaceContent(in: visitDetails, with: [card])
    }
}

extension PageViewController {
    func locationText(for place: Place) -> String {
        let start = TripStartStore.resolved.coordinate
        let origin = CLLocation(latitude: start.latitude, longitude: start.longitude)
        let destination = CLLocation(latitude: place.latitude, longitude: place.longitude)
        let kilometers = origin.distance(from: destination) / 1_000
        return "\(place.locality) · 직선거리 약 \(kilometers.formatted(.number.precision(.fractionLength(1))))km"
    }

    func visitCard(for place: Place) -> UIView {
        let weekdays = ["mon": "월", "tue": "화", "wed": "수", "thu": "목", "fri": "금", "sat": "토", "sun": "일"]
        var hours = place.openingHours.intervals.map { interval in
            let days = Set(interval.weekdays) == Set(weekdays.keys) ? "매일"
                : interval.weekdays.compactMap { weekdays[$0] }.joined(separator: "·")
            return "\(days) \(interval.opensAt)–\(interval.closesAt)"
        }
        if place.openingHours.status == "alwaysOpen" { hours = ["상시 개방"] }
        if hours.isEmpty { hours = ["공식 안내 확인"] }
        if let note = place.openingHours.note, !note.isEmpty { hours.append(note) }
        let shortestWalk = place.usageTime?.minimumMinutes ?? place.usageTime?.ascentMinutes
        let longestWalk = place.usageTime?.maximumMinutes
        let walking = [shortestWalk, longestWalk == shortestWalk ? nil : longestWalk].compactMap { $0 }
        let walkingTime = walking.isEmpty ? "공식 안내 확인" : walking.map(String.init).joined(separator: "~") + "분"
        let parking = place.parkingCapacity.map { "\($0)면" } ?? "공식 안내 확인"
        let fee = place.admissionFeeAdultWon.map { $0 == 0 ? "무료" : "성인 \($0.formatted())원" }
        let values = [
            ("주소", place.address), ("카테고리", place.categoryName),
            ("운영시간", hours.joined(separator: "\n")),
            ("걷기", walkingTime), ("요금", fee ?? "공식 안내 확인"), ("주차", parking),
            ("준비물", place.preparationNote ?? "공식 안내 확인"),
        ]
        return visitCard(values, source: Place.officialPage(for: place))
    }

    func visitCard(_ values: [(String, String)], source: URL? = nil) -> UIView {
        var rows: [UIView] = values.map { title, value in
            let label = bodyText(title, size: 13)
            label.widthAnchor.constraint(equalToConstant: 68).isActive = true
            let row = JejuUI.stack(.horizontal, spacing: 10, [label, bodyText(value, size: 14)])
            row.alignment = .top
            return row
        }
        if let source {
            let link = UIButton(configuration: .plain())
            link.configuration?.title = "공식 장소 정보"
            link.configuration?.contentInsets = .zero
            link.contentHorizontalAlignment = .leading
            link.addAction(UIAction { _ in UIApplication.shared.open(source) }, for: .touchUpInside)
            rows.append(link)
        }
        return cardContainer(JejuUI.stack(.vertical, spacing: 9, rows))
    }

    func replaceContent(in stack: UIStackView, with views: [UIView]) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        views.forEach { stack.addArrangedSubview($0) }
    }
}

extension Place {
    // detailsSourceURL에도 자료 출처가 섞여 있어 운영기관의 장소별 안내 주소만 허용한다.
    private static let officialPages: [String: String] = {
        guard let url = Bundle.main.url(forResource: "officialPlacePages", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    static func officialPage(for place: Place) -> URL? {
        guard let address = place.detailsSourceURL, officialPages[place.id] == address,
              let url = URL(string: address), url.scheme == "https", url.host != nil else { return nil }
        return url
    }
}
