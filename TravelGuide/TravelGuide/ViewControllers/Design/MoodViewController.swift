import UIKit

/// 발견 탭의 첫 화면. 큰 사진으로 오늘 어울리는 장소를 보여 주고, 시트에서 여행 조건과 맞춤 코스를 고른다.
final class MoodViewController: DiscoverySheetViewController {
    private enum Segue {
        static let course = "DIS-VC-001-button-1-segue"
        static let discover = "DIS-VC-001-button-2-segue"
        static let detail = "DIS-VC-001-button-3-segue"
        static let themes = "DIS-VC-001-button-4-segue"
    }

    private var featureIndex = 0
    private var featureContext: JejuSample.DiscoveryContext?
    private var featureRegion: TravelRegion?
    private var features: [Place] = []
    private var recentStops: Set<String> = []
    private var showsConditions = false
    private var displayedProposal: (conditions: Conditions, ids: [String], revision: UUID)?
    private var photoTask: Task<Void, Never>?
    private var isActivePace: Bool {
        get { JourneyDefaults.isActive }
        set { JourneyDefaults.isActive = newValue }
    }
    private var hours: Int {
        get { JourneyDefaults.hours }
        set { JourneyDefaults.hours = newValue }
    }
    override var hasEditedStops: Bool { editedCourse != nil }
    private var mapTransport: String?
    private var transport: String {
        if let mapTransport { return mapTransport }
        return OnboardingStore.transport == "대중교통" ? "버스" : OnboardingStore.transport
    }
    private var origin: SavedCourse.Origin {
        let coordinate = TripStartStore.resolved.coordinate
        return .init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
    // 같은 여행 조건에서 발견 목록을 오갈 때만 직접 편집한 순서를 유지한다.
    private struct Conditions: Equatable {
        let active: Bool
        let hours: Int
        let transport: String
        let origin: SavedCourse.Origin
        let preferences: Set<TravelPreference>
    }
    private var conditions: Conditions {
        Conditions(active: isActivePace, hours: hours, transport: transport,
                   origin: origin, preferences: TravelPreference.selected)
    }
    private var editedCourse: (conditions: Conditions, ids: [String])?

    // 추가 후 제거하거나 순서를 되돌린 경우에는 최초 제안을 그대로 사용한다.
    private func updateEdits(_ ids: [String], for context: Conditions) {
        if let displayedProposal, displayedProposal.conditions == context, displayedProposal.ids == ids {
            editedCourse = nil
        } else {
            editedCourse = (context, ids)
        }
    }

    private func proposedPlaceIDs(at departure: Date) -> [String] {
        if let editedCourse, editedCourse.conditions == conditions { return editedCourse.ids }
        editedCourse = nil
        let revision = PlaceCatalog.shared.revision
        if let displayedProposal, displayedProposal.conditions == conditions, displayedProposal.revision == revision {
            return displayedProposal.ids
        }
        recentStops.removeAll()
        let ids = JejuSample.proposal(active: isActivePace, hours: hours, transport: transport,
                            preferences: TravelPreference.selected, origin: origin, departingAt: departure, diversifyMood: true)
        displayedProposal = (conditions, ids, revision)
        return ids
    }

    @IBOutlet private weak var nameLabel: UILabel!
    @IBOutlet private weak var minutesLabel: UILabel!
    @IBOutlet private weak var photoInfo: UIStackView!

    override var palette: FlowPalette { .warm }
    override var showsSheetTabBar: Bool { false }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("arrow.clockwise", "코스 다시 추천") }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if restoreDiscoveryIfNeeded() { return }
        applyFeature(animated: false)
        showEditor()
    }

    // 서버의 같은 대분류에도 서로 다른 풍경이 있어 제목과 사진을 함께 고른다.
    private func feature(for place: Place) -> (title: String, photos: [String], fallback: String) {
        switch place.category {
        case "beach" where place.moodTags.contains("노을 감상에 좋음") || place.moodTags.contains("sunset"):
            return ("바다 위로 번지는 노을", ["sunset-1", "sunset-3"], "ThemeSunset")
        case "beach":
            return ("파도 소리 따라 걷는 해안길", ["activity-2", "day-2", "nature-1"], "ThemeCoast")
        case "park", "walkingTrail":
            return ("초록 바람이 머무는 마을 숲", ["activity-3", "morning-2"], "ThemeGrove")
        case "cafe":
            return ("향긋한 커피 한 잔의 여유", ["food-2"], "ThemeCafe")
        case "restaurant":
            return ("제주의 맛을 한 상 가득", ["food-1"], "ArtFood")
        case "museum":
            return ("제주의 이야기를 만나요", ["culture-2"], "ArtGallery")
        default:
            return (place.locality, [], place.art)
        }
    }

    private func applyFeature(animated: Bool) {
        let start = TripStartStore.resolved
        let context = JejuSample.DiscoveryContext()
        if featureContext != context || featureRegion != start.region {
            features = JejuSample.moodFeatures(start: start, preferences: context.preferences)
            featureContext = context
            featureRegion = start.region
            featureIndex = 0
        }
        guard !features.isEmpty else { return }
        let excluded = Set(proposedPlaceIDs(at: .now))
        featureIndex %= features.count
        for _ in features.indices {
            if !excluded.contains(features[featureIndex].id) { break }
            featureIndex = (featureIndex + 1) % features.count
        }
        let place = features[featureIndex]
        let feature = feature(for: place)
        let update = {
            self.photoTask?.cancel()
            self.photoTask = TravelBackground.showMood(feature.photos, in: self.backgroundImageView,
                                                       fallback: feature.fallback)
            self.eyebrowLabel?.text = TripStartStore.current?.source == .gps ? "로컬 무드 · 현재 위치" : "로컬 무드 · 제주 현지 위치 기반"
            self.titleLabel.text = feature.title
            self.nameLabel.text = place.name
            let minutes = JejuSample.totalMinutes(ids: [place.id], transport: "자동차", origin: self.origin)
            self.minutesLabel.text = "\(place.moodLocation) · 차로 \(minutes)분"
        }
        if animated {
            UIView.transition(with: view, duration: 0.3, options: .transitionCrossDissolve, animations: update)
        } else {
            update()
        }
    }

    override func trailingTapped() {
        let current = proposedPlaceIDs(at: .now)
        guard editedCourse != nil else { recommendAgain(current); return }

        let alert = UIAlertController(title: "코스를 다시 추천할까요?",
                                      message: "직접 편집한 장소와 순서가 바뀌어요. 저장한 코스는 그대로 남아요.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "유지하기", style: .cancel))
        alert.addAction(UIAlertAction(title: "다시 추천", style: .destructive) { [weak self] _ in
            self?.recommendAgain(current)
        })
        present(alert, animated: true)
    }

    private func recommendAgain(_ current: [String]) {
        func proposal(skipping ids: Set<String>) -> [String] {
            JejuSample.proposal(active: isActivePace, hours: hours, transport: transport,
                                preferences: TravelPreference.selected, origin: origin,
                                departingAt: .now, excluding: ids, diversifyMood: true)
        }
        recentStops.formUnion(current)
        var next = proposal(skipping: recentStops)
        if next.isEmpty, recentStops != Set(current) {
            recentStops = Set(current)
            next = proposal(skipping: recentStops)
        }
        if !next.isEmpty {
            editedCourse = nil
            displayedProposal = (conditions, next, PlaceCatalog.shared.revision)
        }
        featureIndex += 1
        applyFeature(animated: true)
        refreshRecommendations(message: next.isEmpty ? "지금 조건에 맞는 다른 코스가 없어요." : "새 코스를 추천했어요.")
    }

    override func goBack() {
        if let tabs = tabBarController as? JourneyTabBarController, tabs.returnFromDiscoverToHallasan() { return }
        super.goBack()
    }

    override func editStops(_ ids: [String]) {
        updateEdits(ids, for: conditions)
        reloadSheet()
    }

    override func openMorePlaces() { go(Segue.discover) }
    override func openStop(_ place: Place) { performSegue(withIdentifier: Segue.detail, sender: place) }

    private var draft: SavedCourse {
        let ids = proposedPlaceIDs(at: .now)
        let minutes = JejuSample.totalMinutes(ids: ids, transport: transport, origin: origin)
        return SavedCourse(key: UUID().uuidString, title: "제주 맞춤 코스", mode: "mood",
                                       transport: transport, ids: ids, departureMinutes: SavedCourse.currentMinute,
                                       travelMinutes: minutes, origin: origin)
    }

    override func primaryTapped() { saveRecommendation(draft) }

    private func showMap() {
        let departure = Date()
        let ids = proposedPlaceIDs(at: departure)
        guard !ids.isEmpty else {
            reloadSheet()
            return
        }
        performSegue(withIdentifier: Segue.course, sender: (ids: ids, departure: departure))
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if isWalkUnavailable { displayedProposal?.ids = [] }
        super.prepare(for: segue, sender: sender)
        if let detail = segue.destination as? RainyDetailViewController, let place = sender as? Place {
            let current = conditions
            let ids = proposedPlaceIDs(at: .now)
            openingDiscoveryDetail(detail)
            detail.place = place
            detail.draftIDs = ids
            detail.onDraftChange = { [weak self] updated in
                self?.updateEdits(updated, for: current)
                self?.reloadAfterDraftChange()
            }
            return
        }
        if let list = segue.destination as? DiscoverListViewController {
            let current = conditions
            list.editingMood = self
            list.moodIDs = proposedPlaceIDs(at: Date())
            list.onMoodChange = { [weak self] ids in
                self?.updateEdits(ids, for: current)
            }
            list.moodOrigin = current.origin
            list.moodTransport = current.transport
            return
        }
        guard segue.identifier == Segue.course,
              let course = segue.destination as? LocalCourseViewController,
              let draft = sender as? (ids: [String], departure: Date) else { return }
        let current = conditions
        course.onMoodEdit = { [weak self] ids, transport in
            guard let self, self.origin == current.origin else { return }
            self.mapTransport = transport
            self.updateEdits(ids, for: self.conditions)
        }
        course.transport = transport
        course.origin = origin
        course.draftDeparture = draft.departure
        course.replacePlaceIDs(with: draft.ids)
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        photoInfo.alpha = expanded ? 0 : 1
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        let start = TripStartStore.resolved
        let region = start.source == .gps ? "현재 위치" : start.region.placeName
        let pace = isActivePace ? "활동적" : "여유롭게"
        var views = [sectionTitle("제주 로컬 무드", linkTitle: showsConditions ? "조건 접기" : "조건 변경") { [weak self] in
            self?.showsConditions.toggle()
            self?.reloadSheet()
        }, JejuUI.label("\(region) · \(pace) · \(hours)시간", size: 15, color: palette.muted, lines: 0)]
        if showsConditions { views.append(conditionBox()) }
        let course = draft
        let regions = PlaceCatalog.shared.resolve(course.ids).map(\.moodArea)
        var seen = Set<String>()
        let route = regions.filter { seen.insert($0).inserted }.joined(separator: " · ")
        if !route.isEmpty {
            views.append(JejuUI.label("추천 권역  " + route, size: 14, weight: .semibold, color: palette.muted, lines: 0))
        }
        views += courseHeader(course) { [weak self] in self?.showMap() }
        views += editorRows(course: course)
        views.append(sectionTitle("내 취향의 로컬 발견", linkTitle: "더 보기 ›", link: { [weak self] in self?.openMorePlaces() }))
        views.append(localDiscoveryCards(detailSegue: Segue.detail))
        return views
    }

    private func changeConditions(active: Bool, hours: Int) {
        guard active != isActivePace || hours != self.hours else { return }
        let apply = { [weak self] in
            guard let self else { return }
            isActivePace = active
            self.hours = hours
            editedCourse = nil
            reloadSheet()
        }
        guard let editedCourse, editedCourse.conditions == conditions else { apply(); return }
        let next = JejuSample.proposal(active: active, hours: hours, transport: transport,
                                       preferences: TravelPreference.selected, origin: origin, departingAt: .now, diversifyMood: true)
        guard next != editedCourse.ids else { apply(); return }
        let alert = UIAlertController(title: "코스를 다시 추천할까요?", message: "직접 편집한 장소와 순서가 바뀌어요.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "취소", style: .cancel))
        alert.addAction(UIAlertAction(title: "다시 추천", style: .destructive) { _ in apply() })
        present(alert, animated: true)
    }

    private func conditionBox() -> UIView {
        let box = UIView()
        box.backgroundColor = palette.card
        box.layer.cornerRadius = 19
        box.layer.borderWidth = 1
        box.layer.borderColor = palette.line.cgColor

        let paceButtons = [("🌿 여유롭게", false), ("⚡ 활동적으로", true)].map { title, active in
            let button = OptionButton(title: title, palette: palette, height: 44)
            button.isSelected = isActivePace == active
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                changeConditions(active: active, hours: hours)
            }, for: .touchUpInside)
            return button
        }
        let hourButtons = JourneyDefaults.hourOptions.map { value in
            let button = OptionButton(title: "\(value)시간", palette: palette, height: 44)
            button.isSelected = hours == value
            button.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                changeConditions(active: isActivePace, hours: value)
            }, for: .touchUpInside)
            return button
        }

        func legend(_ text: String) -> UILabel { JejuUI.label(text, size: 12, weight: .bold, color: palette.muted) }
        let column = JejuUI.stack(.vertical, spacing: 6, [
            JejuUI.label("오늘의 여행 조건", size: 15, weight: .heavy, color: palette.ink),
            legend("지금 컨디션"),
            JejuUI.stack(.horizontal, spacing: 8, paceButtons).distributed(),
            legend("남은 여행 시간"),
            JejuUI.stack(.horizontal, spacing: 8, hourButtons).distributed(),
        ])
        column.setCustomSpacing(10, after: column.arrangedSubviews[0])
        column.setCustomSpacing(12, after: column.arrangedSubviews[2])
        box.addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: box.topAnchor, constant: 14),
            column.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14),
            column.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
            column.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -14),
        ])
        return box
    }
}

extension UIStackView {
    /// 자식들이 같은 너비로 나뉘게 한다.
    func distributed() -> UIStackView {
        distribution = .fillEqually
        return self
    }
}

private extension Place {
    var moodArea: String {
        if area == "central" { return "중산간" }
        if let area, let region = TravelRegion(code: area) { return region.buttonTitle }
        return region == "jejuCity" ? "제주시" : "서귀포시"
    }

    var moodLocation: String {
        [moodArea, district ?? village].compactMap { $0 }.joined(separator: " · ")
    }
}
