import UIKit
import MapKit

/// 한라산 코스 화면(`hcourse`). 고른 코스의 지도와 일정을 보여 주고, 출발 시각과 코스를 바꿀 수 있다.
final class HallasanCourseViewController: ImmersiveFlowViewController {
    private let data: HallaDataSource = CatalogHallaData()
    private var planner: HallaPlanner

    @IBOutlet private weak var creditLabel: UILabel!
    @IBOutlet private weak var backgroundMap: CourseMapView!
    @IBOutlet private weak var recenterButton: UIButton!

    required init?(coder: NSCoder) {
        planner = HallaPlanner(data: CatalogHallaData(), goal: HallaSelection.goal, startHour: HallaSelection.startHour)
        super.init(coder: coder)
    }

    override var palette: FlowPalette { .warm }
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
        return HallaSelection.pickedCourseID.flatMap(planner.course) ?? planner.recommended()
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
        creditLabel.numberOfLines = 0
        recenterButton.accessibilityLabel = "지도 중심으로"
        recenterButton.addAction(UIAction { [weak self] _ in self?.backgroundMap.recenterOnCourse() }, for: .touchUpInside)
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
    }

    override func reloadSheet() {
        stopReorder.cancel()
        super.reloadSheet()
    }

    private func toast(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        showToast(message, actionTitle: actionTitle, action: action, bottomOffset: Self.toastOffset)
    }

    private func refresh() {
        guard isViewLoaded else { return }
        planner.date = Date()
        titleLabel.text = course?.name ?? "한라산 탐방로"
        creditLabel.text = course?.mapCredit
        backgroundMap.showStops(course?.mapStops ?? [])
        recenterButton.isEnabled = course != nil
        sheet.footerButton.isEnabled = course != nil
        trailingButton.isEnabled = course != nil
        updateSavedButton()
        reloadSheet()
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
            HallaSelection.select(course)
            planner.goal = course.goal
        } else {
            picked = course.id
        }
        refresh()
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        guard let current = course else {
            return [JejuUI.label("탐방로 정보를 확인할 수 없어요.", size: 16, color: palette.ink, lines: 0)]
        }
        var views: [UIView] = [
            JejuUI.label(current.name, size: 28, weight: .heavy, color: palette.ink, lines: 0),
            HallaUI.entryBanners(planner, course: current),
            embeddedMap(current),
            JejuUI.label(current.mapCredit, size: 12, color: palette.muted, lines: 0),
            JejuUI.label("출발 예정 시각", size: 12, weight: .bold, color: palette.muted),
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
        if let difficulty = HallaUI.sectionDifficulty(for: current, palette: palette) { views.append(difficulty) }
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
        let recommended = planner.recommended()
        views.append(contentsOf: data.courses.map { courseCard($0, isRecommended: $0.id == recommended?.id, isCurrent: $0.id == current.id) })
        views.append(JejuUI.label("출발 전 한라산탐방 예약시스템에서 당일 통제 여부를 확인해 주세요.",
                                  size: 12, color: palette.muted, lines: 0))
        return views
    }

    private func embeddedMap(_ course: HallaCourse) -> UIView {
        let map = CourseMapView()
        map.layer.cornerRadius = 18
        map.clipsToBounds = true
        map.showStops(course.mapStops)
        map.heightAnchor.constraint(equalToConstant: 210).isActive = true
        return map
    }

    private func startChips() -> UIView {
        let buttons = HallaPlanner.startHours.map { hour -> UIView in
            let button = OptionButton(title: String(format: "%02d:00", hour), palette: palette)
            button.isSelected = planner.startHour == hour
            button.addAction(UIAction { [weak self] _ in self?.setStart(hour) }, for: .touchUpInside)
            return button
        }
        return JejuUI.stack(.horizontal, spacing: 6, buttons).distributed()
    }

    private func stageRow(number: Int, stage: HallaStage) -> UIView {
        let row = CourseStopRow()
        row.backgroundColor = UIColor(hex: 0xE3F1F0)
        row.layer.cornerRadius = 16
        row.layer.borderWidth = 1
        row.layer.borderColor = palette.line.cgColor
        row.isAccessibilityElement = true
        row.accessibilityLabel = "\(number)번 \(stage.name), \(stage.note)"

        let badge = JejuUI.label("\(number)", size: 14, weight: .heavy, color: UIColor(hex: 0x8F3C14))
        badge.textAlignment = .center
        badge.backgroundColor = UIColor(hex: 0xFFE3CF)
        badge.layer.cornerRadius = 14
        badge.layer.borderWidth = 1.5
        badge.layer.borderColor = UIColor(hex: 0xB84A14).cgColor
        badge.clipsToBounds = true

        let image = UIImageView(image: UIImage(named: stage.art))
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        image.translatesAutoresizingMaskIntoConstraints = false

        let name = JejuUI.label(stage.name, size: 16, weight: .heavy, color: palette.ink, lines: 0)
        let note = JejuUI.label(stage.note, size: 12, color: palette.muted, lines: 0)
        let content = JejuUI.stack(.horizontal, spacing: 10, [badge, image, JejuUI.stack(.vertical, spacing: 3, [name, note])])
        content.alignment = .center
        row.addSubview(content)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28),
            image.widthAnchor.constraint(equalToConstant: 64), image.heightAnchor.constraint(equalToConstant: 52),
            content.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            content.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),
            content.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
        ])
        return row
    }

    // MARK: 산행 전·하산 후 장소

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

    private func courseCard(_ item: HallaCourse, isRecommended: Bool, isCurrent: Bool) -> UIView {
        let card = UIControl()
        card.backgroundColor = palette.card
        card.layer.cornerRadius = 18
        card.layer.borderWidth = isCurrent ? 2 : 1
        card.layer.borderColor = (isCurrent ? palette.accent : palette.line).cgColor
        card.accessibilityLabel = "\(item.name)\(isRecommended ? ", 추천" : "")\(isCurrent ? ", 선택됨" : "")"
        card.accessibilityTraits = isCurrent ? [.button, .selected] : .button

        let thumb = UIImageView(image: UIImage(named: item.art))
        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.layer.cornerRadius = 8
        thumb.isUserInteractionEnabled = false
        thumb.translatesAutoresizingMaskIntoConstraints = false
        thumb.widthAnchor.constraint(equalToConstant: 40).isActive = true
        thumb.heightAnchor.constraint(equalToConstant: 40).isActive = true

        let name = JejuUI.label(item.name, size: 17, weight: .heavy, color: palette.ink)
        var headViews: [UIView] = [thumb, name]
        if isRecommended {
            headViews.append(PaddedLabel(text: "추천", size: 11, weight: .heavy, color: UIColor(hex: 0x8F3C14), background: UIColor(hex: 0xFFEBDD)))
        }
        headViews.append(UIView())
        let head = JejuUI.stack(.horizontal, spacing: 8, headViews)
        head.alignment = .center

        let column = JejuUI.stack(.vertical, spacing: 8, [
            head,
            JejuUI.label(item.summary, size: 13, color: palette.muted, lines: 0),
            HallaUI.tags(for: item, includesType: false),
            HallaUI.entryBanners(planner, course: item),
        ])
        column.isUserInteractionEnabled = false
        card.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
        ])
        card.addAction(UIAction { [weak self] _ in self?.preview(item) }, for: .touchUpInside)
        return card
    }

    private func preview(_ item: HallaCourse) {
        let controller = HallaCoursePreviewViewController(course: item, planner: planner, palette: palette,
                                                          isChosen: item.id == course?.id) { [weak self] in self?.choose(item) }
        present(controller, animated: true)
    }
}
