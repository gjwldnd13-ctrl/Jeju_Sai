import UIKit

/// 한라산 화면들이 함께 쓰는 선택값(목표, 출발 시각, 고른 코스). 앱을 다시 열어도 남도록 `UserDefaults`에 둔다.
enum HallaSelection {
    private static let goalKey = "jejusai-halla-goal"
    private static let startKey = "jejusai-halla-start"
    private static let courseKey = "jejusai-halla-course"

    static var goal: HallaGoal {
        get { UserDefaults.standard.string(forKey: goalKey).flatMap(HallaGoal.init(rawValue:)) ?? .ridge }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: goalKey) }
    }

    static var startHour: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: startKey)
            return HallaPlanner.startHours.contains(value) ? value : 7
        }
        set { UserDefaults.standard.set(newValue, forKey: startKey) }
    }

    private static let beforeKey = "jejusai-halla-before"
    private static let afterKey = "jejusai-halla-after"

    /// 산행 전에 들를 장소 ID(저장한 장소).
    static var before: [String] {
        get { UserDefaults.standard.stringArray(forKey: beforeKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: beforeKey) }
    }

    /// 하산 후에 들를 장소 ID(저장한 장소).
    static var after: [String] {
        get { UserDefaults.standard.stringArray(forKey: afterKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: afterKey) }
    }

    static func select(_ course: HallaCourse) {
        goal = course.goal
        pickedCourseID = course.id
    }

    /// 직접 고른 코스 ID. 없으면 추천 코스를 쓴다.
    static var pickedCourseID: String? {
        get { UserDefaults.standard.string(forKey: courseKey) }
        set { UserDefaults.standard.set(newValue, forKey: courseKey) }
    }
}

/// 한라산 정보 화면(`hdiscover`). 목표와 출발 시각으로 코스를 추천하고, 예약·주차·주변 시설을 보여 준다.
final class HallasanDiscoverViewController: ImmersiveFlowViewController {
    private enum Segue {
        static let discover = "HAL-VC-001-button-1-segue"
        static let detail = "HAL-VC-001-button-2-segue"
        static let course = "HAL-VC-001-button-3-segue"
    }

    private let data: HallaDataSource = CatalogHallaData()
    private var planner: HallaPlanner
    private var dayOffset = 1
    private var dayPage = 0
    private var facilityFilter = HallaFacility.Kind.stay
    private let reservationURL = URL(string: "https://visithalla.jeju.go.kr")

    @IBOutlet private weak var nameLabel: UILabel!
    @IBOutlet private weak var minutesLabel: UILabel!
    @IBOutlet private weak var photoInfo: UIStackView!

    required init?(coder: NSCoder) {
        planner = HallaPlanner(data: CatalogHallaData(), goal: HallaSelection.goal, startHour: HallaSelection.startHour)
        super.init(coder: coder)
    }

    override var palette: FlowPalette { .warm }
    override var showsSheetTabBar: Bool { false }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("arrow.right", "다음 한라산 코스") }
    override var primaryTitle: String { "한라산 맞춤 코스 보기" }

    private var course: HallaCourse? {
        HallaSelection.pickedCourseID.flatMap(planner.course) ?? planner.recommended()
    }

    private var displayedCourseID: String?
    private var photoTask: Task<Void, Never>?

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated(_:)),
                                               name: PlaceCatalog.didChange, object: nil)
    }

    @objc private func catalogUpdated(_ notification: Notification) {
        reloadSheet()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        planner.goal = HallaSelection.goal
        planner.startHour = HallaSelection.startHour
        reloadSheet()
    }

    override func reloadSheet() {
        planner.date = Date()
        super.reloadSheet()
        let currentCourse = course
        sheet.footerButton.isEnabled = currentCourse != nil
        trailingButton.isEnabled = currentCourse != nil
        guard let current = currentCourse else {
            nameLabel.text = "한라산 탐방로"
            minutesLabel.text = "탐방로 정보 공식 안내 확인"
            trailingButton.accessibilityValue = nil
            return
        }
        nameLabel.text = current.name
        minutesLabel.text = current.durationSummary
        trailingButton.accessibilityValue = current.name
        guard displayedCourseID != current.id else { return }
        displayedCourseID = current.id
        let feature: (title: String, photo: String, fallback: String) = switch current.id {
        case "seongpanak": ("진달래밭 지나 백록담으로", "hallasan-spring", "HallaSpring")
        case "gwaneumsa": ("탐라계곡 너머 삼각봉", "hallasan-autumn", "HallaAutumn")
        case "eorimok": ("윗세오름으로 이어지는 능선", "hallasan-winter", "HallaWinter")
        case "yeongsil": ("병풍바위 따라 오르는 길", "hallasan-1", "HallaSpring")
        case "donnaeko": ("숲과 계곡을 따라 남벽으로", "hallasan-summer", "HallaSummer")
        case "eoseungsaengak": ("제주 북쪽 바다가 보이는 길", "hallasan-2", "HallaAutumn")
        default: ("구름 위로 오르는 한라산", "hallasan-3", "HallaSpring")
        }
        eyebrowLabel?.text = "한라산 · 제주 중앙"
        titleLabel.text = feature.title
        photoTask?.cancel()
        photoTask = TravelBackground.showMood([feature.photo], in: backgroundImageView, fallback: feature.fallback)
        backgroundImageView.accessibilityLabel = "한라산 등산 테마 예시 이미지"
    }

    override func trailingTapped() {
        guard let current = course else { return }
        let courses = data.courses
        guard let index = courses.firstIndex(where: { $0.id == current.id }) else { return }
        let next = courses[(index + 1) % courses.count]
        HallaSelection.select(next)
        planner.goal = next.goal
        UIView.transition(with: view, duration: 0.3, options: .transitionCrossDissolve) {
            self.reloadSheet()
            self.sheet.scrollView.setContentOffset(.zero, animated: false)
        }
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        photoInfo.alpha = expanded ? 0 : 1
    }

    override func primaryTapped() {
        guard let course else { return }
        HallaSelection.pickedCourseID = course.id
        go(Segue.course)
    }

    // MARK: 선택 변경

    private func setGoal(_ goal: HallaGoal) {
        planner.goal = goal
        HallaSelection.goal = goal
        HallaSelection.pickedCourseID = nil
        reloadSheet()
    }

    private func setStart(_ hour: Int) {
        planner.startHour = hour
        HallaSelection.startHour = hour
        reloadSheet()
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        let title = JejuUI.label("한라산, 어디로 오를까요?", size: 26, weight: .heavy, color: palette.ink, lines: 0)
        guard let current = course else { return [title, note("탐방로 정보를 확인할 수 없어요.")] }
        let recommended = planner.recommended()
        var views: [UIView] = [
            title,
            conditionBox(),
            sectionTitle("오늘의 한라산 코스", hint: recommended?.id == current.id ? "추천" : "직접 선택"),
            planCard(current),
        ]
        views.append(HallaUI.entryBanners(planner, course: current))
        views.append(weatherNotice())
        views.append(reservationBlock(current))
        views.append(parkingBlock(current))
        views.append(facilityBlock(current))
        views.append(localDiscover())
        return views
    }

    // MARK: 목표와 출발 시각

    private func conditionBox() -> UIView {
        let goals = HallaGoal.allCases.map { goal -> UIView in
            let button = OptionButton(title: goal.title, palette: palette, height: 52, fontSize: 12)
            button.isSelected = planner.goal == goal
            button.addAction(UIAction { [weak self] _ in self?.setGoal(goal) }, for: .touchUpInside)
            return button
        }
        let starts = HallaPlanner.startHours.map { hour -> UIView in
            let button = OptionButton(title: String(format: "%02d:00", hour), palette: palette)
            button.isSelected = planner.startHour == hour
            button.addAction(UIAction { [weak self] _ in self?.setStart(hour) }, for: .touchUpInside)
            return button
        }
        let column = JejuUI.stack(.vertical, spacing: 6, [
            JejuUI.label("오늘의 목표", size: 15, weight: .heavy, color: palette.ink),
            JejuUI.stack(.horizontal, spacing: 6, goals).distributed(),
            JejuUI.label("출발 예정 시각", size: 12, weight: .bold, color: palette.muted),
            JejuUI.stack(.horizontal, spacing: 6, starts).distributed(),
        ])
        column.setCustomSpacing(10, after: column.arrangedSubviews[0])
        column.setCustomSpacing(14, after: column.arrangedSubviews[1])
        return card(column)
    }

    // MARK: 코스 카드

    private func planCard(_ course: HallaCourse) -> UIView {
        let name = JejuUI.label(course.name, size: 22, weight: .heavy, color: .white)
        let route = JejuUI.label(course.routeLabels.joined(separator: " → "), size: 14,
                                 color: UIColor.white.withAlphaComponent(0.88), lines: 0)
        let facts = JejuUI.label(course.durationSummary, size: 13, weight: .bold, color: .white, lines: 0)
        let reservation = JejuUI.label(course.requiresReservation ? "예약 필수" : "예약 불필요",
                                      size: 12, weight: .bold, color: .white)
        let column = JejuUI.stack(.vertical, spacing: 8, [name, route, facts, reservation])
        let box = UIView()
        box.backgroundColor = palette.hero
        box.layer.cornerRadius = 20
        box.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: box.topAnchor, constant: 18),
            column.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -18),
            column.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 18),
            column.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -18),
        ])
        return box
    }

    /// 시안의 `hl-warn`. 연한 주황 바탕에 "한라산 탐방 예약시스템"만 밑줄 링크로 보인다. 상자 어디를 눌러도 열린다.
    private func weatherNotice() -> UIView {
        let ink = UIColor(hex: 0x7A4300)
        let text = NSMutableAttributedString(
            string: "한라산은 날씨 변화가 심하고, 기상특보 땐 입산이 통제될 수 있어요. 출발 전 ",
            attributes: [.font: UIFont.systemFont(ofSize: 11.5), .foregroundColor: ink])
        text.append(NSAttributedString(string: "한라산 탐방 예약시스템", attributes: [
            .font: UIFont.systemFont(ofSize: 11.5, weight: .heavy), .foregroundColor: ink,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]))
        text.append(NSAttributedString(string: "에서 통제 여부를 확인해 주세요.", attributes: [.font: UIFont.systemFont(ofSize: 11.5), .foregroundColor: ink]))
        let label = UILabel()
        label.attributedText = text
        label.numberOfLines = 0
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false
        let box = UIControl()
        box.backgroundColor = UIColor(hex: 0xFFF0D6)
        box.layer.cornerRadius = 12
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
        ])
        box.accessibilityLabel = text.string
        box.accessibilityTraits = .link
        box.addAction(UIAction { [weak self] _ in
            if let url = self?.reservationURL { UIApplication.shared.open(url) }
        }, for: .touchUpInside)
        return box
    }

    // MARK: 등반 예약

    private func reservationBlock(_ course: HallaCourse) -> UIView {
        var views: [UIView] = [blockTitle("등반 예약")]
        if let reservation = course.place.reservationPolicy {
            views.append(daySelector())
            views.append(note("선택 날짜 \(dayLabel(dayOffset)) · 예약 구간 \(reservation.requiredSection)"))
            if let quota = course.access.dailyQuota {
                views.append(blockTitle("하루 정원 \(quota.formatted())명"))
            }
            if let url = officialURL(course.access.statusURL) {
                views.append(reservationButton("공식 예약현황 확인", destination: url, filled: false))
            }
            if let url = officialURL(reservation.url) {
                views.append(reservationButton("한라산 탐방 예약하기", destination: url))
            }
        } else {
            views.append(note("이 코스는 사전 예약 없이 탐방할 수 있어요."))
        }
        return block(views)
    }

    private func officialURL(_ address: String?) -> URL? {
        guard let address, let url = URL(string: address),
              url.scheme == "https", url.host == "visithalla.jeju.go.kr" else { return nil }
        return url
    }

    private func dayLabel(_ offset: Int) -> String {
        let calendar = HallaSeason.calendar
        let today = planner.date
        let day = calendar.date(byAdding: .day, value: offset, to: today) ?? today
        let parts = calendar.dateComponents([.month, .day, .weekday], from: day)
        let weekday = ["일", "월", "화", "수", "목", "금", "토"][max(0, (parts.weekday ?? 1) - 1)]
        return "\(parts.month ?? 0).\(parts.day ?? 0)(\(weekday))"
    }

    private func dayButton(_ index: Int) -> UIControl {
        let selected = index == dayOffset
        let chip = DayChip(date: dayLabel(index), selected: selected, palette: palette)
        chip.accessibilityLabel = dayLabel(index)
        chip.accessibilityTraits = selected ? [.button, .selected] : .button
        return chip
    }

    private static let dayCount = 7
    private static let daysPerPage = 5

    private func daySelector() -> UIView {
        let first = dayPage * Self.daysPerPage
        let last = min(first + Self.daysPerPage, Self.dayCount)
        let days = (first..<last).map { index -> UIView in
            let button = dayButton(index)
            button.addAction(UIAction { [weak self] _ in
                self?.dayOffset = index
                self?.reloadSheet()
            }, for: .touchUpInside)
            return button
        }
        func arrow(_ symbol: String, label: String, enabled: Bool, delta: Int) -> UIButton {
            var config = UIButton.Configuration.plain()
            config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
            config.baseForegroundColor = palette.ink
            let button = UIButton(configuration: config)
            button.isEnabled = enabled
            button.accessibilityLabel = label
            button.addAction(UIAction { [weak self] _ in
                self?.dayPage += delta
                self?.reloadSheet()
            }, for: .touchUpInside)
            button.widthAnchor.constraint(equalToConstant: 28).isActive = true
            return button
        }
        let hasNext = last < Self.dayCount
        let row = JejuUI.stack(.horizontal, spacing: 4, [
            arrow("chevron.left", label: "이전 날짜", enabled: dayPage > 0, delta: -1),
            JejuUI.stack(.horizontal, spacing: 4, days).distributed(),
            arrow("chevron.right", label: "다음 날짜", enabled: hasNext, delta: 1),
        ])
        row.alignment = .center
        return row
    }

    // MARK: 주차장

    private func parkingBlock(_ course: HallaCourse) -> UIView {
        var views: [UIView] = [blockTitle("주차장 정보")]
        let lots = data.parking(for: course)
        if lots.isEmpty {
            views.append(note("주차장 정보는 공식 안내에서 확인해 주세요."))
        }
        for lot in lots {
            let isAlternative = course.access.parkingPlaceId.map { $0 != lot.id } ?? false
            let name = blockTitle(isAlternative ? "대체 · \(lot.name)" : lot.name)
            let capacity = lot.parkingCapacity.map { "총 \($0.formatted())면" } ?? "면수 공식 안내 확인"
            let detail = note("\(capacity) · \(parkingFeeText(lot.parkingFee))\n\(lot.address)")
            var row = [name, detail]
            if isAlternative, let location = lot.openingHours.note { row.append(note(location)) }
            views.append(innerBox(JejuUI.stack(.vertical, spacing: 4, row)))
        }
        return block(views)
    }

    private func parkingFeeText(_ fee: Place.ParkingFee?) -> String {
        guard let fee else { return "요금 공식 안내 확인" }
        if fee.type == "free" { return "무료" }
        if let tariff = fee.paidHoursNote, !tariff.isEmpty { return tariff }
        var terms: [String] = []
        if let minutes = fee.basicMinutes, let won = fee.basicFeeWon {
            terms.append("최초 \(minutes)분 \(won.formatted())원")
        }
        if let minutes = fee.additionalMinutes, let won = fee.additionalFeeWon {
            terms.append("이후 \(minutes)분당 \(won.formatted())원")
        }
        if let max = fee.dailyMaxWon { terms.append("하루 최대 \(max.formatted())원") }
        return terms.isEmpty ? "요금 공식 안내 확인" : terms.joined(separator: " · ")
    }

    // MARK: 주변 시설

    private func facilityBlock(_ course: HallaCourse) -> UIView {
        let chips = HallaFacility.Kind.allCases.map { filter -> UIView in
            let button = OptionButton(title: filter.title, palette: palette)
            button.isSelected = facilityFilter == filter
            button.addAction(UIAction { [weak self] _ in
                self?.facilityFilter = filter
                self?.reloadSheet()
            }, for: .touchUpInside)
            return button
        }
        let items = data.facilities(facilityFilter, near: course)
        var views: [UIView] = [blockTitle("등산로 입구 근처 숙박 및 편의시설"), JejuUI.stack(.horizontal, spacing: 6, chips).distributed()]
        views.append(contentsOf: items.map { facilityRow($0, key: $0.place.id, course: course) })
        if items.isEmpty { views.append(note("등록된 시설을 확인할 수 없어요.")) }
        return block(views)
    }

    private func position(of key: String) -> FacilityDetail.Position? {
        if HallaSelection.before.contains(key) { return .before }
        if HallaSelection.after.contains(key) { return .after }
        return nil
    }

    private func facilityRow(_ item: HallaFacility, key: String, course: HallaCourse) -> UIView {
        let added = position(of: key)
        let name = JejuUI.label(item.place.name, size: 15, weight: .heavy, color: palette.ink, lines: 0)
        let detail = JejuUI.label("\(item.type) · \(item.distanceLabel)\n\(item.place.address)",
                                  size: 12, color: palette.muted, lines: 0)
        var views: [UIView] = [name, detail]
        if let added {
            views.append(PaddedLabel(text: added == .before ? "산행 전 코스에 추가됨" : "하산 후 코스에 추가됨", size: 11, weight: .heavy,
                                     color: UIColor(hex: 0x1F6B2A), background: UIColor(hex: 0xE4F4E4)))
        }
        let column = JejuUI.stack(.vertical, spacing: 4, views)
        column.alignment = .leading
        column.isUserInteractionEnabled = false
        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = palette.muted
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let row = JejuUI.stack(.horizontal, spacing: 8, [column, chevron])
        row.alignment = .center
        row.isUserInteractionEnabled = false
        let control = innerBox(row)
        let button = UIControl()
        button.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: control.topAnchor),
            button.bottomAnchor.constraint(equalTo: control.bottomAnchor),
            button.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: control.trailingAnchor),
        ])
        button.accessibilityLabel = "\(name.text ?? ""), \(item.type)"
        button.accessibilityTraits = .button
        button.addAction(UIAction { [weak self] _ in self?.showFacility(item, key: key, course: course) }, for: .touchUpInside)
        return control
    }

    private func showFacility(_ item: HallaFacility, key: String, course: HallaCourse) {
        let facility = FacilityDetail(course: course, item: item,
                                      current: position(of: key)) { [weak self] choice in
            HallaSelection.before.removeAll { $0 == key }
            HallaSelection.after.removeAll { $0 == key }
            let message: String
            switch choice {
            case .before?:
                HallaSelection.before.append(key)
                message = "산행 전 코스에 추가했어요."
            case .after?:
                HallaSelection.after.append(key)
                message = "하산 후 코스에 추가했어요."
            case nil:
                message = "코스에서 뺐어요."
            }
            self?.reloadSheet()
            self?.showToast(message, bottomOffset: 200)
        }
        let controller = RecommendationViewController.make(facility: facility)
        present(controller, animated: true)
    }

    // MARK: 로컬 발견

    private func localDiscover() -> UIView {
        let ranked = JejuSample.rankedPlaces(active: planner.isActivePace)
        let spots = JejuUI.stack(.horizontal, spacing: 8, ranked.prefix(2).map { place in
            spotCard(place, detail: place.locality) { [weak self] in
                JejuSample.selectedPlace = place
                self?.go(Segue.detail)
            }
        }).distributed()
        return JejuUI.stack(.vertical, spacing: 10, [
            sectionTitle("내 취향의 로컬 발견", linkTitle: "더 보기 ›", link: { [weak self] in self?.go(Segue.discover) }),
            spots,
        ])
    }

    // MARK: 부품

    /// 시안의 `hl-block`. 테두리가 있는 카드 안에 제목과 내용을 담는다.
    private func block(_ views: [UIView]) -> UIView {
        card(JejuUI.stack(.vertical, spacing: 10, views))
    }

    private func blockTitle(_ text: String) -> UIView {
        JejuUI.label(text, size: 15, weight: .heavy, color: palette.ink, lines: 0)
    }

    /// 카드 안에서 항목을 나누는 옅은 상자(시안의 `--journey-option` 바탕).
    private func innerBox(_ content: UIView, padding: CGFloat = 12) -> UIView {
        let box = UIView()
        box.backgroundColor = palette.option
        box.layer.cornerRadius = 12
        box.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: box.topAnchor, constant: padding),
            content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -padding),
            content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -padding),
        ])
        return box
    }

    private func note(_ text: String) -> UIView {
        JejuUI.label(text, size: 12, color: palette.muted, lines: 0)
    }

    private func card(_ content: UIView, padding: CGFloat = 14) -> UIView {
        let box = UIView()
        box.backgroundColor = palette.card
        box.layer.cornerRadius = 19
        box.layer.borderWidth = 1
        box.layer.borderColor = palette.line.cgColor
        box.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: box.topAnchor, constant: padding),
            content.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -padding),
            content.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -padding),
        ])
        return box
    }

    /// 시안의 `hl-link`. 파란 바탕의 전체 너비 버튼으로 예약 사이트를 연다.
    private func reservationButton(_ title: String, destination: URL, filled: Bool = true) -> UIView {
        var config = filled ? UIButton.Configuration.filled() : .tinted()
        config.baseBackgroundColor = UIColor(hex: 0x3049D8)
        config.baseForegroundColor = filled ? .white : UIColor(hex: 0x3049D8)
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 15, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.accessibilityTraits = .link
        button.addAction(UIAction { _ in UIApplication.shared.open(destination) }, for: .touchUpInside)
        return button
    }
}

/// 예약 날짜 선택 칸. 좁은 화면에서도 날짜를 한 줄로 표시한다.
private final class DayChip: UIControl {
    init(date: String, selected: Bool, palette: FlowPalette) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let accent = UIColor(hex: 0x3049D8)
        backgroundColor = selected ? accent : palette.option
        layer.cornerRadius = 12
        layer.borderWidth = 1
        layer.borderColor = (selected ? accent : palette.line).cgColor
        let foreground: UIColor = selected ? .white : palette.ink

        let dateLabel = UILabel()
        dateLabel.text = date
        dateLabel.font = .systemFont(ofSize: 10, weight: .heavy)
        dateLabel.textColor = foreground
        dateLabel.textAlignment = .center
        dateLabel.adjustsFontSizeToFitWidth = true
        dateLabel.minimumScaleFactor = 0.7
        dateLabel.numberOfLines = 1
        dateLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dateLabel)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 50),
            dateLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            dateLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            dateLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
