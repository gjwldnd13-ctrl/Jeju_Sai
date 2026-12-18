import UIKit
import MapKit

/// 한라산 코스 화면(`hcourse`). 고른 코스의 지도와 일정을 보여 주고, 출발 시각과 코스를 바꿀 수 있다.
final class HallasanCourseViewController: ImmersiveFlowViewController {
    private let data: HallaDataSource = CatalogHallaData()
    private var planner: HallaPlanner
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

    required init?(coder: NSCoder) {
        planner = HallaPlanner(data: CatalogHallaData(), goal: HallaSelection.goal, startHour: HallaSelection.startHour)
        super.init(coder: coder)
    }

    override var palette: FlowPalette { .hallasan }
    override var showsSheetTabBar: Bool { false }
    private var modified: Bool {
        guard let original, let savedCourse else { return false }
        return original.halla != savedCourse.halla ||
            (original.departureMinutes ?? original.halla.map { $0.startHour * 60 }) != savedCourse.departureMinutes
    }

    private var saveAction: SavedCourses.Action { .init(saved: isSaved, modified: modified) }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("heart", primaryTitle) }
    override var primaryTitle: String { course == nil ? "탐방로 정보 확인" : saveAction.title }
    override var primarySymbol: String? { saveAction.symbol }

    private var original: SavedCourse?
    private var editorExpanded: Bool?
    private var picked: String?
    private var localBefore: [String] = []
    private var localAfter: [String] = []
    private var beforeIDs: [String] {
        get { original == nil ? HallaSelection.before : localBefore }
        set { if original == nil { HallaSelection.before = newValue } else { localBefore = newValue } }
    }
    private var afterIDs: [String] {
        get { original == nil ? HallaSelection.after : localAfter }
        set { if original == nil { HallaSelection.after = newValue } else { localAfter = newValue } }
    }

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

    private lazy var addPlaces = CourseAddPlacesViewController.make(in: self)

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
        if let original { return (picked ?? original.halla?.courseID).flatMap(planner.course) }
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
        super.reloadSheet()
        HallaDesign.applyFooter(to: sheet)
    }

    private func toast(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        showToast(message, actionTitle: actionTitle, action: action, bottomOffset: Self.toastOffset)
    }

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
        updateSavedButton()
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

    private func updateSavedButton() {
        var config = trailingButton.configuration
        config?.image = UIImage(systemName: isSaved ? "heart.fill" : "heart",
                                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold))
        trailingButton.configuration = config
        trailingButton.accessibilityLabel = primaryTitle
    }

    override func trailingTapped() { primaryTapped() }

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

    private func setStart(_ hour: Int) {
        planner.startHour = hour
        planner.startMinute = 0
        if original == nil { HallaSelection.startHour = hour }
        refresh()
    }

    private func choose(_ course: HallaCourse) {
        if original == nil {
            planner.goal = course.goal
            HallaSelection.select(course, recommendedID: planner.recommended()?.id)
        } else {
            picked = course.id
            planner.goal = course.goal
        }
        refresh()
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        guard let current = course else {
            var views: [UIView] = [
                JejuUI.label("대표 추천 코스 없음", size: 24, weight: .heavy, color: palette.ink, lines: 0),
                JejuUI.label("목표·시간 조건과 마감 여유를 확인해 주세요. 확인되지 않거나 마감이 지난 코스에는 추천 배지를 붙이지 않아요.",
                             size: 13, color: palette.muted, lines: 0),
                JejuUI.label("산행 출발 예정 시각", size: 12, weight: .bold, color: palette.muted),
                startChips(),
                JejuUI.label("다른 코스 고르기", size: 20, weight: .heavy, color: palette.ink),
            ]
            views.append(contentsOf: data.courses.map { courseCard($0, isCurrent: false) })
            return views
        }
        var views: [UIView] = [
            courseHeading(current),
            HallaDesign.entryDetails(planner, course: current),
            embeddedMap(current),
            JejuUI.label("산행 출발 예정 시각", size: 12, weight: .bold, color: palette.muted),
            startChips(),
        ]
        let before = beforeIDs.filter { HallaExtras.resolve($0) != nil }
        let after = afterIDs.filter { HallaExtras.resolve($0) != nil }
        if !before.isEmpty || !after.isEmpty {
            views.append(JejuUI.label("산행 코스는 고정이에요. 추가한 장소만 ≡를 끌어 산행 전이나 하산 후로 옮기거나 뺄 수 있어요.",
                                      size: 12, color: palette.muted, lines: 0))
        }
        views.append(contentsOf: before.enumerated().map { extraRow(id: $0.element, number: $0.offset + 1, isBefore: true) })
        let stages = planner.stages(for: current)
        views.append(contentsOf: stages.enumerated().map { stageRow(number: before.count + $0.offset + 1, stage: $0.element) })
        views.append(contentsOf: after.enumerated().map {
            extraRow(id: $0.element, number: before.count + stages.count + $0.offset + 1, isBefore: false)
        })
        views.append(addPlaces.content(excluding: Set(before + after), palette: palette) { id in
            let add = { [weak self] in
                guard let self else { return }
                self.changeExtra(id, from: self)
            }
            if let place = PlaceCatalog.shared.byID[id] {
                return candidateCard(place: place, add: add)
            }
            guard let entry = HallaExtras.resolve(id) else { return nil }
            return candidateCard(name: entry.title, thumbnail: placeThumbnail(nil, fallback: entry.image),
                                 timing: entry.label, add: add)
        })
        views.append(JejuUI.label("다른 코스 고르기", size: 20, weight: .heavy, color: palette.ink))
        views.append(contentsOf: data.courses.map { courseCard($0, isCurrent: $0.id == current.id) })
        views.append(JejuUI.label("출발 전 한라산탐방 예약시스템에서 당일 통제 여부를 확인해 주세요.",
                                  size: 12, color: palette.muted, lines: 0))
        return views
    }

    private func courseHeading(_ course: HallaCourse) -> UIView {
        let heading = HallaDesign.view("hallaCourseHeading")
        HallaDesign.image(heading, 112, named: course.art)
        HallaDesign.label(heading, 111, course.name)
        return heading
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
        var lines = ["산행 전·하산 후 장소 및 탐방로 대표 위치"]
        if let trailGeometry {
            lines.append(trailGeometry.caption)
            if mapPoints(for: course).contains(where: { $0.role == .after }) {
                lines.append("하산 후에는 같은 탐방로 입구로 복귀해 다음 장소로 이동해요.")
            }
        } else if course.place.trailGeometryStatus != nil {
            lines.append(trailTask != nil ? "탐방로 개요 불러오는 중" : "탐방로 개요 확인 중 · 대표 위치 표시")
        }
        if entranceKey != nil {
            if entranceDirections.loading {
                lines.append("입구 연결 도보 경로 조회 중")
            } else {
                if entranceDirections.lines.contains(where: { $0.subtitle != "직선" }) {
                    let minutes = entranceDirections.minutes.values.reduce(0, +)
                    lines.append("회색 실선: 조회된 입구 도보 구간 약 \(minutes)분")
                }
                if displayedEntranceLines.contains(where: { $0.subtitle == "직선" }) {
                    lines.append("회색 점선: 입구·도로 사이 직선 참고(경로 미확인)")
                }
            }
        }
        if mapPoints(for: course).count > 1 {
            lines.append("산행 전후 \(transferTransport) 이동 · \(directions.summary)")
            if directions.lines.contains(where: { $0.subtitle == "직선" }) {
                lines.append("점선은 실제 길찾기 경로가 아닌 직선 연결입니다.")
            }
            if directions.usesODsay { lines.append("powered by www.ODsay.com") }
        }
        return HallaMapCaption.join(lines + credits)
    }

    private func startChips() -> UIView {
        let row = HallaDesign.view("hallaStartOptions")
        let hours = HallaPlanner.startHours
        HallaDesign.choices(in: row, firstTag: 221,
                            titles: hours.map { String(format: "%02d:00", $0) },
                            selected: hours.firstIndex(of: planner.startHour) ?? -1) { [weak self] index in
            self?.setStart(hours[index])
        }
        return row
    }

    private func stageRow(number: Int, stage: HallaStage) -> UIView {
        let row = HallaDesign.view("hallaStageRow") as! CourseStopRow
        HallaDesign.label(row, 141, "\(number)", color: UIColor(hex: 0x6D3617))
        let badge = row.viewWithTag(141) as! UILabel
        badge.textAlignment = .center
        badge.backgroundColor = UIColor(hex: 0xFFDFC6)
        HallaDesign.image(row, 112, named: stage.art)
        HallaDesign.label(row, 111, stage.name)
        HallaDesign.label(row, 113, stage.note, color: palette.muted)
        HallaDesign.label(row, 142, stage.difficultyText, color: palette.accent)
        row.isAccessibilityElement = true
        row.accessibilityLabel = ["\(number)번 \(stage.name)", stage.note, stage.difficultyText].compactMap { $0 }.joined(separator: ", ")
        return row
    }

    private func extraRow(id: String, number: Int, isBefore: Bool) -> UIView {
        guard let entry = HallaExtras.resolve(id) else { return UIView() }
        let row = CourseStopRow()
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

    func changeExtra(_ id: String, from presenter: UIViewController, completion: @escaping () -> Void = {}) {
        if extraIDs.contains(id) {
            beforeIDs.removeAll { $0 == id }
            afterIDs.removeAll { $0 == id }
            refresh()
            completion()
            return
        }
        guard let entry = HallaExtras.resolve(id) else { return }
        let choice = UIAlertController(title: "코스에 추가", message: entry.title, preferredStyle: .alert)
        for (label, before) in [("산행 전", true), ("하산 후", false)] {
            choice.addAction(UIAlertAction(title: label, style: .default) { [weak self] _ in
                guard let self, !self.extraIDs.contains(id) else { return }
                self.addPlaces.addKeepingPosition {
                    if before { self.beforeIDs.append(id) } else { self.afterIDs.append(id) }
                    self.refresh()
                }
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
