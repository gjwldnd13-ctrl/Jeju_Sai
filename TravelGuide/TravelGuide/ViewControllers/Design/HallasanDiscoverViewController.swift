import UIKit

/// 공통 발견 목록에 한라산 편집 코스를 전달하고, 목록의 복귀 대상도 함께 구성한다.
final class HallaLocalDiscoverySegue: UIStoryboardSegue {
    override func perform() {
        guard let list = destination as? DiscoverListViewController else { return }
        let editor = UIStoryboard(name: "Hallasan", bundle: nil)
            .instantiateViewController(withIdentifier: "hallaCourse") as! HallasanCourseViewController
        list.editingHalla = editor
        if let navigation = source.navigationController {
            navigation.setViewControllers(navigation.viewControllers + [editor, list], animated: true)
        } else {
            let navigation = UINavigationController()
            navigation.setViewControllers([editor, list], animated: false)
            source.present(navigation, animated: true)
        }
    }
}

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
        set {
            if newValue != startHour { pickedCourseID = nil }
            UserDefaults.standard.set(newValue, forKey: startKey)
        }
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

    static func select(_ course: HallaCourse, recommendedID: String?) {
        goal = course.goal
        pickedCourseID = course.id == recommendedID ? nil : course.id
    }

    /// 직접 고른 코스 ID. 없으면 추천 코스를 쓴다.
    static var pickedCourseID: String? {
        get { UserDefaults.standard.string(forKey: courseKey) }
        set { UserDefaults.standard.set(newValue, forKey: courseKey) }
    }
}

/// 정보 화면과 통합 편집기가 같은 추천 조건과 예약·시설 UI를 사용한다.
class HallaPlanningViewController: ImmersiveFlowViewController {
    let data: HallaDataSource = CatalogHallaData()
    var planner: HallaPlanner
    private var dayOffset = 0
    private var dayPage = 0
    private var facilityFilter = HallaFacility.Kind.stay
    private let reservationURL = URL(string: "https://visithalla.jeju.go.kr")

    required init?(coder: NSCoder) {
        planner = HallaPlanner(data: CatalogHallaData(), goal: HallaSelection.goal, startHour: HallaSelection.startHour)
        super.init(coder: coder)
    }

    // MARK: 선택 변경

    func setGoal(_ goal: HallaGoal) {
        planner.goal = goal
        HallaSelection.goal = goal
        HallaSelection.pickedCourseID = nil
        reloadSheet()
    }

    func setStart(_ hour: Int) {
        planner.startHour = hour
        HallaSelection.startHour = hour
        reloadSheet()
    }

    // MARK: 목표와 출발 시각

    func conditionBox() -> UIView {
        let box = HallaDesign.view("hallaConditionCard")
        let goals = HallaGoal.allCases
        HallaDesign.choices(in: box, firstTag: 211, titles: goals.map(\.title),
                            selected: goals.firstIndex(of: planner.goal) ?? 0) { [weak self] index in
            self?.setGoal(goals[index])
        }
        configureStarts(in: box)
        return box
    }

    private func configureStarts(in view: UIView) {
        let hours = HallaPlanner.startHours
        HallaDesign.choices(in: view, firstTag: 221,
                            titles: hours.map { String(format: "%02d:00", $0) },
                            selected: hours.firstIndex(of: planner.startHour) ?? -1) { [weak self] index in
            self?.setStart(hours[index])
        }
    }

    // MARK: 코스 카드

    func planCard(_ course: HallaCourse) -> HallaDesignCard {
        let box = HallaDesign.view("hallaPlanCard") as! HallaDesignCard
        box.style = .route
        HallaDesign.image(box, 112, named: course.art)
        HallaDesign.label(box, 111, course.name, color: .white)
        HallaDesign.label(box, 113, course.routeLabels.joined(separator: " → "),
                          color: UIColor.white.withAlphaComponent(0.88))
        HallaDesign.facts(in: box, course: course, onHero: true)
        return box
    }

    /// 시안의 `hl-warn`. 연한 주황 바탕에 "한라산 탐방 예약시스템"만 밑줄 링크로 보인다. 상자 어디를 눌러도 열린다.
    func weatherNotice() -> UIView {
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

    func reservationBlock(_ course: HallaCourse) -> UIView {
        var views: [UIView] = [blockTitle("등반 예약")]
        if let reservation = course.place.reservationPolicy {
            views.append(daySelector())
            views.append(note("예약 조회 날짜 \(dayLabel(dayOffset)) · 추천 기준일 \(dayLabel(0))\n예약 구간 \(reservation.requiredSection)"))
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
            views.append(note("등록된 예약 정보가 없어요. 공식 안내에서 예약 여부와 입산 마감을 확인해 주세요."))
        }
        return block(views)
    }

    private func officialURL(_ address: String?) -> URL? {
        guard let address, let url = URL(string: address),
              url.scheme == "https", url.host == "visithalla.jeju.go.kr" else { return nil }
        return url
    }

    func dayLabel(_ offset: Int) -> String {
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

    func parkingBlock(_ course: HallaCourse) -> UIView {
        var views: [UIView] = [blockTitle("주차장 정보")]
        let lots = data.parking(for: course)
        if lots.isEmpty {
            views.append(note("주차장 정보는 공식 안내에서 확인해 주세요."))
        }
        for lot in lots {
            let row = HallaDesign.view("hallaParkingRow") as! HallaDesignCard
            row.style = .option
            let isAlternative = course.access.parkingPlaceId.map { $0 != lot.id } ?? false
            HallaDesign.label(row, 111, isAlternative ? "대체 · \(lot.name)" : lot.name)
            HallaDesign.label(row, 113, lot.address, color: palette.muted)
            HallaDesign.label(row, 114, lot.parkingCapacity.map { "총 \($0.formatted())면" } ?? "면수 공식 안내 확인", color: palette.muted)
            HallaDesign.label(row, 115, parkingFeeText(lot.parkingFee), color: palette.muted)
            HallaDesign.label(row, 116, isAlternative ? lot.openingHours.note : nil, color: palette.muted)
            views.append(row)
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

    func facilityBlock(_ course: HallaCourse) -> UIView {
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

    // 저장 일정 편집기는 원본과 분리한 장소 목록을 사용한다.
    var beforeIDs: [String] {
        get { HallaSelection.before }
        set { HallaSelection.before = newValue }
    }
    var afterIDs: [String] {
        get { HallaSelection.after }
        set { HallaSelection.after = newValue }
    }

    func position(of key: String) -> FacilityDetail.Position? {
        if beforeIDs.contains(key) { return .before }
        if afterIDs.contains(key) { return .after }
        return nil
    }

    private func facilityRow(_ item: HallaFacility, key: String, course: HallaCourse) -> UIView {
        let added = position(of: key)
        let row = HallaDesign.view("hallaFacilityRow") as! HallaDesignCard
        row.style = .option
        row.subviews.forEach { $0.isUserInteractionEnabled = false }
        HallaDesign.label(row, 111, item.place.name)
        HallaDesign.label(row, 113, "\(item.type) · \(item.distanceLabel)\n\(item.place.address)", color: palette.muted)
        HallaDesign.label(row, 114, added.map { $0 == .before ? "산행 전 코스에 추가됨" : "하산 후 코스에 추가됨" }, color: palette.accent)
        (row.viewWithTag(115) as? UIImageView)?.tintColor = palette.muted
        PlacePhoto.show(item.place, in: row.viewWithTag(112) as! UIImageView)
        row.accessibilityLabel = "\(item.place.name), \(item.type), \(item.distanceLabel)"
        row.isAccessibilityElement = true
        row.accessibilityTraits = .button
        row.addAction(UIAction { [weak self] _ in self?.showFacility(item, key: key, course: course) }, for: .touchUpInside)
        return row
    }

    func setPosition(_ choice: FacilityDetail.Position?, for key: String) {
        beforeIDs.removeAll { $0 == key }
        afterIDs.removeAll { $0 == key }
        let message: String
        switch choice {
        case .before?:
            beforeIDs.append(key)
            message = "산행 전 코스에 추가했어요."
        case .after?:
            afterIDs.append(key)
            message = "하산 후 코스에 추가했어요."
        case nil:
            message = "코스에서 뺐어요."
        }
        visitsChanged()
        showToast(message, bottomOffset: 200)
    }

    func visitsChanged() { reloadSheet() }

    private func showFacility(_ item: HallaFacility, key: String, course: HallaCourse) {
        let facility = FacilityDetail(course: course, item: item,
                                      current: position(of: key)) { [weak self] choice in
            self?.setPosition(choice, for: key)
        }
        let controller = HallaPlaceDetailViewController.make(facility: facility)
        present(controller, animated: true)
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

    func note(_ text: String) -> UIView {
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

/// 한라산 정보 화면(`hdiscover`). 목표와 출발 시각으로 코스를 추천하고, 예약·주차·주변 시설을 보여 준다.
final class HallasanDiscoverViewController: HallaPlanningViewController {
    private enum Segue {
        static let discover = "HAL-VC-001-button-1-segue"
        static let detail = "HAL-VC-001-button-2-segue"
        static let course = "HAL-VC-001-button-3-segue"
    }

    @IBOutlet private weak var nameLabel: UILabel!
    @IBOutlet private weak var minutesLabel: UILabel!
    @IBOutlet private weak var photoInfo: UIStackView!

    override var palette: FlowPalette { .hallasan }
    override var showsSheetTabBar: Bool { false }
    override var trailingButtonSpec: (symbol: String, label: String)? { nil }
    override var primaryTitle: String { "한라산 맞춤 코스 보기" }

    private var course: HallaCourse? {
        if let picked = HallaSelection.pickedCourseID.flatMap(planner.course),
           picked.goal == planner.goal, planner.entry(for: picked).ok { return picked }
        return planner.recommended()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (screen: HallasanDiscoverViewController, _) in
            screen.reloadSheet()
        }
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
        HallaDesign.configureRecommendations(&planner)
        super.reloadSheet()
        HallaDesign.applyFooter(to: sheet)
        let currentCourse = course
        sheet.footerButton.isEnabled = currentCourse != nil
        trailingButton.isEnabled = currentCourse != nil
        eyebrowLabel?.text = "한라산 · 제주 중앙"
        titleLabel.text = "구름 위로 오르는 한라산"
        backgroundImageView.image = UIImage(named: "ArtFalls")
        guard let current = currentCourse else {
            nameLabel.text = "대표 추천 코스 없음"
            minutesLabel.text = "출발 시각이나 목표를 바꿔 비교해 보세요."
            trailingButton.accessibilityValue = nil
            return
        }
        nameLabel.text = current.name
        minutesLabel.text = current.durationSummary
        trailingButton.accessibilityValue = current.name
        eyebrowLabel?.text = "한라산 · 제주 중앙"
        titleLabel.text = "구름 위로 오르는 한라산"
        backgroundImageView.image = UIImage(named: "ArtFalls")
        backgroundImageView.accessibilityLabel = "한라산 계곡 테마 예시 이미지"
    }

    override func primaryTapped() {
        guard course != nil else { return }
        go(Segue.course)
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        let destination = (segue.destination as? UINavigationController)?.topViewController ?? segue.destination
        if segue.identifier == Segue.detail, let detail = destination as? HallaPlaceDetailViewController {
            detail.entry = sender as? Place ?? JejuSample.selectedPlace
            detail.onCourseChanged = { [weak self] in self?.reloadSheet() }
        }
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        photoInfo.alpha = expanded ? 0 : 1
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        let title = JejuUI.label("한라산, 어디로 오를까요?", size: 26, weight: .heavy, color: palette.ink, lines: 0)
        let recommended = planner.recommended()
        var views: [UIView] = [title, conditionBox()]
        if let current = course {
            views.append(sectionTitle("오늘의 한라산 코스", hint: recommended?.id == current.id ? "추천" : "선택됨"))
            views.append(planCard(current))
            views.append(HallaDesign.entryDetails(planner, course: current))
        } else {
            views.append(note("시간 조건을 검증하고 마감 여유가 1시간을 넘는 대표 추천 코스가 없어요. 목표나 출발 시각을 바꿔 보세요."))
        }
        let alternatives = planner.candidates()
        if !alternatives.isEmpty {
            views.append(sectionTitle("함께 비교할 코스"))
            views.append(contentsOf: alternatives.map { candidate in
                HallaDesign.courseCard(candidate.course, planner: planner, selectedID: course?.id) { [weak self] in
                    guard let self else { return }
                    let preview = HallaCoursePreviewViewController(course: candidate.course, planner: self.planner, palette: self.palette,
                                                                  isChosen: self.course?.id == candidate.course.id, isSelectable: self.planner.entry(for: candidate.course).ok) { [weak self] in
                        guard let self else { return }
                        HallaSelection.select(candidate.course, recommendedID: self.planner.recommended()?.id)
                        self.reloadSheet()
                        self.sheet.scrollView.setContentOffset(.zero, animated: true)
                    }
                    self.present(preview, animated: true)
                }
            })
        }
        views.append(weatherNotice())
        if let current = course {
            views.append(reservationBlock(current))
            views.append(parkingBlock(current))
            views.append(facilityBlock(current))
        }
        views.append(localDiscover())
        return views
    }

    // MARK: 로컬 발견

    private func localDiscover() -> UIView {
        let heading = sectionTitle("내 취향의 로컬 발견", linkTitle: "더 보기", link: { [weak self] in self?.go(Segue.discover) })
        if let button = (heading as? UIStackView)?.arrangedSubviews.compactMap({ $0 as? UIButton }).first {
            var config = button.configuration
            config?.image = UIImage(systemName: "chevron.right",
                                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
            config?.imagePlacement = .trailing
            config?.imagePadding = 4
            button.configuration = config
        }
        return JejuUI.stack(.vertical, spacing: 10, [
            heading,
            localDiscoveryCards(detailSegue: Segue.detail),
        ])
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
