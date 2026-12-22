import UIKit
import MapKit

/// 코스 화면의 공통 구현. 지도, 이동수단, 경유지 목록을 보여 주고 코스를 저장한다.
/// `LocalCourseViewController`(로컬 무드)와 `WeatherCourseViewController`(날씨 플랜 A/B)가 상속한다.
class RouteFlowViewController: ImmersiveFlowViewController {
    // MARK: 하위 클래스가 정하는 값

    var isWeather: Bool { false }
    var detailSegue: String { "" }
    var savedSegue: String { "" }

    // MARK: 상태

    private var directions: CourseDirections { routeDirections }
    private var checkTransportChange = false
    private struct NearbyPlanKey: Hashable {
        let origin: SavedCourse.Origin
        let transport, plan: String
        let category: Int
        let hours = JourneyDefaults.hours
        let revision = PlaceCatalog.shared.revision
    }
    private var nearbyPlans: [NearbyPlanKey: [String]] = [:]
    var plan = "A"
    var transport = "자동차"
    var origin: SavedCourse.Origin?
    var itineraryIDs: [String]?
    private var lastDraft: [String]?
    private static let defaultRoute = JejuSample.proposal(active: false, hours: 4)
    private(set) var selectedPlaceIDs: [String]?
    private lazy var stopReorder = CourseStopReorder(sheet: sheet) { [weak self] origin, destination in
        guard let self, self.ids.indices.contains(origin) else { return }
        self.movePlace(self.ids[origin], to: destination)
    }

    var onMoodEdit: (([String], String) -> Void)?
    var draftDeparture: Date?
    private lazy var openedAt = Date()
    private var restoredStartMinutes: Int?
    private var arrivalTimeUpdates: [String: (Int) -> Void] = [:]
    private var displayedWarnings: [OpeningHoursWarning?] = []
    fileprivate var followsDeviceClock: Bool { isWeather && restoredStartMinutes == nil }
    private var departureDate: Date { followsDeviceClock ? .now : (draftDeparture ?? openedAt) }
    private var departureCalendar: Calendar { isWeather ? .autoupdatingCurrent : OpeningHoursWarning.jejuCalendar }
    private var departureDay: Date { departureCalendar.startOfDay(for: departureDate) }
    private var startMinutes: Int {
        restoredStartMinutes ?? SavedCourse.minute(of: departureDate, in: departureCalendar)
    }
    private var editedPlans: [Int: [String: [String]]] = [:]
    private lazy var addPlaces = CourseAddPlacesViewController.make(in: self)
    private var original: SavedCourse?
    private var editorExpanded: Bool?
    private var originalIDs: [String] = []
    private var category = JejuSample.categoryIndex
    private var usesLocalNavigation: Bool { self is LocalCourseViewController && itineraryIDs == nil }
    private lazy var headingAlert = JejuUI.label("", size: 13, weight: .bold, color: UIColor(light: UIColor(hex: 0xA33822), dark: UIColor(hex: 0xFFB796)), lines: 2)

    // 출발 시각을 그대로 두고 저장된 경로부터 보여 준다.
    func startWithMap() { editorExpanded = false }

    func restore(_ saved: SavedCourse, departing: Bool) {
        original = saved
        originalIDs = saved.availableIDs
        selectedPlaceIDs = originalIDs
        transport = saved.transport
        origin = saved.origin
        plan = saved.weatherPlan
        if let index = saved.categoryIndex, JejuSample.weatherCategories.indices.contains(index) {
            category = index
        }
        draftDeparture = .now
        restoredStartMinutes = departing ? nil : saved.departureMinutes
        editorExpanded = !departing
    }

    private var modified: Bool {
        guard let original else { return false }
        return ids != originalIDs || transport != original.transport || (isWeather && plan != original.weatherPlan)
    }

    @IBOutlet private weak var creditLabel: UILabel!
    @IBOutlet private weak var backgroundMap: CourseMapView!
    /// 플랜 A/B 선택 막대. 날씨 코스 화면에만 있다.
    @IBOutlet private weak var planBar: UIStackView?
    @IBOutlet private weak var recenterButton: UIButton!

    override var showsSheetTabBar: Bool { !usesLocalNavigation }
    private var saveAction: SavedCourses.Action { .init(saved: isSaved, modified: modified) }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("heart", primaryTitle) }
    override var primaryTitle: String { saveAction.title }
    override var primarySymbol: String? { saveAction.symbol }

    // MARK: 계산값

    var ids: [String] {
        if let selectedPlaceIDs { return selectedPlaceIDs }
        if let itineraryIDs { return itineraryIDs }
        if isWeather {
            return weatherIDs(for: plan, category: category)
        }
        return JejuSample.routeDraft ?? Self.defaultRoute
    }

    func discardWalkingPlan() {
        guard let origin, selectedPlaceIDs == nil, transport == "도보" else { return }
        nearbyPlans[NearbyPlanKey(origin: origin, transport: transport, plan: plan, category: category)] = []
    }
    func weatherIDs(for plan: String, category: Int) -> [String] {
        if plan == self.plan, category == self.category, let selectedPlaceIDs { return selectedPlaceIDs }
        if let edited = editedPlans[category]?[plan] { return edited }
        if JejuSample.needsNearbyStops(transport) {
            guard let origin else { return [] }
            let key = NearbyPlanKey(origin: origin, transport: transport, plan: plan, category: category)
            if let cached = nearbyPlans[key] { return cached }
            nearbyPlans = nearbyPlans.filter { $0.key.origin == origin && $0.key.revision == key.revision }
            let stops = JejuSample.proposal(active: false, hours: key.hours, transport: transport, origin: origin,
                                            departingAt: departureDate, weather: (category, plan))
            nearbyPlans[key] = stops
            return stops
        }
        let options = JejuSample.weatherCategories[category]
        return Array((plan == "B" ? options.planB : options.planA).prefix(2))
    }

    private var courseTitle: String {
        if let original { return original.displayTitle }
        if itineraryIDs != nil { return "내 일정" }
        guard isWeather else { return "제주 맞춤 코스" }
        let category = JejuSample.weatherCategories[self.category].name
        let sky = (self as? WeatherCourseViewController)?.weatherSky
        let alternate = sky == .rain ? "비 오는 날" : sky == .snow ? "눈 오는 날" : "실내 대체"
        return "제주 \(plan == "B" ? alternate : "야외") \(category) 코스"
    }

    var course: SavedCourse {
        let mode = original?.mode ?? (itineraryIDs != nil ? "itinerary" : (isWeather ? "weather" : "mood"))
        return SavedCourse(key: original?.key ?? UUID().uuidString,
                           title: original?.title ?? (courseTitle + (isWeather ? " · \(CoursePlan(key: plan).displayName)" : "")),
                           mode: mode, transport: transport, ids: ids, savedAt: original?.savedAt,
                           savedArea: original?.savedArea, savedPlan: isWeather ? plan : nil,
                           departureMinutes: startMinutes, travelMinutes: schedule.travelMinutes,
                           categoryIndex: isWeather ? category : nil, origin: origin)
    }

    private var isSaved: Bool { original != nil || SavedCourses.match(course) != nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        if usesLocalNavigation { titleStack.addArrangedSubview(headingAlert) }
        recenterButton.accessibilityLabel = "지도 중심으로"
        recenterButton.addAction(UIAction { [weak self] _ in self?.backgroundMap.recenterOnCourse() }, for: .touchUpInside)
        rebuildPlanBar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if original == nil, !isWeather, itineraryIDs == nil, lastDraft != JejuSample.routeDraft {
            lastDraft = JejuSample.routeDraft
            selectedPlaceIDs = nil
        }
        refresh()
        addPlaces.restoreAfterDiscovery()
        if let editorExpanded {
            setSheetExpanded(editorExpanded, animated: false)
            self.editorExpanded = nil
        }
    }

    // 사용자가 바꾼 코스도 현재 장소에 맞춰 설명한다.
    func planTitle(_ key: String) -> String {
        let name = CoursePlan(key: key).displayName
        let places = weatherIDs(for: key, category: category).compactMap { PlaceCatalog.shared.byID[$0] }
        let summary: String
        if places.isEmpty {
            summary = "장소 없음"
        } else if places.allSatisfy({ $0.isIndoor == true }) {
            summary = "실내"
        } else if places.allSatisfy({ $0.isIndoor == false }) {
            summary = "야외"
        } else if places.contains(where: { $0.isIndoor == true }) && places.contains(where: { $0.isIndoor == false }) {
            summary = "실내외"
        } else {
            summary = places[0].categoryName
        }
        return name == summary ? name : "\(name) · \(summary)"
    }

    private func rebuildPlanBar() {
        guard let planBar else { return }
        planBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for option in CoursePlan.allCases {
            let button = OptionButton(title: planTitle(option.key), palette: palette, height: 38, fontSize: 13)
            button.isSelected = plan == option.key
            button.addAction(UIAction { [weak self] _ in self?.selectPlan(option.key) }, for: .touchUpInside)
            planBar.addArrangedSubview(button)
        }
    }

    // MARK: 갱신

    // 카테고리와 플랜별로 편집한 순서를 따로 유지한다.
    private func switchPlan(to key: String, category nextCategory: Int) {
        if let selectedPlaceIDs {
            editedPlans[category, default: [:]][plan] = selectedPlaceIDs
        }
        category = nextCategory
        plan = key
        selectedPlaceIDs = editedPlans[category]?[plan]
    }

    func selectPlan(_ key: String) {
        guard plan != key else { return }
        switchPlan(to: key, category: category)
        guard isViewLoaded else { return }
        addPlaces.collapse()
        rebuildPlanBar()
        refresh()
    }

    func openPlan(_ option: CoursePlan) {
        updateHeading(option.title)
        let next = option.key
        let nextCategory = original == nil ? JejuSample.categoryIndex : category
        if next != plan || nextCategory != category {
            switchPlan(to: next, category: nextCategory)
        }
        if isViewLoaded {
            rebuildPlanBar()
            refresh()
            setSheetExpanded(false, animated: false)
        }
    }

    func togglePlace(_ id: String) {
        if ids.contains(id) {
            removeStop(id)
        } else {
            replacePlaceIDs(with: ids + [id])
        }
    }

    func replacePlaceIDs(with ids: [String]) {
        lastDraft = JejuSample.routeDraft
        selectedPlaceIDs = ids
        onMoodEdit?(ids, transport)
        if isViewLoaded {
            if isWeather { rebuildPlanBar() }
            refresh()
        }
    }

    /// 전체 화면 요소를 현재 선택에 맞춰 다시 그린다.
    func refresh() {
        if isWeather, original?.origin == nil {
            let coordinate = TripStartStore.resolved.coordinate
            origin = .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
        directions.update(places: PlaceCatalog.shared.resolve(ids), origin: origin, transport: transport,
                          isDragging: { [weak self] in self?.stopReorder.isDragging == true }) { [weak self] in
            self?.renderCourse()
        }
        renderCourse()
    }

    private func renderCourse() {
        titleLabel.text = courseTitle
        creditLabel.text = directions.summary
        let visits = courseVisits(schedule.stops, on: departureDay)
        configureMap(backgroundMap, visits: visits)
        if usesLocalNavigation {
            headingAlert.text = courseAlert(visits)
            headingAlert.isHidden = headingAlert.text == nil
        }
        updateSavedButton()
        reloadSheet()
        if checkTransportChange, !directions.loading {
            checkTransportChange = false
            if view.window != nil, presentedViewController == nil { reviewDistance() }
        }
    }

    private func reviewDistance() {
        guard itineraryIDs == nil else { return }
        offerNearby(course, schedule: schedule, departure: departureDate) { [weak self] in self?.replacePlaceIDs(with: $0) }
    }

    private func updateSavedButton() {
        var config = trailingButton.configuration
        config?.image = UIImage(systemName: isSaved ? "heart.fill" : "heart",
                                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold))
        trailingButton.configuration = config
        trailingButton.accessibilityLabel = primaryTitle
    }

    override func trailingTapped() { primaryTapped() }

    override func primaryTapped() {
        guard !ids.isEmpty else { return }
        if directions.loading, saveAction != .viewCourses {
            showToast("경로 조회가 끝나면 저장할 수 있어요.", bottomOffset: 120)
            return
        }
        switch saveAction {
        case .save:
            SavedCourses.save(course, from: self) { [weak self] in
                self?.refresh()
                UIAccessibility.post(notification: .announcement, argument: "코스를 저장했어요. 저장한 코스 보기")
            }
        case .viewCourses:
            go(savedSegue)
        case .update:
            SavedCourses.save(course, from: self) { [weak self] in self?.goBack() }
        }
    }

    override func goBack() {
        if (isWeather || usesLocalNavigation), original == nil,
           navigationController?.viewControllers.count == 1,
           let tabs = tabBarController as? JourneyTabBarController {
            tabs.openDiscoverTab()
        } else {
            super.goBack()
        }
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        if !expanded { stopReorder.cancel() }
        recenterButton.alpha = expanded ? 0 : 1
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        directions.cancel()
        stopReorder.cancel()
    }

    override func reloadSheet() {
        stopReorder.cancel()
        super.reloadSheet()
    }

    // MARK: 시트 내용

    private var schedule: JejuSample.Schedule {
        JejuSample.schedule(ids: ids, transport: transport, start: startMinutes, origin: origin, legMinutes: directions.minutes)
    }

    fileprivate func updateArrivalTimes() {
        let current = courseVisits(schedule.stops, on: departureDay)
        if current.map(\.warning) != displayedWarnings, !stopReorder.isDragging {
            renderCourse()
            return
        }
        for stop in schedule.stops {
            arrivalTimeUpdates[stop.place.id]?(stop.arrive)
        }
    }

    private func courseVisits(_ stops: [JejuSample.Stop], on day: Date) -> [PlaceDetailViewController.CourseVisit] {
        stops.map { .init(stop: $0, warning: operatingWarning(for: $0, on: day)) }
    }

    private func courseAlert(_ visits: [PlaceDetailViewController.CourseVisit]) -> String? {
        var lines = visits.compactMap { visit -> String? in
            guard let warning = visit.warning, warning != .unverified else { return nil }
            return "⚠ \(visit.stop.place.name) · \(warning.text)"
        }
        if original == nil, draftDeparture != nil, !directions.loading, let last = visits.last?.stop {
            let excess = last.arrive + last.stay - startMinutes - JourneyDefaults.hours * 60
            if excess > 0 { lines.insert("⚠ 선택한 시간보다 \(excess)분 더 걸려요", at: 0) }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    override func buildSheetContent() -> [UIView] {
        arrivalTimeUpdates.removeAll(keepingCapacity: true)
        let schedule = self.schedule
        let day = departureDay
        let visits = courseVisits(schedule.stops, on: day)
        displayedWarnings = visits.map(\.warning)
        var views: [UIView] = []
        if isWeather, let original {
            views.append(JejuUI.label(original.displayTitle, size: 15, weight: .bold, color: palette.ink, lines: 2))
        }
        if isWeather {
            views.append(weatherHeader())
            views.append(planSegment())
        } else {
            views.append(JejuUI.label(courseTitle, size: 28, weight: .heavy, color: palette.ink, lines: 0))
        }
        if usesLocalNavigation, let text = courseAlert(visits) {
            let label = JejuUI.label(text, size: 13, weight: .bold, color: UIColor(hex: 0xA33822), lines: 0)
            let banner = JejuUI.stack(.vertical, [label])
            banner.isLayoutMarginsRelativeArrangement = true
            banner.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12)
            banner.backgroundColor = UIColor(hex: 0xFFF1E7)
            banner.layer.cornerRadius = 12
            views.append(banner)
        }
        views.append(embeddedMap(visits: visits))
        views.append(transportRow())
        views.append(timingBox(travelMinutes: schedule.travelMinutes))
        if ids.isEmpty && JejuSample.needsNearbyStops(transport) {
            views.append(JejuUI.label("가까운 추천 장소가 없어요. 이동수단을 바꿔 보세요.", size: 14, color: palette.muted, lines: 0))
        } else if itineraryIDs == nil, !directions.loading,
                  schedule.excessStop(transport: transport, hours: JourneyDefaults.hours) != nil {
            views.append(JejuUI.placeButton("이동 시간 초과 · 가까운 코스 찾기", primary: false) { [weak self] in
                self?.reviewDistance()
            })
        }
        if !isWeather, schedule.stops.contains(where: { $0.place.displayTags.contains("노을") }) {
            views.append(JejuUI.stack(.horizontal, spacing: 0, [
                PaddedLabel(text: "☀ 노을 명소", size: 14, weight: .heavy, color: UIColor(hex: 0x8F3C14), background: UIColor(hex: 0xFFE3CF)), UIView(),
            ]))
        }
        views.append(JejuUI.label("등록된 운영시간 기준", size: 12, color: palette.muted))
        for (index, visit) in visits.enumerated() {
            views.append(waypointRow(index: index, visit: visit))
        }
        let currentIDs = ids
        views.append(addPlaces.content(excluding: Set(currentIDs), palette: palette) { id in
            guard let place = PlaceCatalog.shared.byID[id] else { return nil }
            let preview = JejuSample.schedule(ids: currentIDs + [id], transport: transport, start: startMinutes, origin: origin, legMinutes: directions.minutes)
            guard let stop = preview.stops.last else { return nil }
            return candidateCard(place: place, stop: stop, warning: operatingWarning(for: stop, on: day)) { [weak self] in
                guard let self, !self.ids.contains(id) else { return }
                self.addPlaces.addKeepingPosition { self.replacePlaceIDs(with: self.ids + [id]) }
            }
        })
        return views
    }

    private func weatherHeader() -> UIView {
        let back = UIButton(type: .system)
        back.setImage(UIImage(systemName: "chevron.left", withConfiguration: UIImage.SymbolConfiguration(weight: .bold)), for: .normal)
        back.tintColor = palette.ink
        back.accessibilityLabel = "추천 화면으로 돌아가기"
        back.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        let title = JejuUI.label("\(CoursePlan(key: plan).displayName) 코스", size: 18, weight: .heavy, color: palette.ink)
        title.textAlignment = .center
        let heart = UIButton(type: .system)
        heart.setImage(UIImage(systemName: isSaved ? "heart.fill" : "heart", withConfiguration: UIImage.SymbolConfiguration(weight: .bold)), for: .normal)
        heart.tintColor = palette.ink
        heart.accessibilityLabel = primaryTitle
        heart.addAction(UIAction { [weak self] _ in self?.primaryTapped() }, for: .touchUpInside)
        for button in [back, heart] {
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        return JejuUI.stack(.horizontal, spacing: 0, [back, title, heart])
    }

    private func planSegment() -> UIView {
        let buttons = CoursePlan.allCases.map { option in
            let button = OptionButton(title: option.displayName, palette: palette, height: 44)
            button.isSelected = plan == option.key
            button.addAction(UIAction { [weak self] _ in self?.selectPlan(option.key) }, for: .touchUpInside)
            return button
        }
        return JejuUI.stack(.horizontal, spacing: 6, buttons).distributed()
    }

    private func configureMap(_ map: CourseMapView, visits: [PlaceDetailViewController.CourseVisit]) {
        let places = visits.map(\.stop.place)
        map.showODsayCredit(directions.usesODsay)
        guard usesLocalNavigation || isWeather else {
            map.showCourse(places, origin: origin, lines: directions.lines)
            return
        }
        let pins = visits.enumerated().map { index, visit in
            CourseStopPin(index: index, place: visit.stop.place, warning: visit.warning)
        }
        map.onStopSelected = { [weak self] index in
            guard visits.indices.contains(index) else { return }
            self?.openVisit(visits[index])
        }
        map.showCourse(places, origin: origin, lines: directions.lines, stopPins: pins)
    }

    private func embeddedMap(visits: [PlaceDetailViewController.CourseVisit]) -> UIView {
        let map = CourseMapView()
        map.usesNumberPins = JejuSample.needsNearbyStops(transport)
        map.layer.cornerRadius = 18
        map.clipsToBounds = true
        configureMap(map, visits: visits)
        map.heightAnchor.constraint(equalToConstant: 210).isActive = true
        guard usesLocalNavigation || isWeather else { return map }

        let areas = Set(visits.compactMap { $0.stop.place.area })
        let area = areas.count == 1 ? areas.first : nil
        let region = area == "central" ? TravelRegion.hallasan : area.flatMap { TravelRegion(code: $0) } ?? .all
        let label = PaddedLabel(text: region.placeName + " · " + directions.summary, size: 12, weight: .bold,
                                color: palette.ink, background: palette.card)
        label.allowShrink()
        let center = JejuUI.circleButton(symbol: "scope", label: "지도 중심으로")
        center.isEnabled = !visits.isEmpty
        center.addAction(UIAction { [weak map] _ in map?.recenterOnCourse() }, for: .touchUpInside)

        let container = UIView()
        map.translatesAutoresizingMaskIntoConstraints = false
        [map, label, center].forEach { container.addSubview($0) }
        NSLayoutConstraint.activate([
            map.topAnchor.constraint(equalTo: container.topAnchor),
            map.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            map.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            map.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.topAnchor.constraint(equalTo: map.topAnchor, constant: 8),
            label.leadingAnchor.constraint(equalTo: map.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(lessThanOrEqualTo: map.trailingAnchor, constant: -8),
            center.bottomAnchor.constraint(equalTo: map.bottomAnchor, constant: -8),
            center.trailingAnchor.constraint(equalTo: map.trailingAnchor, constant: -8),
        ])
        return container
    }

    private func transportRow() -> UIView {
        let buttons = JejuSample.transports.map { name in
            let button = OptionButton(title: name, palette: palette, height: 44)
            button.isSelected = transport == name
            button.addAction(UIAction { [weak self] _ in
                guard let self, transport != name else { return }
                // 이동수단만 바꾼 경우 기존 장소로 먼저 경로를 계산한다.
                if isWeather, !ids.isEmpty { selectedPlaceIDs = ids }
                transport = name
                checkTransportChange = JejuSample.needsNearbyStops(name)
                onMoodEdit?(ids, transport)
                refresh()
            }, for: .touchUpInside)
            return button
        }
        return JejuUI.stack(.horizontal, spacing: 6, buttons).distributed()
    }

    private func timingBox(travelMinutes: Int) -> UIView {
        let box = UIView()
        box.backgroundColor = waypointBackground
        box.layer.cornerRadius = 12
        box.layer.borderWidth = 1
        box.layer.borderColor = palette.line.cgColor
        let title = directions.includesShortWalk ? "총 이동" : "\(transport) · 이동"
        var text = directions.loading ? directions.summary :
            "\(title) 약 \(JejuSample.durationText(travelMinutes))\n\(directions.summary)"
        if transport == "자전거" {
            text += "\n시속 \(JejuSample.cyclingSpeedKmh)km 기준 · 계단이나 자전거 통행 제한 구간이 있을 수 있어요."
        }
        let label = JejuUI.label(text, size: 15, weight: .heavy, color: palette.ink, lines: 0)
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 12),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
        ])
        return box
    }

    private func operatingWarning(for stop: JejuSample.Stop, on day: Date) -> OpeningHoursWarning? {
        stop.openingWarning(on: day, includeClosingSoon: usesLocalNavigation || isWeather)
    }

    private var waypointBackground: UIColor {
        if isWeather { return palette.option }
        let mint = UIColor(hex: 0xE3F1F0)
        return usesLocalNavigation ? UIColor(light: mint, dark: palette.option) : mint
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        if let detail = segue.destination as? RainyDetailViewController,
           let visit = sender as? PlaceDetailViewController.CourseVisit {
            detail.place = visit.stop.place
            detail.sourceCourse = self
            detail.visit = visit
        }
    }

    private func openVisit(_ visit: PlaceDetailViewController.CourseVisit) {
        if followsDeviceClock, let current = courseVisits(schedule.stops, on: departureDay).first(where: { $0.stop.place.id == visit.stop.place.id }) {
            return performSegue(withIdentifier: detailSegue, sender: current)
        }
        performSegue(withIdentifier: detailSegue, sender: visit)
    }

    private func waypointRow(index: Int, visit: PlaceDetailViewController.CourseVisit) -> UIView {
        let stop = visit.stop
        let warning = visit.warning
        let place = stop.place
        let row = CourseStopRow()
        row.backgroundColor = waypointBackground
        row.layer.cornerRadius = 16
        row.layer.borderWidth = 1
        row.layer.borderColor = palette.line.cgColor
        row.addAction(UIAction { [weak self] _ in
            self?.openVisit(visit)
        }, for: .touchUpInside)

        let badge = JejuUI.label("\(index + 1)", size: 14, weight: .heavy, color: isWeather ? palette.accentText : UIColor(hex: 0x8F3C14))
        badge.textAlignment = .center
        badge.backgroundColor = isWeather ? palette.accent : UIColor(hex: 0xFFE3CF)
        badge.layer.cornerRadius = 14
        badge.layer.borderWidth = 1.5
        badge.layer.borderColor = (isWeather ? palette.accent : UIColor(hex: 0xB84A14)).cgColor
        badge.clipsToBounds = true

        let image = placeThumbnail(place)

        let name = JejuUI.label(place.name, size: 16, weight: .heavy, color: palette.ink)
        var nameViews: [UIView] = [name]
        if let benefit = place.moodTags.first(where: { ["오늘 이벤트", "오늘 특가"].contains($0) }) {
            let green = UIColor(hex: 0x2F7A2B)
            let color = usesLocalNavigation ? UIColor(light: green, dark: UIColor(hex: 0x9CE29B)) : green
            nameViews.append(JejuUI.label("● \(benefit)", size: 12, weight: .heavy, color: color))
        }
        nameViews.append(UIView())
        let nameRow = JejuUI.stack(.horizontal, spacing: 6, nameViews)
        let from = index == 0 ? "출발지점" : "이전 장소"
        let estimate = directions.minutes[index] == nil && stop.travel > 0 ? " (직선거리 기준)" : ""
        let arrival = index == 0 && origin == nil ? "첫 장소" : "\(from)에서 이동 약 \(stop.travel)분\(estimate)"
        let stay = place.courseVisitMinutes == nil ? "체류 예시" : "예상 체류"
        let detail = JejuUI.label("", size: 12, color: palette.muted, lines: 0)
        let text = JejuUI.stack(.vertical, spacing: 3, [nameRow, detail])
        if let warning {
            let color = warning == .unverified ? palette.muted : UIColor(light: UIColor(hex: 0x8F3C14), dark: UIColor(hex: 0xFFB796))
            text.addArrangedSubview(JejuUI.label(warning.text, size: 12, weight: .bold, color: color, lines: 0))
        }

        let remove = UIButton(type: .system)
        remove.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .bold)), for: .normal)
        remove.tintColor = palette.ink
        remove.accessibilityLabel = "\(place.name) 삭제"
        remove.isEnabled = ids.count > 1
        remove.addAction(UIAction { [weak self] _ in self?.removeStop(place.id) }, for: .touchUpInside)

        let handle = ids.count > 1 ? reorderHandle(for: place, at: index) : nil
        var content = JejuUI.stack(.horizontal, spacing: 10, [badge, image, text, remove])
        if let handle {
            content.insertArrangedSubview(handle, at: 0)
            content.setCustomSpacing(0, after: handle)
        }
        content.alignment = .center
        let bus = directions.bus(at: index)
        if let bus {
            let steps = bus.steps.map { step in
                JejuUI.label(step.text, size: 13, weight: step.ride == nil ? .medium : .heavy,
                             color: step.ride.map { CourseMapDelegate.busColor($0) } ?? palette.ink, lines: 0)
            }
            let guide = JejuUI.stack(.vertical, spacing: 5, steps)
            guide.isLayoutMarginsRelativeArrangement = true
            guide.directionalLayoutMargins = .init(top: 8, leading: 14, bottom: 8, trailing: 10)
            guide.backgroundColor = palette.card
            guide.layer.cornerRadius = 10
            content = JejuUI.stack(.vertical, spacing: 10, [content, guide])
        }
        content.isUserInteractionEnabled = true
        row.addSubview(content)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28),
            remove.widthAnchor.constraint(equalToConstant: 36), remove.heightAnchor.constraint(equalToConstant: 44),
            content.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            content.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: handle == nil ? 10 : 0),
            content.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -4),
        ])
        let stayMinutes = stop.stay
        let note = directions.travelNote(at: index).map { "\n" + $0 } ?? ""
        let summary = "\(arrival) · \(stay) \(stayMinutes)분\(note)"
        let accessibilityPrefix = "\(index + 1)번 \(place.name), \(summary)"
        let warningSuffix = warning.map { ", \($0.text)" } ?? ""
        let busSuffix = bus?.steps.map { ", \($0.text)" }.joined() ?? ""
        let updateArrivalTime: (Int) -> Void = { [weak row, weak detail] start in
            let timing = "(도착예상시간 \(JejuSample.clockText(start)) ~ \(JejuSample.clockText(start + stayMinutes)))"
            detail?.text = "\(summary)\n\(timing)"
            row?.accessibilityLabel = "\(accessibilityPrefix) \(timing)\(warningSuffix)\(busSuffix)"
        }
        updateArrivalTime(stop.arrive)
        if followsDeviceClock { arrivalTimeUpdates[place.id] = updateArrivalTime }
        return row
    }

    @discardableResult
    fileprivate func removeStop(_ id: String) -> Bool {
        let next = ids.filter { $0 != id }
        guard next.count < ids.count, !PlaceCatalog.shared.resolve(next).isEmpty else { return false }
        replacePlaceIDs(with: next)
        return true
    }

    private func reorderHandle(for place: Place, at index: Int) -> UIView {
        let handle = stopReorder.makeHandle(title: place.name, index: index, tint: palette.muted)

        let moves = [(index - 1, "한 순서 앞으로 이동"), (index + 1, "한 순서 뒤로 이동")]
        handle.accessibilityCustomActions = moves.compactMap { destination, title in
            guard ids.indices.contains(destination) else { return nil }
            return UIAccessibilityCustomAction(name: title) { [weak self] _ in
                self?.movePlace(place.id, to: destination) ?? false
            }
        }

        return handle
    }

    @discardableResult
    private func movePlace(_ id: String, to destination: Int) -> Bool {
        var next = ids
        guard let origin = next.firstIndex(of: id), next.indices.contains(destination), origin != destination else { return false }
        next.remove(at: origin)
        next.insert(id, at: destination)
        replacePlaceIDs(with: next)
        return true
    }
}

/// 로컬 무드와 날씨 코스에서만 추천·저장 목록을 함께 제공한다.
final class CourseAddPlacesViewController: UIViewController {
    @IBOutlet private weak var toggle: DashedButton!
    @IBOutlet private weak var rows: UIStackView!
    @IBOutlet private weak var more: UIButton!
    @IBOutlet private weak var source: UISegmentedControl!
    private var expanded = false
    private(set) var courseSummary: String?
    private var savedLimit = 5
    private var recommendationContext: JejuSample.DiscoveryContext?
    private var rankedIDs: [String] = []
    private var rankedPage = 0
    private var rankedIndoor = false
    private var moreY: CGFloat?

    private var supportsRecommendations: Bool {
        parent is DiscoverySheetViewController || route != nil
    }

    private var route: RouteFlowViewController? {
        guard let owner = parent as? RouteFlowViewController, owner.itineraryIDs == nil else { return nil }
        return owner
    }

    static func make(in owner: ImmersiveFlowViewController) -> CourseAddPlacesViewController {
        let panel = UIStoryboard(name: "Course", bundle: nil)
            .instantiateViewController(withIdentifier: "courseAddPlaces") as! CourseAddPlacesViewController
        owner.addChild(panel)
        panel.loadViewIfNeeded()
        panel.view.translatesAutoresizingMaskIntoConstraints = false
        panel.more.tintColor = UIColor(light: UIColor(hex: 0x3049D8), dark: UIColor(hex: 0xB4C6FF))
        panel.toggle.dashColor = owner.palette.muted
        panel.toggle.configuration?.baseForegroundColor = owner.palette.ink
        if panel.supportsRecommendations {
            panel.source.backgroundColor = owner.palette.option
            panel.source.selectedSegmentTintColor = owner.palette.cta
            panel.source.setTitleTextAttributes([.foregroundColor: owner.palette.ink], for: .normal)
            panel.source.setTitleTextAttributes([.foregroundColor: owner.palette.ctaText], for: .selected)
            panel.source.addAction(UIAction { [weak owner] _ in owner?.reloadSheet() }, for: .valueChanged)
        }
        panel.toggle.addAction(UIAction { [weak panel, weak owner] _ in
            guard let panel, let owner else { return }
            if panel.expanded { panel.collapse() } else { panel.expanded = true }
            owner.reloadSheet()
            if panel.expanded {
                owner.view.layoutIfNeeded()
                let scroll = owner.sheet.scrollView!
                let frame = panel.view.convert(panel.view.bounds, to: scroll)
                scroll.scrollRectToVisible(CGRect(x: frame.minX, y: frame.minY, width: frame.width,
                                                  height: min(frame.height, scroll.bounds.height)), animated: true)
            }
        }, for: .touchUpInside)
        panel.more.addAction(UIAction { [weak panel, weak owner] _ in
            guard let owner else { return }
            if let editor = owner as? DiscoverySheetViewController, let panel {
                panel.moreY = panel.more.convert(.zero, to: editor.view).y
                editor.openMorePlaces()
                return
            }
            let discover = UIStoryboard(name: "Discover", bundle: nil)
                .instantiateViewController(withIdentifier: "discover") as! DiscoverListViewController
            if let panel, let route = panel.route {
                panel.moreY = panel.more.convert(.zero, to: owner.view).y
                discover.moodOrigin = route.origin
            }
            discover.editingRoute = owner as? RouteFlowViewController
            discover.editingHalla = owner as? HallasanCourseViewController
            owner.navigationController?.pushViewController(discover, animated: true)
        }, for: .touchUpInside)
        panel.didMove(toParent: owner)
        return panel
    }

    func collapse() {
        expanded = false
        source.selectedSegmentIndex = 0
        savedLimit = 5
        moreY = nil
    }

    func restoreAfterDiscovery() {
        guard let y = moreY, let route = parent as? ImmersiveFlowViewController, expanded else { return }
        moreY = nil
        route.view.layoutIfNeeded()
        let scroll = route.sheet.scrollView!
        let target = scroll.contentOffset.y + more.convert(.zero, to: route.view).y - y
        scroll.contentOffset.y = max(0, min(target, scroll.contentSize.height - scroll.bounds.height))
    }

    private func showCandidates(excluding included: Set<String>,
                                palette: FlowPalette, row: (String) -> UIView?) {
        let catalog = PlaceCatalog.shared
        var shown = included
        let savedOnly = source.selectedSegmentIndex == 1
        if !savedOnly {
            // 이동 경로 응답으로 시트가 다시 그려질 때 전체 카탈로그를 재정렬하지 않는다.
            let context = JejuSample.DiscoveryContext(origin: route?.origin)
            let owner = parent as? DiscoverySheetViewController
            let page = owner?.recommendationPage ?? 0
            let indoor = owner?.prefersIndoor ?? false
            if recommendationContext != context || page != rankedPage || indoor != rankedIndoor {
                recommendationContext = context
                rankedPage = page
                rankedIndoor = indoor
                rankedIDs = context.recommendations(page: page, indoor: indoor).map(\.id)
            }
            for id in rankedIDs where !shown.contains(id) {
                guard let card = row(id) else { continue }
                shown.insert(id)
                rows.addArrangedSubview(card)
                if rows.arrangedSubviews.count == 2 { break }
            }
        }

        let saved = FavoritePlaces.ids.filter { catalog.byID[$0] != nil && shown.insert($0).inserted }
        if !savedOnly && !saved.isEmpty {
            let title = JejuUI.label("저장 장소 바로 추가", size: 14, weight: .bold, color: palette.ink)
            let all = UIButton(type: .system)
            all.setTitle("전체 보기 ›", for: .normal)
            all.tintColor = more.tintColor
            all.accessibilityLabel = "추가 가능한 내 저장 장소 전체 보기"
            all.addAction(UIAction { [weak self] _ in
                self?.source.selectedSegmentIndex = 1
                self?.source.sendActions(for: .valueChanged)
            }, for: .touchUpInside)
            rows.addArrangedSubview(JejuUI.stack(.horizontal, spacing: 6, [title, UIView(), all]))
        }
        let limit = savedOnly ? savedLimit : 3
        for id in saved.prefix(limit) {
            if let card = row(id) { rows.addArrangedSubview(card) }
        }
        if savedOnly && saved.count > limit {
            let button = UIButton(type: .system)
            button.setTitle("저장한 장소 더 보기", for: .normal)
            button.tintColor = palette.ink
            button.addAction(UIAction { [weak self] _ in
                self?.savedLimit += 5
                (self?.parent as? ImmersiveFlowViewController)?.reloadSheet()
            }, for: .touchUpInside)
            rows.addArrangedSubview(button)
        }
        if rows.arrangedSubviews.isEmpty {
            let message = savedOnly ? "추가할 저장 장소가 없어요. 추천 장소를 확인해 보세요." : "더 보기에서 다른 장소를 찾아보세요."
            rows.addArrangedSubview(JejuUI.label(message, size: 14, color: palette.muted, lines: 0))
        }
    }

    func content(excluding included: Set<String>, palette: FlowPalette, row: (String) -> UIView?) -> UIView {
        var title = AttributedString(expanded ? "장소 추가 접기" : "＋ 장소 추가")
        title.font = .systemFont(ofSize: 15, weight: .heavy)
        toggle.configuration?.attributedTitle = title
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        courseSummary = expanded && supportsRecommendations ? "현재 코스 \(included.count)곳" : nil
        rows.isHidden = !expanded
        more.isHidden = !expanded
        source.isHidden = !expanded || !supportsRecommendations
        if expanded, supportsRecommendations {
            showCandidates(excluding: included, palette: palette, row: row)
        } else if expanded {
            for id in FavoritePlaces.ids where !included.contains(id) {
                guard let card = row(id) else { continue }
                rows.addArrangedSubview(card)
                if rows.arrangedSubviews.count == 5 { break }
            }
            if rows.arrangedSubviews.isEmpty {
                rows.addArrangedSubview(JejuUI.label("추가할 저장 장소가 없어요.", size: 14, color: palette.muted, lines: 0))
            }
        }
        return view
    }

    /// 추가한 경유지 높이만큼 스크롤을 보정해 남은 후보가 같은 위치에 보이게 한다.
    func addKeepingPosition(_ update: () -> Void) {
        guard let owner = parent as? ImmersiveFlowViewController, expanded, view.window != nil else {
            update()
            return
        }
        let scroll = owner.sheet.scrollView!
        let y = view.convert(.zero, to: scroll).y
        let offset = scroll.contentOffset.y
        update()
        owner.view.layoutIfNeeded()
        let target = offset + view.convert(.zero, to: scroll).y - y
        scroll.contentOffset.y = max(0, min(target, scroll.contentSize.height - scroll.bounds.height))
    }
}

extension ImmersiveFlowViewController {
    func placeThumbnail(_ place: Place?, fallback: UIImage? = nil, isCandidate: Bool = false) -> UIImageView {
        let image = UIImageView()
        // 야외 코스는 실사진이 없을 때도 분류별 예시 이미지를 표시한다.
        let weatherPlan = (self as? WeatherCourseViewController)?.plan
            ?? (self as? WeatherFlowViewController)?.weatherCourse?.plan
        if let place, isCandidate, weatherPlan != "A", self is DiscoverySheetViewController || self is RouteFlowViewController {
            let name = place.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let prefix = ["주식회사", "(주)", "㈜", "유한회사"].first { name.hasPrefix($0) }
            let shortName = name.dropFirst(prefix?.count ?? 0).trimmingCharacters(in: .whitespacesAndNewlines)
            let initials = JejuUI.label(String((shortName.isEmpty ? name : shortName).prefix(2)), size: 16, weight: .heavy, color: .white)
            initials.textAlignment = .center
            let tones: [UInt32] = [0x38596B, 0x875036, 0x376255, 0x635476]
            let index = place.id.utf8.reduce(0) { ($0 * 31 + Int($1)) % tones.count }
            initials.backgroundColor = UIColor(hex: tones[index])
            initials.isAccessibilityElement = false
            initials.translatesAutoresizingMaskIntoConstraints = false
            image.addSubview(initials)
            NSLayoutConstraint.activate([
                initials.topAnchor.constraint(equalTo: image.topAnchor),
                initials.bottomAnchor.constraint(equalTo: image.bottomAnchor),
                initials.leadingAnchor.constraint(equalTo: image.leadingAnchor),
                initials.trailingAnchor.constraint(equalTo: image.trailingAnchor)
            ])
            PlacePhoto.show(place, in: image, actualOnly: true, onActual: { [weak initials] in initials?.removeFromSuperview() })
        } else if let place {
            PlacePhoto.show(place, in: image)
        } else {
            image.image = fallback
        }
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        image.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 64),
            image.heightAnchor.constraint(equalToConstant: 52),
        ])
        return image
    }

    func candidateCard(place: Place, stop: JejuSample.Stop? = nil, warning: OpeningHoursWarning? = nil,
                       add: @escaping () -> Void) -> UIButton {
        let stay = place.courseVisitMinutes.map { "예상 체류 \($0)분" } ?? stop.map { "체류 예시 \($0.stay)분" }
        let timing = [place.categoryName, stay, stop.map { "직선거리 기준 약 \($0.travel)분" }].compactMap { $0 }.joined(separator: " · ")
        return candidateCard(name: place.name, thumbnail: placeThumbnail(place, isCandidate: true), timing: timing, warning: warning, add: add)
    }

    func candidateCard(name title: String, thumbnail: UIImageView, timing: String,
                       warning: OpeningHoursWarning? = nil, add: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.backgroundColor = palette.card
        button.layer.cornerRadius = 14
        button.layer.borderWidth = 1
        button.layer.borderColor = palette.line.cgColor

        let name = JejuUI.label(title, size: 15, weight: .heavy, color: palette.ink, lines: 0)
        let detail = JejuUI.label(timing, size: 12, color: palette.muted, lines: 0)
        let text = JejuUI.stack(.vertical, spacing: 3, [name, detail])
        if let warning {
            let color = warning == .unverified ? palette.muted : UIColor(light: UIColor(hex: 0x8F3C14), dark: UIColor(hex: 0xFFB796))
            text.addArrangedSubview(JejuUI.label(warning.text, size: 12, weight: .bold, color: color, lines: 0))
        }

        let plus = JejuUI.label("＋", size: 17, weight: .bold, color: palette.ctaText)
        plus.textAlignment = .center
        plus.backgroundColor = palette.cta
        plus.layer.cornerRadius = 15
        plus.clipsToBounds = true
        let content = JejuUI.stack(.horizontal, spacing: 10, [thumbnail, text, plus])
        content.alignment = .center
        content.isUserInteractionEnabled = false
        button.addSubview(content)
        NSLayoutConstraint.activate([
            plus.widthAnchor.constraint(equalToConstant: 30), plus.heightAnchor.constraint(equalToConstant: 30),
            content.topAnchor.constraint(equalTo: button.topAnchor, constant: 8),
            content.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -8),
            content.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 8),
            content.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -10),
        ])
        button.accessibilityLabel = ["＋ " + title, timing, warning?.text].compactMap { $0 }.joined(separator: ", ")
        button.addAction(UIAction { _ in add() }, for: .touchUpInside)
        return button
    }
}

/// 점선 테두리 버튼.
final class DashedButton: UIButton {
    var dashColor: UIColor = .gray { didSet { dashed.strokeColor = dashColor.cgColor } }
    private let dashed = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUpDash()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUpDash()
    }

    private func setUpDash() {
        dashed.fillColor = nil
        dashed.lineDashPattern = [6, 4]
        dashed.lineWidth = 1.5
        layer.addSublayer(dashed)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        dashed.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: 14).cgPath
    }
}

/// 발견 탭에서 이어지는 로컬 무드 코스.
final class LocalCourseViewController: RouteFlowViewController {
    override var isWeather: Bool { false }
    override var detailSegue: String { "COU-VC-001-button-1-segue" }
    override var savedSegue: String { "COU-VC-001-button-3-segue" }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard let picker = segue.destination as? CoursePlacePickerViewController else { return }
        picker.includedIDs = Set(ids)
        picker.onAdd = { [weak self] id in
            guard let self, !self.ids.contains(id) else { return }
            self.replacePlaceIDs(with: self.ids + [id])
            self.navigationController?.popToViewController(self, animated: true)
        }
    }
}

/// 날씨 지도에서 이어지는 플랜 A/B 코스.
final class WeatherCourseViewController: RouteFlowViewController {
    override var isWeather: Bool { true }
    override var showsSheetTabBar: Bool { false }
    override var detailSegue: String { "COU-VC-002-button-3-segue" }
    var weatherSky: JejuWeatherPreview.Sky?
    private var departureClockTimer: Timer?

    override func viewDidLoad() {
        super.viewDidLoad()
        for name in [UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange,
                     UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(departureClockDidChange),
                                                   name: name, object: nil)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if followsDeviceClock { syncDepartureClock() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        departureClockTimer?.invalidate()
        departureClockTimer = nil
    }

    @objc private nonisolated func departureClockDidChange() {
        Task { @MainActor [weak self] in
            guard let self, self.departureClockTimer != nil else { return }
            self.syncDepartureClock()
        }
    }

    private func syncDepartureClock() {
        departureClockTimer?.invalidate()
        let now = Date()
        let nextMinute = Calendar.autoupdatingCurrent.dateInterval(of: .minute, for: now)?.end
            ?? now.addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncDepartureClock() }
        }
        departureClockTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        updateArrivalTimes()
    }

    override var savedSegue: String { "COU-VC-002-button-4-segue" }
}

extension ViewController {
    var weatherCourse: WeatherCourseViewController? {
        let stacks = tabBarController?.viewControllers?.compactMap { $0 as? UINavigationController } ?? []
        return stacks.flatMap(\.viewControllers).compactMap { $0 as? WeatherCourseViewController }.first
    }
}
