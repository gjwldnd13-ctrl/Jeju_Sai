import UIKit
import MapKit

/// 한라산 코스 화면(`hcourse`). 고른 코스의 지도와 일정을 보여 주고, 출발 시각과 코스를 바꿀 수 있다.
final class HallasanCourseViewController: HallaPlanningViewController {
    private var showsConditions = false
    private var showsAlternatives = false
    private var showsFacilities = false
    private var showsReservation = false
    private var showsEntryDetails = false
    private var showsMap = false
    private var addingBefore: Bool?
    private var pendingVisitID: String?
    private var sourceIndex = 0
    private var savedLimit = 5
    private var nearby: (course: String, revision: UUID, items: [HallaFacility])?
    private let directions = CourseDirections()
    private let entranceDirections = CourseDirections()
    private var entranceKey: [Double]?
    private var trailGeometry: HallaTrailGeometry?
    private var trailTask: Task<Void, Never>?
    private var trailLoadKey: String?

    private var transferTransport: String {
        let selected = OnboardingStore.transport == "대중교통" ? "버스" : OnboardingStore.transport
        return JejuSample.transports.contains(selected) ? selected : "자동차"
    }

    @IBOutlet private weak var creditLabel: UILabel!
    @IBOutlet private weak var backgroundMap: HallaCourseMapView!
    @IBOutlet private weak var recenterButton: UIButton!

    override var palette: FlowPalette { .hallasan }
    override var showsSheetTabBar: Bool { false }
    private var modified: Bool {
        guard let original, let savedCourse else { return false }
        return original.halla != savedCourse.halla ||
            (original.departureMinutes ?? original.halla.map { $0.startHour * 60 }) != savedCourse.departureMinutes
    }

    private var saveAction: SavedCourses.Action { .init(saved: isSaved, modified: modified) }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("arrow.clockwise", "다른 추천 장소 보기") }
    override var primaryTitle: String { course == nil ? "탐방로 정보 확인" : saveAction.title }
    override var primarySymbol: String? { saveAction.symbol }

    private var original: SavedCourse?
    private var editorExpanded: Bool? = true
    private var picked: String?
    private var localBefore: [String] = []
    private var localAfter: [String] = []
    override var beforeIDs: [String] {
        get { original == nil ? HallaSelection.before : localBefore }
        set { if original == nil { HallaSelection.before = newValue } else { localBefore = newValue } }
    }
    override var afterIDs: [String] {
        get { original == nil ? HallaSelection.after : localAfter }
        set { if original == nil { HallaSelection.after = newValue } else { localAfter = newValue } }
    }

    // 출발 시각을 그대로 두고 저장된 경로부터 보여 준다.
    func startWithMap() { editorExpanded = false }

    func restore(_ saved: SavedCourse, departing: Bool) {
        guard let halla = saved.halla else { return }
        original = saved
        picked = halla.courseID
        localBefore = halla.before
        localAfter = halla.after
        let start = departing ? SavedCourse.currentMinute : (saved.departureMinutes ?? halla.startHour * 60)
        planner.startHour = start / 60
        planner.startMinute = start % 60
        if let course = planner.course(halla.courseID) { planner.goal = course.goal }
        editorExpanded = !departing
    }

    /// 바텀 시트 위로 안내가 보이도록 아래에서 띄우는 거리.
    private static let toastOffset: CGFloat = 200

    /// 추가한 장소를 끌어 옮길 때 쓴다. 일정 행(출발 전 장소, 산행 단계, 하산 후 장소)을 위에서부터 센 순서로 다룬다.
    private lazy var stopReorder = CourseStopReorder(sheet: sheet) { [weak self] origin, destination in
        self?.moveExtra(origin: origin, destination: destination)
    }

    private enum ScheduleItem {
        case extra(String)
        case stage
    }

    private var course: HallaCourse? {
        if original != nil { return picked.flatMap(planner.course) ?? planner.recommended() }
        if let picked = HallaSelection.pickedCourseID.flatMap(planner.course),
           picked.goal == planner.goal, planner.entry(for: picked).ok { return picked }
        return planner.recommended()
    }

    /// 지금 보고 있는 코스를 저장 목록에 넣을 때 쓰는 값. 코스, 출발 시각, 추가한 장소가 같으면 같은 코스로 본다.
    private var savedCourse: SavedCourse? {
        guard let course else { return nil }
        return SavedCourse(key: original?.key ?? UUID().uuidString, title: original?.title ?? course.name,
                    mode: "hallasan", transport: "도보", ids: [],
                    halla: HallaSaved(courseID: course.id, startHour: planner.startHour, before: beforeIDs, after: afterIDs),
                    savedAt: original?.savedAt, savedArea: original?.savedArea,
                    departureMinutes: planner.startHour * 60 + planner.startMinute)
    }

    private var isSaved: Bool {
        guard let savedCourse else { return false }
        return original != nil || SavedCourses.match(savedCourse) != nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (screen: HallasanCourseViewController, _) in
            screen.reloadSheet()
        }
        creditLabel.numberOfLines = 0
        recenterButton.accessibilityLabel = "지도 중심으로"
        recenterButton.addAction(UIAction { [weak self] _ in self?.backgroundMap.recenterOnPlaces() }, for: .touchUpInside)
        refresh()
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated),
                                               name: PlaceCatalog.didChange, object: nil)
    }

    @objc private func catalogUpdated() { refresh() }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if original == nil {
            planner.goal = HallaSelection.goal
            planner.startHour = HallaSelection.startHour
        }
        refresh()
        if let editorExpanded {
            setSheetExpanded(editorExpanded, animated: false)
            self.editorExpanded = nil
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let id = pendingVisitID {
            pendingVisitID = nil
            scrollToSection("extra-" + id)
        }
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        if !expanded { stopReorder.cancel() }
        recenterButton.alpha = expanded ? 0 : 1
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopReorder.cancel()
        directions.cancel()
        clearEntranceDirections()
        if trailTask != nil {
            trailTask?.cancel()
            trailTask = nil
            trailLoadKey = nil
        }
    }

    override func reloadSheet() {
        stopReorder.cancel()
        HallaDesign.configureRecommendations(&planner)
        let scroll = sheet.scrollView!
        let offset = scroll.contentOffset.y
        let anchor = sheet.content.arrangedSubviews.first {
            $0.accessibilityIdentifier != nil && $0.convert($0.bounds, to: scroll).intersects(scroll.bounds)
        }
        let oldY = anchor?.convert(.zero, to: scroll).y
        super.reloadSheet()
        if addingBefore != nil, course != nil {
            sheet.setPrimary(title: "\(primaryTitle) · 추가 장소 \(extraIDs.count)곳", symbol: primarySymbol)
        }
        HallaDesign.applyFooter(to: sheet)
        guard offset > 0 else { return }
        view.layoutIfNeeded()
        var target = offset
        if let id = anchor?.accessibilityIdentifier, let oldY,
           let row = sheet.content.arrangedSubviews.first(where: { $0.accessibilityIdentifier == id }) {
            target += row.convert(.zero, to: scroll).y - oldY
        }
        scroll.contentOffset.y = max(0, min(target, scroll.contentSize.height - scroll.bounds.height))
    }

    private func toast(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        showToast(message, actionTitle: actionTitle, action: action, bottomOffset: Self.toastOffset)
    }

    override func visitsChanged() { refresh() }

    private func refresh() {
        guard isViewLoaded else { return }
        planner.date = Date()
        HallaDesign.configureRecommendations(&planner)
        titleLabel.text = course?.name ?? "한라산 탐방로"
        loadTrailGeometry(for: course)
        updateEntranceDirections()
        let points = course.map { mapPoints(for: $0) } ?? []
        directions.update(places: points.map(\.place), origin: nil, transport: transferTransport,
                          isDragging: { [weak self] in self?.stopReorder.isDragging == true }) { [weak self] in
            self?.updateMapDisplay()
            self?.reloadSheet()
        }
        updateMapDisplay()
        recenterButton.isEnabled = course != nil
        sheet.footerButton.isEnabled = course != nil
        trailingButton.isEnabled = course != nil
        reloadSheet()
    }

    private func updateMapDisplay() {
        creditLabel.text = course.map { mapCredit(for: $0) }
        backgroundMap.showPoints(course.map { mapPoints(for: $0) } ?? [], lines: directions.lines,
                                 trail: trailGeometry, entranceLines: displayedEntranceLines)
    }

    private var displayedEntranceLines: [MKPolyline] {
        guard entranceKey != nil, let course, let start = trailGeometry?.locations.first(where: { $0.kind == "lineStart" }) else { return [] }
        return HallaCourseMapView.connectedEntranceLines(entranceDirections.lines, from: start.coordinate,
                                                         to: course.place.coordinate)
    }

    private func loadTrailGeometry(for course: HallaCourse?) {
        let key = course.map { [$0.place.id, $0.place.trailGeometryURL ?? "", $0.place.trailGeometryStatus ?? ""].joined(separator: "|") }
        guard key != trailLoadKey else { return }
        trailTask?.cancel()
        trailTask = nil
        trailGeometry = nil
        trailLoadKey = key
        guard let place = course?.place, HallaTrailGeometry.permitsDisplay(for: place) else { return }
        trailTask = Task { [weak self] in
            let geometry = await HallaTrailGeometryStore.shared.geometry(for: place)
            guard !Task.isCancelled, let self, self.trailLoadKey == key else { return }
            self.trailGeometry = geometry
            self.trailTask = nil
            self.updateEntranceDirections()
            self.updateMapDisplay()
            self.reloadSheet()
        }
    }

    private func clearEntranceDirections() {
        entranceKey = nil
        entranceDirections.update(places: [], origin: nil, transport: "도보", isDragging: { false }, completed: {})
    }

    /// 개요 선형은 길찾기에 쓰지 않는다. 입구와 이동 기준점 사이의 실제 접근 경로만 별도로 조회한다.
    private func updateEntranceDirections() {
        guard let course, mapPoints(for: course).count > 1,
              let start = trailGeometry?.locations.first(where: { $0.kind == "lineStart" }),
              course.place.distance(from: CLLocation(latitude: start.latitude, longitude: start.longitude)) > 20 else {
            clearEntranceDirections()
            return
        }
        let key = [start.latitude, start.longitude, course.place.latitude, course.place.longitude]
        guard entranceKey != key else { return }
        entranceKey = key
        let origin = SavedCourse.Origin(latitude: start.latitude, longitude: start.longitude)
        entranceDirections.update(places: [course.place], origin: origin, transport: "도보",
                                  isDragging: { [weak self] in self?.stopReorder.isDragging == true }) { [weak self] in
            self?.updateMapDisplay()
            self?.reloadSheet()
        }
    }

    override func trailingTapped() {
        guard course != nil else { return }
        refreshRecommendations()
    }

    override func primaryTapped() {
        guard let savedCourse else { return }
        switch saveAction {
        case .save:
            SavedCourses.save(savedCourse, from: self) { [weak self] in
                self?.refresh()
                UIAccessibility.post(notification: .announcement, argument: "코스를 저장했어요. 저장한 코스 보기")
            }
        case .viewCourses:
            go("HAL-VC-002-saved-segue")
        case .update:
            SavedCourses.save(savedCourse, from: self) { [weak self] in self?.goBack() }
        }
    }

    override func setGoal(_ goal: HallaGoal) {
        guard planner.goal != goal else { return }
        planner.goal = goal
        if original == nil {
            HallaSelection.goal = goal
            HallaSelection.pickedCourseID = nil
        } else {
            picked = nil
        }
        addingBefore = nil
        refresh()
    }

    override func setStart(_ hour: Int) {
        addingBefore = nil
        planner.startHour = hour
        planner.startMinute = 0
        if original == nil {
            HallaSelection.startHour = hour
        } else if let current = picked.flatMap(planner.course), !planner.entry(for: current).ok {
            picked = nil
        }
        refresh()
    }

    private func choose(_ course: HallaCourse) {
        addingBefore = nil
        showsAlternatives = false
        if original == nil {
            planner.goal = course.goal
            HallaSelection.select(course, recommendedID: planner.recommended()?.id)
        } else {
            picked = course.id
            planner.goal = course.goal
        }
        refresh()
        sheet.scrollView.setContentOffset(.zero, animated: false)
    }

    // MARK: 시트 내용

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        if let list = segue.destination as? DiscoverListViewController {
            list.editingHalla = self
            list.addBeforeHike = sender as? Bool
        }
        if let detail = segue.destination as? HallaPlaceDetailViewController {
            if let visit = sender as? (place: Place, before: Bool) {
                detail.entry = visit.place
                detail.preferredPosition = visit.before ? .before : .after
            } else {
                detail.entry = sender as? Place
                if sourceIndex == 1, let addingBefore {
                    detail.preferredPosition = addingBefore ? .before : .after
                }
            }
            detail.editor = self
        }
    }

    private func planningHeader(_ current: HallaCourse?) -> [UIView] {
        let title = sectionTitle("한라산 등반", linkTitle: current == nil ? nil : (showsConditions ? "조건 접기" : "조건 변경")) { [weak self] in
            self?.showsConditions.toggle()
            self?.reloadSheet()
        }
        var rows = [title, note("\(planner.goal.title) · \(HallaPlanner.clock(planner.startHour * 60 + planner.startMinute)) 출발 · \(dayLabel(0)) 기준")]
        if showsConditions || current == nil { rows.append(conditionBox()) }
        guard let current else {
            rows += [sectionTitle("대표 추천 코스 없음"), note("목표나 출발 시각을 바꿔 보세요. 마감 여유가 확인되지 않은 코스는 추천하지 않아요."), weatherNotice()]
            rows += data.courses.map { courseCard($0, isCurrent: false) }
            return rows
        }
        let recommended = planner.recommended()?.id == current.id
        let heading = sectionTitle("오늘의 맞춤 코스", linkTitle: showsMap ? "지도 접기" : "지도 미리보기") { [weak self] in
            guard let self else { return }
            showsMap.toggle()
            showsAlternatives = false
            reloadSheet()
            if showsMap { scrollToSection("halla-map") }
        }
        heading.accessibilityIdentifier = "halla-map"
        rows.append(heading)
        if showsMap {
            rows.append(embeddedMap(current))
            rows.append(sectionTitle("탐방 경로", linkTitle: "전체 지도 보기 ›") { [weak self] in
                self?.setSheetExpanded(false, animated: true)
            })
        }
        let card = planCard(current)
        card.subviews.forEach { $0.isUserInteractionEnabled = false }
        card.isAccessibilityElement = true
        card.accessibilityTraits = .button
        card.accessibilityLabel = "\(current.name), \(current.durationSummary), \(current.requiresReservation ? "예약 필수" : "예약 불필요"), 상세 보기"
        HallaDesign.label(card, 111, current.name + (recommended ? "  · 추천 ›" : "  ›"), color: .white)
        card.addAction(UIAction { [weak self] _ in self?.preview(current) }, for: .touchUpInside)
        rows.append(card)
        rows.append(HallaDesign.entryDetails(planner, course: current, expanded: showsEntryDetails) { [weak self] in
            self?.showsEntryDetails = $0
        })
        rows.append(weatherNotice())
        if current.requiresReservation {
            rows.append(sectionTitle("탐방 예약 필요", linkTitle: showsReservation ? "접기" : "예약 안내") { [weak self] in
                self?.showsReservation.toggle()
                self?.reloadSheet()
            })
            if showsReservation { rows.append(reservationBlock(current)) }
        }

        let schedule = sectionTitle("나의 산행 일정", linkTitle: showsAlternatives ? "비교 접기" : "다른 코스 비교") { [weak self] in
            guard let self else { return }
            showsAlternatives.toggle()
            showsMap = false
            reloadSheet()
            scrollToSection("halla-actions")
        }
        schedule.accessibilityIdentifier = "halla-actions"
        rows.append(schedule)
        if showsAlternatives {
            rows += data.courses.filter { $0.id != current.id }.map { courseCard($0, isCurrent: false) }
        }
        let links = HallaDesign.view("hallaScheduleLinks")
        let jump = links.viewWithTag(185) as! UISegmentedControl
        jump.accessibilityLabel = "산행 일정 바로가기"
        jump.addAction(UIAction { [weak self, weak jump] _ in
            guard let self, let index = jump?.selectedSegmentIndex else { return }
            switch index {
            case 0: scrollToSection(beforeIDs.first.map { "extra-" + $0 } ?? "산행 전")
            case 1:
                if let first = planner.stages(for: current).first { scrollToSection("stage-" + first.name) }
            case 2: scrollToSection(afterIDs.first.map { "extra-" + $0 } ?? "하산 후")
            default: break
            }
        }, for: .valueChanged)
        rows.append(links)
        return rows
    }

    private func planningFooter(_ current: HallaCourse) -> [UIView] {
        let facilities = sectionTitle("주차 및 주변 시설", linkTitle: showsFacilities ? "접기" : "펼치기") { [weak self] in
            self?.showsFacilities.toggle()
            self?.reloadSheet()
            if self?.showsFacilities == true { self?.scrollToSection("halla-facilities") }
        }
        facilities.accessibilityIdentifier = "halla-facilities"
        var rows = [facilities]
        if showsFacilities { rows += [parkingBlock(current), facilityBlock(current)] }
        // 저장 장소 탭에서는 선택한 산행 구간 안에만 발견 목록을 표시한다.
        if addingBefore == nil || sourceIndex != 1 { rows += discoveryRows(before: nil) }
        return rows
    }

    private func discoveryRows(before: Bool?) -> [UIView] {
        let title = sectionTitle("내 취향의 로컬 발견", linkTitle: "더 보기 ›") { [weak self] in
            self?.performSegue(withIdentifier: "halla-editor-more", sender: before)
        }
        let cards = localDiscoveryCards(detailSegue: "halla-editor-detail")
        cards.accessibilityIdentifier = "halla-discovery"
        return [title, cards]
    }

    override func buildSheetContent() -> [UIView] {
        guard let current = course else { return planningHeader(nil) }
        var views = planningHeader(current)
        if let original {
            views.insert(JejuUI.label(original.displayTitle, size: 15, weight: .bold, color: palette.ink, lines: 2), at: 0)
        }
        let before = beforeIDs.filter { HallaExtras.resolve($0) != nil }
        let after = afterIDs.filter { HallaExtras.resolve($0) != nil }
        if !before.isEmpty || !after.isEmpty {
            views.append(JejuUI.label("산행 코스는 고정이에요. 추가한 장소의 순서 변경 아이콘을 끌어 산행 전이나 하산 후로 옮기거나 뺄 수 있어요.",
                                      size: 12, color: palette.muted, lines: 0))
        }
        views.append(contentsOf: before.enumerated().map { extraRow(id: $0.element, number: $0.offset + 1, isBefore: true) })
        views += visitRows(before: true, course: current)
        let stages = planner.stages(for: current)
        views.append(contentsOf: stages.enumerated().map { stageRow(number: before.count + $0.offset + 1, stage: $0.element) })
        views.append(contentsOf: after.enumerated().map {
            extraRow(id: $0.element, number: before.count + stages.count + $0.offset + 1, isBefore: false)
        })
        views += visitRows(before: false, course: current)
        views += planningFooter(current)
        return views
    }

    // MARK: 산행 전후 장소 추가

    private func visitRows(before: Bool, course: HallaCourse) -> [UIView] {
        let label = before ? "산행 전" : "하산 후"
        let open = addingBefore == before
        let box = HallaDesign.view("hallaAddStop")
        let button = box.viewWithTag(184) as! DashedButton
        button.dashColor = palette.muted
        button.configuration?.baseForegroundColor = palette.ink
        button.configuration?.title = open ? "\(label) 장소 추가 접기" : "＋ \(label) 장소 추가"
        button.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            addingBefore = open ? nil : before
            sourceIndex = 0
            savedLimit = 5
            reloadSheet()
            if !open { scrollToSection(label) }
        }, for: .touchUpInside)
        box.accessibilityIdentifier = label
        guard open else { return [box] }

        let picker = HallaDesign.view("hallaCandidateSource")
        let source = picker.viewWithTag(183) as! UISegmentedControl
        source.setTitle("내 저장 장소에서 추가", forSegmentAt: 1)
        source.apportionsSegmentWidthsByContent = true
        source.selectedSegmentIndex = sourceIndex
        source.selectedSegmentTintColor = palette.cta
        source.setTitleTextAttributes([.foregroundColor: palette.ctaText], for: .selected)
        source.addAction(UIAction { [weak self, weak source] _ in
            guard let self, let source else { return }
            sourceIndex = source.selectedSegmentIndex
            reloadSheet()
        }, for: .valueChanged)
        var rows = [box, picker]
        let catalog = PlaceCatalog.shared
        var seen = Set(extraIDs + [course.place.id])
        let saved = FavoritePlaces.ids.compactMap { catalog.byID[$0] }.filter { !seen.contains($0.id) }
        func appendPlace(_ place: Place, _ reason: String) {
            guard seen.insert(place.id).inserted else { return }
            let row = HallaDesign.view("hallaFacilityRow") as! HallaDesignCard
            row.style = .option
            row.subviews.forEach { $0.isUserInteractionEnabled = false }
            HallaDesign.label(row, 111, place.name)
            HallaDesign.label(row, 113, reason, color: palette.muted)
            HallaDesign.label(row, 114, nil)
            PlacePhoto.show(place, in: row.viewWithTag(112) as! UIImageView)
            row.isAccessibilityElement = true
            row.accessibilityLabel = "\(place.name) 상세 보기, \(reason)"
            row.accessibilityTraits = .button
            row.addAction(UIAction { [weak self] _ in
                self?.performSegue(withIdentifier: "halla-editor-detail", sender: (place: place, before: before))
            }, for: .touchUpInside)
            let plus = JejuUI.circleButton(symbol: "plus", label: "\(place.name) \(label)에 추가")
            plus.configuration?.baseBackgroundColor = palette.cta
            plus.configuration?.baseForegroundColor = palette.ctaText
            plus.addAction(UIAction { [weak self] _ in
                self?.addVisit(place.id, before: before, courseID: course.id)
            }, for: .touchUpInside)
            let stack = JejuUI.stack(.horizontal, spacing: 8, [row, plus])
            stack.alignment = .center
            stack.accessibilityIdentifier = "visit-" + place.id
            rows.append(stack)
        }

        if sourceIndex == 1 {
            if saved.isEmpty { rows.append(note("추가할 저장 장소가 없어요. 아래에서 장소를 찾아보세요.")) }
            for place in saved.prefix(savedLimit) { appendPlace(place, place.categoryName) }
            if saved.count > savedLimit {
                let more = UIButton(type: .system)
                more.setTitle("저장한 장소 더 보기", for: .normal)
                more.addAction(UIAction { [weak self] _ in
                    self?.savedLimit += 5
                    self?.reloadSheet()
                }, for: .touchUpInside)
                rows.append(more)
            }
            rows += discoveryRows(before: before)
        } else {
            if nearby?.course != course.id || nearby?.revision != catalog.revision {
                let items = HallaFacility.Kind.allCases.flatMap { data.facilities($0, near: course) }
                nearby = (course.id, catalog.revision, items.sorted { $0.distance < $1.distance })
            }
            let available = (nearby?.items ?? []).filter { !seen.contains($0.place.id) }
            if sourceIndex == 2 {
                for item in available { appendPlace(item.place, "\(item.type) · 입구에서 \(item.distanceLabel)") }
            } else {
                let kinds: [HallaFacility.Kind] = before ? [.store, .food] : [.food, .cafe, .stay]
                // 같은 종류 안에서는 입구에서 가까운 순서를 유지하고 종류별로 한 곳씩 섞는다.
                var unique = Set<String>()
                let groups = kinds.map { kind in
                    available.filter { $0.kind == kind && unique.insert($0.place.id).inserted }
                }
                let preferences = TravelPreference.selected
                var ranked = [HallaFacility]()
                for index in 0..<(groups.map(\.count).max() ?? 0) {
                    let round = groups.compactMap { $0.indices.contains(index) ? $0[index] : nil }
                    let places = TravelPreference.ranked(round.map(\.place), by: preferences)
                    ranked += places.compactMap { place in round.first { $0.place.id == place.id } }
                }
                if !ranked.isEmpty {
                    let offset = ranked.count > 3 ? (recommendationPage * 3) % ranked.count : 0
                    for item in (ranked.dropFirst(offset) + ranked.prefix(offset)).prefix(3) {
                        let match = preferences.contains { $0.matches(item.place) } ? " · 취향 일치" : ""
                        appendPlace(item.place, "\(item.type)\(match) · 입구에서 \(item.distanceLabel)")
                    }
                }
                let quick = saved.filter { !seen.contains($0.id) }.prefix(3)
                if !quick.isEmpty {
                    rows.append(sectionTitle("저장 장소 바로 추가", linkTitle: "전체 보기 ›") { [weak self] in
                        self?.sourceIndex = 1
                        self?.reloadSheet()
                        self?.scrollToSection(label)
                    })
                }
                for place in quick { appendPlace(place, place.categoryName) }
            }
        }
        if rows.count == 2 { rows.append(note("추가할 장소가 없어요. 다른 목록을 선택해 보세요.")) }
        return rows
    }

    private func addVisit(_ id: String, before: Bool, courseID: String) {
        guard addingBefore == before, course?.id == courseID,
              !extraIDs.contains(id), let entry = HallaExtras.resolve(id) else { return }
        if before { beforeIDs.append(id) } else { afterIDs.append(id) }
        let expectedBefore = beforeIDs
        let expectedAfter = afterIDs
        refresh()
        scrollToSection("extra-" + id)
        let label = before ? "산행 전" : "하산 후"
        toast("\(label)에 \(entry.title) 추가", actionTitle: "되돌리기") { [weak self] in
            guard let self, course?.id == courseID, beforeIDs == expectedBefore, afterIDs == expectedAfter else { return }
            if before { beforeIDs.removeLast() } else { afterIDs.removeLast() }
            refresh()
            scrollToSection(label)
        }
    }

    private func scrollToSection(_ id: String) {
        view.layoutIfNeeded()
        guard let row = sheet.content.arrangedSubviews.first(where: { $0.accessibilityIdentifier == id }) else { return }
        let scroll = sheet.scrollView!
        let y = min(row.convert(.zero, to: scroll).y, scroll.contentSize.height - scroll.bounds.height)
        scroll.setContentOffset(CGPoint(x: 0, y: max(0, y)), animated: false)
    }

    private func embeddedMap(_ course: HallaCourse) -> UIView {
        let box = HallaDesign.view("hallaEmbeddedMap")
        let map = box.viewWithTag(151) as! HallaCourseMapView
        map.showPoints(mapPoints(for: course), lines: directions.lines, trail: trailGeometry,
                       entranceLines: displayedEntranceLines)
        HallaDesign.label(box, 152, mapCredit(for: course), color: UIColor(hex: 0x231F2B))
        let reset = box.viewWithTag(153) as! UIButton
        reset.accessibilityLabel = "지도 중심으로"
        reset.addAction(UIAction { [weak map] _ in map?.recenterOnPlaces() }, for: .touchUpInside)
        return box
    }

    private func mapPoints(for course: HallaCourse) -> [HallaCourseMapView.Point] {
        let before = beforeIDs.filter { HallaExtras.resolve($0) != nil }
        let after = afterIDs.filter { HallaExtras.resolve($0) != nil }
        let places = PlaceCatalog.shared.byID
        var points = before.enumerated().compactMap { index, id in
            places[id].map { HallaCourseMapView.Point(place: $0, number: index + 1, role: .before) }
        }
        points.append(.init(place: course.place, number: before.count + 1, role: .trail))
        let offset = before.count + planner.stages(for: course).count
        points += after.enumerated().compactMap { index, id in
            places[id].map { HallaCourseMapView.Point(place: $0, number: offset + index + 1, role: .after) }
        }
        return points
    }

    private func mapCredit(for course: HallaCourse) -> String {
        let credits = mapPoints(for: course).compactMap { $0.place.coordinateCredit }
        var sources: [String] = []
        if let trailGeometry {
            sources.append(trailGeometry.caption)
        }
        if mapPoints(for: course).count > 1, directions.usesODsay {
            sources.append("powered by www.ODsay.com")
        }
        return HallaMapCaption.join(sources + credits)
    }

    private func stageRow(number: Int, stage: HallaStage) -> UIView {
        let row = HallaDesign.view("hallaStageRow") as! CourseStopRow
        row.accessibilityIdentifier = "stage-" + stage.name
        HallaDesign.label(row, 141, "\(number)", color: UIColor(hex: 0x6D3617))
        let badge = row.viewWithTag(141) as! UILabel
        badge.textAlignment = .center
        badge.backgroundColor = UIColor(hex: 0xFFDFC6)
        HallaDesign.image(row, 112, named: stage.art)
        HallaDesign.label(row, 111, stage.name)
        HallaDesign.label(row, 113, stage.note, color: palette.muted)
        HallaDesign.label(row, 142, stage.difficultyText, color: UIColor(light: palette.accent, dark: UIColor(hex: 0xB4C6FF)))
        row.isAccessibilityElement = true
        row.accessibilityLabel = ["\(number)번 \(stage.name)", stage.note, stage.difficultyText].compactMap { $0 }.joined(separator: ", ")
        return row
    }

    private func extraRow(id: String, number: Int, isBefore: Bool) -> UIView {
        guard let entry = HallaExtras.resolve(id) else { return UIView() }
        let row = CourseStopRow()
        row.accessibilityIdentifier = "extra-" + id
        row.backgroundColor = palette.card
        row.layer.cornerRadius = 16
        row.layer.borderWidth = 1
        row.layer.borderColor = palette.line.cgColor

        let badge = JejuUI.label("\(number)", size: 14, weight: .heavy, color: palette.ink)
        badge.textAlignment = .center
        badge.backgroundColor = palette.option
        badge.layer.cornerRadius = 14
        badge.clipsToBounds = true

        let image = UIImageView(image: entry.image)
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        image.translatesAutoresizingMaskIntoConstraints = false

        let name = JejuUI.label(entry.title, size: 16, weight: .heavy, color: palette.ink, lines: 0)
        let note = JejuUI.label("\(entry.label) · \(isBefore ? "산행 전 방문" : "하산 후 방문")", size: 12, color: palette.muted, lines: 0)

        let remove = UIButton(type: .system)
        remove.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)), for: .normal)
        remove.tintColor = palette.ink
        remove.accessibilityLabel = "\(entry.title) 코스에서 빼기"
        remove.addAction(UIAction { [weak self] _ in
            if isBefore { self?.beforeIDs.removeAll { $0 == id } } else { self?.afterIDs.removeAll { $0 == id } }
            self?.refresh()
            self?.toast("코스에서 뺐어요.")
        }, for: .touchUpInside)

        let handle = reorderHandle(for: entry.title, id: id, index: number - 1, isBefore: isBefore)
        let content = JejuUI.stack(.horizontal, spacing: 6, [handle, badge, image, JejuUI.stack(.vertical, spacing: 3, [name, note]), remove])
        content.setCustomSpacing(0, after: handle)
        content.alignment = .center
        row.addSubview(content)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28),
            image.widthAnchor.constraint(equalToConstant: 64), image.heightAnchor.constraint(equalToConstant: 52),
            remove.widthAnchor.constraint(equalToConstant: 36), remove.heightAnchor.constraint(equalToConstant: 44),
            content.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            content.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -4),
        ])
        return row
    }

    /// 순서를 바꾸는 손잡이. 끌어서 옮기고, 손으로 끌기 어려우면 접근성 동작으로 산행 전·하산 후로 옮긴다.
    private func reorderHandle(for title: String, id: String, index: Int, isBefore: Bool) -> UIView {
        let handle = stopReorder.makeHandle(title: title, index: index, tint: palette.muted)
        handle.image = UIImage(systemName: "line.3.horizontal",
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))

        let stageCount = course.map { planner.stages(for: $0).count } ?? 0
        let beforeCount = beforeIDs.filter { HallaExtras.resolve($0) != nil }.count
        // 앞쪽 끝(첫 단계 바로 앞)과 뒤쪽 끝(마지막 단계 바로 뒤)으로 보낸다.
        let target = isBefore ? beforeCount + stageCount - 1 : beforeCount
        handle.accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: isBefore ? "하산 후로 이동" : "산행 전으로 이동") { [weak self] _ in
                self?.moveExtra(origin: index, destination: target) ?? false
            },
        ]
        return handle
    }

    /// 추가한 장소를 `origin`에서 빼서 `destination` 자리에 넣는다. 산행 단계 사이로 떨어지면 가까운 쪽(앞 또는 뒤)으로 붙인다.
    @discardableResult
    private func moveExtra(origin: Int, destination: Int) -> Bool {
        let before = beforeIDs.filter { HallaExtras.resolve($0) != nil }
        let after = afterIDs.filter { HallaExtras.resolve($0) != nil }
        let stageCount = course.map { planner.stages(for: $0).count } ?? 0
        var items: [ScheduleItem] = before.map { .extra($0) } + Array(repeating: .stage, count: stageCount) + after.map { .extra($0) }
        guard items.indices.contains(origin), items.indices.contains(destination), origin != destination,
              case .extra = items[origin] else { return false }
        let moved = items.remove(at: origin)
        items.insert(moved, at: destination)

        var nextBefore: [String] = [], nextAfter: [String] = []
        var stagesSeen = 0
        for item in items {
            switch item {
            case .stage:
                stagesSeen += 1
            case .extra(let id):
                if stagesSeen * 2 < stageCount { nextBefore.append(id) } else { nextAfter.append(id) }
            }
        }
        let changedSide = nextBefore.count != before.count
        beforeIDs = nextBefore
        afterIDs = nextAfter
        refresh()
        if changedSide { toast(nextBefore.count > before.count ? "산행 전으로 옮겼어요." : "하산 후로 옮겼어요.") }
        return true
    }

    /// 저장한 장소(좋아요)를 산행 전이나 하산 후에 넣는 버튼과 목록.
    var extraIDs: [String] { beforeIDs + afterIDs }

    func changeExtra(_ id: String, from presenter: UIViewController, before: Bool? = nil, completion: @escaping () -> Void = {}) {
        if extraIDs.contains(id) {
            if pendingVisitID == id { pendingVisitID = nil }
            beforeIDs.removeAll { $0 == id }
            afterIDs.removeAll { $0 == id }
            refresh()
            completion()
            return
        }
        guard let entry = HallaExtras.resolve(id) else { return }
        if let before {
            if before { beforeIDs.append(id) } else { afterIDs.append(id) }
            pendingVisitID = id
            refresh()
            completion()
            return
        }
        let choice = UIAlertController(title: "코스에 추가", message: entry.title, preferredStyle: .alert)
        for (label, before) in [("산행 전", true), ("하산 후", false)] {
            choice.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                guard let self, !self.extraIDs.contains(id) else { return }
                if before { self.beforeIDs.append(id) } else { self.afterIDs.append(id) }
                self.pendingVisitID = id
                self.refresh()
                completion()
            })
        }
        choice.addAction(UIAlertAction(title: "취소", style: .cancel))
        presenter.present(choice, animated: true)
    }

    // MARK: 다른 코스 고르기

    private func courseCard(_ item: HallaCourse, isCurrent: Bool) -> UIView {
        HallaDesign.courseCard(item, planner: planner, selectedID: isCurrent ? item.id : nil) { [weak self] in self?.preview(item) }
    }

    private func preview(_ item: HallaCourse) {
        let controller = HallaCoursePreviewViewController(course: item, planner: planner, palette: palette,
                                                          isChosen: item.id == course?.id, isSelectable: planner.entry(for: item).ok) { [weak self] in self?.choose(item) }
        present(controller, animated: true)
    }
}
