import UIKit

// 같은 탭을 다시 눌러도 전체 필터로 돌아간다.
private final class SavedTabs: UISegmentedControl {
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let previous = selectedSegmentIndex
        super.touchesEnded(touches, with: event)
        if selectedSegmentIndex == previous, let touch = touches.first, bounds.contains(touch.location(in: self)) {
            sendActions(for: .valueChanged)
        }
    }
}

final class SavedViewController: PageViewController {
    @IBOutlet private weak var sortButton: UIButton!
    @IBOutlet private weak var toast: UIButton!
    enum Section { case courses, places }
    var section: Section = .courses
    private var placesTab: Bool { section == .places }
    private var filter = 0
    private var byName = false
    private var expanded: String?
    private var undo: (() -> Void)?
    private var hideTask: Task<Void, Never>?
    private let store = JourneyStore.shared
    private let sand = UIColor(light: UIColor(hex: 0xF2E8D9), dark: UIColor(hex: 0x2A3D49))
    // reload()가 content를 비우기 전에 Saved.storyboard의 버튼 영역을 보관한다.
    private var emptyActions: UIStackView!
    private var showAllButton: UIButton!
    private var browseButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let row = content.viewWithTag(1414) as? UIStackView,
              let showAll = row.arrangedSubviews.first as? UIButton,
              let browse = row.arrangedSubviews.last as? UIButton, showAll !== browse else {
            preconditionFailure("Saved 빈 상태 버튼 연결 확인")
        }
        emptyActions = row
        showAllButton = showAll
        browseButton = browse
        configureAction(showAll, title: "전체 보기") { [weak self] in self?.selectFilter(0) }
        configureAction(browse, title: "발견 보기") { [weak self] in
            guard let self else { return }
            self.go(self.placesTab ? "SAV-VC-001-discover" : "SAV-VC-001-button-2-segue")
        }
        view.backgroundColor = pagePalette.background
        content.spacing = 12
        sortButton.accessibilityLabel = "정렬"
        sortButton.configuration?.preferredSymbolConfigurationForImage = .init(pointSize: 18, weight: .medium)
        sortButton.configuration?.baseBackgroundColor = pagePalette.card
        sortButton.tintColor = pagePalette.ink
        sortButton.layer.cornerRadius = 22
        sortButton.layer.borderColor = pagePalette.line.cgColor
        sortButton.layer.borderWidth = 1
        sortButton.showsMenuAsPrimaryAction = true
        toast.configuration?.baseBackgroundColor = pagePalette.ink
        toast.configuration?.baseForegroundColor = pagePalette.background
        toast.addAction(UIAction { [weak self] _ in
            guard let self, let restore = self.undo else { return }
            self.clearToast()
            restore()
            self.reload()
        }, for: .touchUpInside)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshVisible), name: PlaceCatalog.didChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshVisible), name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @objc private func refreshVisible() {
        if viewIfLoaded?.window != nil { reload() }
    }

    override func viewWillAppear(_ animated: Bool) {
        filter = 0
        expanded = nil
        super.viewWillAppear(animated)
        scrollView.setContentOffset(.zero, animated: false)
    }

    override func goBack() {
        if navigationController?.viewControllers.count == 1,
           let tabs = tabBarController as? JourneyTabBarController,
           tabs.returnFromSavedToCourse() { return }
        super.goBack()
    }

    private func clearToast() {
        hideTask?.cancel()
        toast.isHidden = true
        undo = nil
    }

    private func notify(_ message: String, restore: (() -> Void)? = nil) {
        clearToast()
        undo = restore
        let title = message + (restore == nil ? "" : "   되돌리기")
        toast.configuration?.title = title
        toast.accessibilityLabel = title
        toast.isHidden = false
        UIAccessibility.post(notification: .announcement, argument: title)
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { self?.clearToast() }
        }
    }

    private var sortTitle: String {
        if byName { return "이름순" }
        return placesTab ? "최근 좋아요순" : "최근 저장순"
    }

    private func sortMenu() -> UIMenu {
        let titles = [placesTab ? "최근 좋아요순" : "최근 저장순", "이름순"]
        return UIMenu(children: titles.enumerated().map { i, title in
            UIAction(title: title, state: (i == 1) == byName ? .on : .off) { [weak self] _ in
                guard let self else { return }
                self.byName = i == 1
                self.expanded = nil
                self.reload()
                if self.undo == nil { self.notify(self.sortTitle) }
            }
        })
    }

    override func buildContent() -> [UIView] {
        sortButton.menu = sortMenu()
        sortButton.accessibilityValue = sortTitle
        let courses = store.courses
        let places = store.ids(.favorite)
        let tabs = SavedTabs(items: ["코스 \(courses.count)", "장소 \(places.count)"])
        tabs.selectedSegmentIndex = placesTab ? 1 : 0
        tabs.backgroundColor = sand
        tabs.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 16, weight: .heavy)], for: .normal)
        tabs.setTitleTextAttributes([.foregroundColor: pagePalette.ink], for: .selected)
        tabs.selectedSegmentTintColor = pagePalette.card
        tabs.heightAnchor.constraint(equalToConstant: 48).isActive = true
        tabs.addAction(UIAction { [weak self, weak tabs] _ in
            if self?.undo == nil { self?.clearToast() }
            self?.section = tabs?.selectedSegmentIndex == 1 ? .places : .courses
            self?.selectFilter(0)
        }, for: .valueChanged)
        var views: [UIView] = [heading("저장"), tabs, chips()]
        let sortStatus = UILabel()
        sortStatus.text = "정렬: \(sortTitle)"
        sortStatus.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12), maximumPointSize: 18)
        sortStatus.numberOfLines = 0
        sortStatus.adjustsFontForContentSizeCategory = true
        sortStatus.textColor = pagePalette.ink
        sortStatus.textAlignment = .right
        views.append(sortStatus)
        if let error = store.errorMessage { views.append(bodyText(error)) }
        if placesTab {
            let theme = filter == 0 ? nil : TravelPreference.allCases[filter - 1]
            var rows = places.reversed().compactMap { id -> (name: String, card: UIView)? in
                guard let place = PlaceCatalog.shared.byID[id], theme?.matches(place) ?? true else { return nil }
                return (place.name, placeCard(place))
            }
            if byName { rows.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
            if rows.isEmpty { views.append(empty(filtered: !places.isEmpty)) }
            if !rows.isEmpty { views.append(JejuUI.stack(.vertical, spacing: 16, AdaptiveCardRow.rows(rows.map(\.card)))) }
        } else {
            let modes = ["", "mood", "weather", "hallasan"]
            var rows = courses.filter { item in
                filter == 0 || (item.mode == "itinerary" ? "mood" : item.mode) == modes[filter]
            }
            if byName {
                rows = rows.reversed().sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            } else {
                rows = SavedCourses.recentFirst(rows)
            }
            if !rows.contains(where: { $0.key == expanded }) { expanded = rows.first?.key }
            if rows.isEmpty { views.append(empty(filtered: !courses.isEmpty)) }
            if !rows.isEmpty { views.append(JejuUI.stack(.vertical, spacing: 16, rows.map(courseCard))) }
        }
        // 기존에 담아 둔 일정은 저장한 코스와 별도로 유지한다.
        let itinerary = PlaceCatalog.shared.resolve(store.ids(.itinerary))
        if !placesTab && !itinerary.isEmpty {
            views.append(heading("내 일정 \(itinerary.count)", size: 19))
            for place in itinerary {
                let minus = icon("minus.circle", label: place.name + " 일정에서 빼기")
                minus.addAction(UIAction { [weak self] _ in
                    self?.store.toggle(.itinerary, id: place.id)
                    self?.reload()
                }, for: .touchUpInside)
                let itineraryRow = JejuUI.stack(.horizontal, spacing: 8, [bodyText(place.name), minus])
                itineraryRow.alignment = .center
                views.append(cardContainer(itineraryRow, padding: 13))
            }
            views.append(action("담은 순서로 코스 보기") { [weak self] in
                let route = UIStoryboard(name: "Course", bundle: nil).instantiateViewController(withIdentifier: "localCourse") as! LocalCourseViewController
                route.itineraryIDs = itinerary.map(\.id)
                self?.navigationController?.pushViewController(route, animated: true)
            })
        }
        return views
    }

    private func selectFilter(_ index: Int) {
        filter = index
        expanded = nil
        reload()
        scrollView.setContentOffset(.zero, animated: false)
    }

    private func chips() -> UIView {
        let labels = placesTab ? ["전체", "맛집", "웰니스", "액티비티", "문화"] : ["전체", "로컬 무드", "날씨", "한라산"]
        let buttons = labels.enumerated().map { i, title in
            let button = action(title) { [weak self] in self?.selectFilter(i) }
            button.configuration?.cornerStyle = .capsule
            button.configuration?.baseBackgroundColor = i == filter ? FlowPalette.warm.accent : sand
            button.configuration?.baseForegroundColor = i == filter ? .white : pagePalette.ink
            button.configuration?.contentInsets = .init(top: 6, leading: 12, bottom: 6, trailing: 12)
            // 선택은 배경색과 접근성 상태로 표시해 제목의 위치와 너비를 유지한다.
            button.configuration?.image = nil
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            if i == filter { button.accessibilityTraits.insert(.selected) }
            return button
        }
        let row = JejuUI.stack(.horizontal, spacing: 8, buttons)
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(row)
        let guide = scroll.contentLayoutGuide
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: guide.leadingAnchor), row.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            row.topAnchor.constraint(equalTo: guide.topAnchor), row.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 44)
        ])
        let selectedButton = buttons[filter]
        DispatchQueue.main.async { [weak scroll, weak selectedButton] in
            guard let scroll, let selectedButton, scroll.window != nil else { return }
            scroll.window?.layoutIfNeeded()
            scroll.scrollRectToVisible(selectedButton.convert(selectedButton.bounds, to: scroll), animated: false)
        }
        return scroll
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        configureAction(button, title: title, perform: perform)
        return button
    }

    private func configureAction(_ button: UIButton, title: String, perform: @escaping () -> Void) {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = sand
        config.baseForegroundColor = pagePalette.ink
        config.cornerStyle = .large
        config.title = title
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = .systemFont(ofSize: 15, weight: .bold)
            return out
        }
        button.configuration = config
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.addAction(UIAction { _ in perform() }, for: .touchUpInside)
    }

    private func icon(_ symbol: String, label: String) -> UIButton {
        let button = UIButton(type: .system)
        button.tintColor = pagePalette.ink
        button.accessibilityLabel = label
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func photo(_ asset: String, size: CGFloat = 64) -> UIImageView {
        let view = UIImageView(image: UIImage(named: asset))
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = size > 80 ? size / 2 : 14
        view.widthAnchor.constraint(equalToConstant: size).isActive = true
        view.heightAnchor.constraint(equalToConstant: size).isActive = true
        return view
    }

    private func empty(filtered: Bool) -> UIView {
        let title = heading(placesTab ? "아직 저장한 장소가 없어요" : "아직 저장한 코스가 없어요", size: 21)
        let hint = bodyText(placesTab ? "발견에서 ♡를 눌러 장소를 모아 보세요." : "마음에 드는 코스를 만들어 저장해 보세요.")
        showAllButton.isHidden = !filtered
        browseButton.configuration?.title = placesTab ? "발견 보기" : "코스 만들기"
        if filtered {
            title.text = placesTab ? "이 카테고리에 좋아요한 장소가 없어요" : "이 흐름에는 아직 저장한 코스가 없어요"
            title.numberOfLines = 0
            hint.text = placesTab ? "다른 카테고리를 선택해 보세요." : "다른 흐름을 보거나 새 코스를 만들어 저장해 보세요."
        }
        browseButton.configuration?.baseBackgroundColor = UIColor(hex: 0xFFA668)
        browseButton.configuration?.contentInsets = .init(top: 12, leading: 24, bottom: 12, trailing: 24)
        title.textAlignment = .center
        hint.textAlignment = .center
        let stack = JejuUI.stack(.vertical, spacing: 14, [photo(placesTab ? "ArtFood" : "ArtCoast", size: 138), title, hint, emptyActions])
        stack.alignment = .center
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins.top = 54
        return stack
    }

    private func row(_ image: UIImageView, title: String, lines: [UIView], accessory: UIButton, tap: @escaping () -> Void) -> UIView {
        let text = JejuUI.stack(.vertical, spacing: 5, [heading(title, size: 17)] + lines)
        let main = JejuUI.stack(.horizontal, spacing: 12, [image, text])
        main.alignment = .center
        let button = UIButton(type: .custom)
        button.accessibilityLabel = title
        button.addAction(UIAction { _ in tap() }, for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        main.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: main.leadingAnchor), button.trailingAnchor.constraint(equalTo: main.trailingAnchor),
            button.topAnchor.constraint(equalTo: main.topAnchor), button.bottomAnchor.constraint(equalTo: main.bottomAnchor)
        ])
        let stack = JejuUI.stack(.horizontal, spacing: 4, [main, accessory])
        stack.alignment = .center
        return stack
    }

    private func badge(_ title: String, warm: Bool, details: String? = nil) -> UIView {
        let tag = PaddedLabel(text: title, size: 12, weight: .bold,
                              color: UIColor(hex: warm ? 0x8F3C14 : 0x265B42),
                              background: UIColor(hex: warm ? 0xFFE5CF : 0xDBEFDF))
        let info = details.map { bodyText($0, size: 12) }
        info?.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = JejuUI.stack(.horizontal, spacing: 6, [tag, info ?? UIView()])
        row.alignment = .center
        return row
    }

    private func courseCard(_ item: SavedCourse) -> UIView {
        let halla = item.halla.flatMap { saved in CatalogHallaData().course(saved.courseID) }
        let image = photo(halla?.art ?? "ArtCoast")
        if let first = PlaceCatalog.shared.resolve(item.ids).first { PlacePhoto.show(first, in: image) }
        let more = icon("ellipsis", label: item.displayTitle + " 편집")
        more.showsMenuAsPrimaryAction = true
        more.menu = UIMenu(children: [
            UIAction(title: "이름 바꾸기", image: UIImage(systemName: "pencil")) { [weak self] _ in self?.rename(item) },
            UIAction(title: "원본 편집", image: UIImage(systemName: "slider.horizontal.3")) { [weak self] _ in self?.open(item, departing: false) },
            UIAction(title: "복제해서 편집", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in self?.duplicate(item) },
            UIAction(title: "삭제", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in self?.delete(item) }
        ])
        let mode = item.halla != nil ? "한라산" : item.mode == "weather" ? "날씨 · " + CoursePlan(key: item.weatherPlan).displayName : "로컬 무드"
        let category = badge(mode, warm: item.mode != "weather", details: item.courseDetails)
        let top = row(image, title: item.displayTitle, lines: [category], accessory: more) { [weak self] in
            self?.expanded = item.key
            self?.reload()
        }
        var components = [top]
        let warnings = item.departureWarnings(at: .now)
        if !warnings.isEmpty {
            let message = (["지금 출발 시 · 예상 운영시간 안내"] + warnings).joined(separator: "\n")
            components.append(JejuUI.label(message, size: 13, weight: .semibold, color: pagePalette.ink, lines: 0))
        }
        let open = expanded == item.key
        if open {
            let depart = action("이 코스로 출발") { [weak self] in self?.open(item, departing: true) }
            let edit = action("지도에서 보기") { [weak self] in self?.open(item, departing: false, preview: true) }
            depart.isEnabled = halla != nil || !item.availableIDs.isEmpty
            edit.isEnabled = depart.isEnabled
            components.append(JejuUI.stack(.horizontal, spacing: 8, [depart, edit]).distributed())
        }
        let card = cardContainer(JejuUI.stack(.vertical, spacing: 12, components), padding: 13, radius: 20)
        card.layer.borderColor = (open ? pagePalette.accent.withAlphaComponent(0.45) : pagePalette.line).cgColor
        return card
    }

    private func rename(_ item: SavedCourse) {
        let dialog = UIAlertController(title: "이름 바꾸기", message: nil, preferredStyle: .alert)
        dialog.addTextField { $0.text = item.displayTitle }
        dialog.addAction(UIAlertAction(title: "취소", style: .cancel))
        dialog.addAction(UIAlertAction(title: "저장", style: .default) { [weak self, weak dialog] _ in
            guard let self, let name = dialog?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else { return }
            var renamed = item
            renamed.title = name
            if !self.store.saveCourse(renamed) { self.notify("이름을 저장하지 못했어요") }
            self.reload()
        })
        present(dialog, animated: true)
    }

    private func duplicate(_ item: SavedCourse) {
        var copy = item
        copy.key = UUID().uuidString
        copy.title = item.displayTitle + " 복사본"
        copy.savedAt = nil
        SavedCourses.save(copy, from: self) { [weak self] in
            self?.reload()
            self?.open(copy, departing: false)
        }
    }

    // 자동 추천은 선택 ID가 없으므로 한라산 화면과 같은 조건으로 현재 코스를 확인한다.
    private func isCurrentHallaCourse(_ hike: HallaSaved) -> Bool {
        guard HallaSelection.startHour == hike.startHour else { return false }
        if let picked = HallaSelection.pickedCourseID {
            return picked == hike.courseID
        }
        var planner = HallaPlanner(data: CatalogHallaData(), goal: HallaSelection.goal, startHour: hike.startHour)
        HallaDesign.configureRecommendations(&planner)
        return planner.recommended()?.id == hike.courseID
    }

    // 저장본과 산행 전후 장소까지 일치하는 편집본만 정리한다. 같은 코스의 복사본이 남아 있으면 유지한다.
    private func clearMatchingHallaDraft(_ item: SavedCourse) -> HallaSaved? {
        guard let hike = item.halla,
              isCurrentHallaCourse(hike),
              (item.departureMinutes ?? hike.startHour * 60) == hike.startHour * 60,
              HallaSelection.before == hike.before, HallaSelection.after == hike.after,
              !store.courses.contains(where: { $0.matchesRoute(item) }) else { return nil }

        HallaSelection.before = []
        HallaSelection.after = []
        return hike
    }

    private func delete(_ item: SavedCourse) {
        store.removeCourse(item)
        guard store.errorMessage == nil, !store.courses.contains(where: { $0.key == item.key }) else {
            notify("삭제하지 못했어요")
            return
        }
        let cleared = clearMatchingHallaDraft(item)
        reload()
        notify("삭제했어요 ·") { [weak self] in
            guard let self else { return }
            guard self.store.saveCourse(item, restoring: true) else {
                self.notify("복원하지 못했어요")
                return
            }
            // 되돌리기 전에 다른 산행을 선택하거나 장소를 새로 담았다면 덮어쓰지 않는다.
            if let cleared, self.isCurrentHallaCourse(cleared),
               HallaSelection.before.isEmpty, HallaSelection.after.isEmpty {
                HallaSelection.before = cleared.before
                HallaSelection.after = cleared.after
            }
            self.expanded = item.key
        }
    }

    private func open(_ item: SavedCourse, departing: Bool, preview: Bool = false) {
        guard let screen = Self.courseScreen(for: item, departing: departing) else {
            notify("방문할 수 있는 장소가 없어요")
            return
        }
        if preview {
            (screen as? RouteFlowViewController)?.startWithMap()
            (screen as? HallasanCourseViewController)?.startWithMap()
        }
        navigationController?.pushViewController(screen, animated: true)
    }

    static func courseScreen(for item: SavedCourse, departing: Bool) -> UIViewController? {
        if item.halla != nil {
            let screen = UIStoryboard(name: "Hallasan", bundle: nil).instantiateViewController(withIdentifier: "hallaCourse") as! HallasanCourseViewController
            screen.restore(item, departing: departing)
            return screen
        } else {
            guard !item.availableIDs.isEmpty else { return nil }
            let id = item.mode == "weather" ? "weatherCourse" : "localCourse"
            let screen = UIStoryboard(name: "Course", bundle: nil).instantiateViewController(withIdentifier: id) as! RouteFlowViewController
            screen.restore(item, departing: departing)
            return screen
        }
    }

    private func placeCard(_ place: Place) -> UIView {
        let image = photo("ArtCoast")
        PlacePhoto.show(place, in: image)
        let theme = TravelPreference.allCases.first { $0.matches(place) }
        let info = [badge(theme?.title ?? place.categoryName, warm: theme == .food),
                    bodyText(place.indoorLabel + " · " + place.visitLabel, size: 13)]
        return favoriteCard(place.id, image: image, name: place.name, info: info,
                            show: { [weak self] in self?.showPlace(place) },
                            add: { [weak self] in self?.addPlace(place) })
    }

    private func favoriteCard(_ id: String, image: UIImageView, name: String, info: [UIView],
                              show: @escaping () -> Void, add: @escaping () -> Void) -> UIView {
        let heart = icon("heart.fill", label: name + " 좋아요 취소")
        heart.tintColor = pagePalette.highlight
        heart.addAction(UIAction { [weak self] _ in self?.unlike(id) }, for: .touchUpInside)
        let top = row(image, title: name, lines: info, accessory: heart, tap: show)
        let addButton = JejuUI.placeButton("코스에 추가", primary: true, action: add)
        let delete = JejuUI.placeButton("삭제", primary: false) { [weak self] in self?.unlike(id) }
        delete.accessibilityLabel = name + " 저장 목록에서 삭제"
        let actions = JejuUI.stack(.horizontal, spacing: 8, [addButton, delete]).distributed()
        return cardContainer(JejuUI.stack(.vertical, spacing: 12, [top, actions]), padding: 13)
    }

    private func unlike(_ id: String) {
        guard store.ids(.favorite).contains(id) else { return }
        store.toggle(.favorite, id: id)
        reload()
        if store.errorMessage != nil { notify("저장하지 못했어요"); return }
        notify("저장한 장소에서 삭제했어요 ·") { [weak self] in
            guard let self, !self.store.ids(.favorite).contains(id) else { return }
            self.store.toggle(.favorite, id: id)
        }
    }

    private func showPlace(_ place: Place) {
        guard let sheet = UIStoryboard(name: "Discover", bundle: nil)
            .instantiateViewController(withIdentifier: "recommendation") as? RecommendationViewController else { return }
        sheet.entry = place
        sheet.modalPresentationStyle = .formSheet
        sheet.preferredContentSize = CGSize(width: 490, height: 720)
        sheet.addFromSaved = { [weak self] in self?.addPlace(place) }
        sheet.changed = { [weak self] in self?.reload() }
        present(sheet, animated: true)
    }

    private func addPlace(_ place: Place) {
        let stacks = tabBarController?.viewControllers?.compactMap { $0 as? UINavigationController } ?? []
        let active = stacks.filter { $0 !== navigationController }.flatMap(\.viewControllers)
        if active.contains(where: { $0 is HallasanCourseViewController }) {
            let dialog = UIAlertController(title: "한라산 코스에 추가", message: place.name, preferredStyle: .alert)
            for before in [true, false] {
                dialog.addAction(UIAlertAction(title: before ? "산행 전" : "하산 후", style: .default) { [weak self] _ in
                    HallaSelection.before.removeAll { $0 == place.id }
                    HallaSelection.after.removeAll { $0 == place.id }
                    if before { HallaSelection.before.append(place.id) } else { HallaSelection.after.append(place.id) }
                    self?.notify("코스에 추가했어요")
                })
            }
            dialog.addAction(UIAlertAction(title: "취소", style: .cancel))
            present(dialog, animated: true)
            return
        }
        guard let route = active.compactMap({ $0 as? RouteFlowViewController }).last else {
            notify("먼저 코스를 만들어 주세요")
            return
        }
        guard !route.ids.contains(place.id) else { notify("이미 코스에 있는 장소예요"); return }
        route.replacePlaceIDs(with: route.ids + [place.id])
        notify("코스에 추가했어요")
    }
}

extension SavedCourse {
    /// 저장 시각과 무관하게 ‘이 코스로 출발’을 지금 눌렀을 때의 일정을 확인한다.
    func departureWarnings(at now: Date) -> [String] {
        guard halla == nil, mode != "hallasan" else { return [] }
        let day = OpeningHoursWarning.jejuCalendar.startOfDay(for: now)
        let schedule = JejuSample.schedule(ids: ids, transport: transport,
                                           start: Self.minute(of: now), origin: origin)
        return schedule.stops.compactMap { stop in
            guard let warning = stop.openingWarning(on: day, includeClosingSoon: true),
                  warning != .unverified else { return nil }
            return "⚠︎ \(stop.place.name) · \(JejuSample.clockText(stop.arrive)) 도착 예상 · \(warning.text)"
        }
    }
}
