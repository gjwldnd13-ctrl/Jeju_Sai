import UIKit

/// 발견 탭의 첫 화면. 큰 사진으로 오늘 어울리는 장소를 보여 주고, 시트에서 여행 조건과 맞춤 코스를 고른다.
final class MoodViewController: ImmersiveFlowViewController {
    private enum Segue {
        static let course = "DIS-VC-001-button-1-segue"
        static let discover = "DIS-VC-001-button-2-segue"
        static let detail = "DIS-VC-001-button-3-segue"
        static let themes = "DIS-VC-001-button-4-segue"
    }

    private var featureIndex = 0
    private var photoTask: Task<Void, Never>?
    private var isActivePace: Bool {
        get { JourneyDefaults.isActive }
        set { JourneyDefaults.isActive = newValue }
    }
    private var hours: Int {
        get { JourneyDefaults.hours }
        set { JourneyDefaults.hours = newValue }
    }
    private var transport: String {
        OnboardingStore.transport == "대중교통" ? "버스" : OnboardingStore.transport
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

    private func proposedPlaceIDs(at departure: Date) -> [String] {
        if let editedCourse, editedCourse.conditions == conditions { return editedCourse.ids }
        editedCourse = nil
        return JejuSample.proposal(active: isActivePace, hours: hours, transport: transport,
                            preferences: TravelPreference.selected, origin: origin, departingAt: departure)
    }

    @IBOutlet private weak var nameLabel: UILabel!
    @IBOutlet private weak var minutesLabel: UILabel!
    @IBOutlet private weak var photoInfo: UIStackView!

    override var palette: FlowPalette { .warm }
    override var showsSheetTabBar: Bool { false }
    override var trailingButtonSpec: (symbol: String, label: String)? { ("arrow.right", "다른 추천 장소") }
    override var primaryTitle: String { "지금 내 맞춤 코스 보기" }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setSheetExpanded(false, animated: false)
        applyFeature(animated: false)
        reloadSheet()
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
        let places = JejuSample.moodFeature
        guard !places.isEmpty else { return }
        let place = places[featureIndex % places.count]
        let feature = feature(for: place)
        let update = {
            self.photoTask?.cancel()
            self.photoTask = TravelBackground.showMood(feature.photos, in: self.backgroundImageView,
                                                       fallback: feature.fallback)
            self.eyebrowLabel?.text = TripStartStore.current?.source == .gps ? "로컬 무드 · 현재 위치" : "로컬 무드 · 제주 현지 위치 기반"
            self.titleLabel.text = feature.title
            self.nameLabel.text = place.name
            self.minutesLabel.text = "차로 \(JejuSample.totalMinutes(ids: [place.id], transport: "자동차", origin: self.origin))분"
        }
        if animated {
            UIView.transition(with: view, duration: 0.3, options: .transitionCrossDissolve, animations: update)
        } else {
            update()
        }
    }

    override func trailingTapped() {
        featureIndex += 1
        applyFeature(animated: true)
    }

    override func goBack() {
        if let tabs = tabBarController as? JourneyTabBarController, tabs.returnFromDiscoverToHallasan() { return }
        go(Segue.themes)
    }

    override func primaryTapped() {
        let departure = Date()
        let ids = proposedPlaceIDs(at: departure)
        guard !ids.isEmpty else {
            reloadSheet()
            return
        }
        performSegue(withIdentifier: Segue.course, sender: (ids: ids, departure: departure))
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        if let list = segue.destination as? DiscoverListViewController {
            let current = conditions
            list.moodIDs = proposedPlaceIDs(at: Date())
            list.onMoodChange = { [weak self] ids in
                self?.editedCourse = (current, ids)
            }
            list.moodOrigin = current.origin
            list.moodTransport = current.transport
            return
        }
        guard segue.identifier == Segue.course,
              let course = segue.destination as? LocalCourseViewController,
              let draft = sender as? (ids: [String], departure: Date) else { return }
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
        let ids = proposedPlaceIDs(at: .now)
        sheet.footerButton.isEnabled = !ids.isEmpty
        let minutes = JejuSample.totalMinutes(ids: ids, transport: transport, origin: origin)
        let ranked = JejuSample.rankedPlaces(active: isActivePace, preferences: TravelPreference.selected, origin: origin)
        return [
            locationChip(),
            JejuUI.label("내 위치 기준, 어디를 여행할까요?", size: 26, weight: .heavy, color: palette.ink, lines: 0),
            conditionBox(),
            sectionTitle("오늘의 맞춤 코스", hint: "취향 반영"),
            planCard(ids: ids, minutes: minutes),
            sectionTitle("내 취향의 로컬 발견", linkTitle: "더 보기 ›", link: { [weak self] in self?.go(Segue.discover) }),
            JejuUI.stack(.horizontal, spacing: 8, ranked.prefix(2).map { place in
                let minutes = JejuSample.totalMinutes(ids: [place.id], transport: "자동차", origin: origin)
                return spotCard(place, detail: "\(minutes)분 거리 · 차량 기준") { [weak self] in
                    JejuSample.selectedPlace = place
                    self?.go(Segue.detail)
                }
            }).distributed(),
        ]
    }

    private func locationChip() -> UIView {
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = UIColor(hex: 0xE3F1F0)
        config.baseForegroundColor = palette.ink
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12)
        let start = TripStartStore.resolved
        let location = start.source == .gps ? "현재 위치" : start.region.placeName
        var title = AttributedString("⌖ \(location) ›")
        title.font = .systemFont(ofSize: 13, weight: .heavy)
        config.attributedTitle = title
        let button = UIButton(configuration: config)
        button.addAction(UIAction { [weak self] _ in self?.go(Segue.themes) }, for: .touchUpInside)
        button.accessibilityLabel = "테마 선택으로 돌아가기"
        let row = JejuUI.stack(.horizontal, spacing: 0, [button, UIView()])
        return row
    }

    private func conditionBox() -> UIView {
        let box = UIView()
        box.backgroundColor = palette.card
        box.layer.cornerRadius = 19
        box.layer.borderWidth = 1
        box.layer.borderColor = palette.line.cgColor

        let paceButtons = [("🌿 여유롭게", false), ("⚡ 활동적으로", true)].map { title, active in
            let button = OptionButton(title: title, palette: palette)
            button.isSelected = isActivePace == active
            button.addAction(UIAction { [weak self] _ in
                self?.isActivePace = active
                self?.reloadSheet()
            }, for: .touchUpInside)
            return button
        }
        let hourButtons = JourneyDefaults.hourOptions.map { value in
            let button = OptionButton(title: "\(value)시간", palette: palette)
            button.isSelected = hours == value
            button.addAction(UIAction { [weak self] _ in
                self?.hours = value
                self?.reloadSheet()
            }, for: .touchUpInside)
            return button
        }

        func legend(_ text: String) -> UILabel { JejuUI.label(text, size: 12, weight: .bold, color: palette.muted) }
        let column = JejuUI.stack(.vertical, spacing: 6, [
            JejuUI.label("오늘의 여행 조건", size: 15, weight: .heavy, color: palette.ink),
            legend("지금 컨디션"),
            JejuUI.stack(.horizontal, spacing: 6, paceButtons).distributed(),
            legend("남은 여행 시간"),
            JejuUI.stack(.horizontal, spacing: 6, hourButtons).distributed(),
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

    private func planCard(ids: [String], minutes: Int) -> UIView {
        let card = UIView()
        card.backgroundColor = palette.hero
        card.layer.cornerRadius = 19
        card.clipsToBounds = true

        let ring = UIView()
        ring.layer.cornerRadius = 76
        ring.layer.borderWidth = 1
        ring.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        ring.backgroundColor = UIColor.white.withAlphaComponent(0.07)
        ring.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(ring)

        let title = JejuUI.label(isActivePace ? "바람 따라 걷는 코스" : "천천히 머무는 코스", size: 24, weight: .heavy, color: .white, lines: 0)
        let routeText = ids.isEmpty ? "남은 시간 안에 방문할 수 있는 장소가 없어요" : PlaceCatalog.shared.resolve(ids).map(\.name).joined(separator: " → ")
        let route = JejuUI.label(routeText, size: 13, color: UIColor(hex: 0xE8EAFF), lines: 0)
        let facts = JejuUI.stack(.horizontal, spacing: 5, ["약 \(minutes)분 이동", "\(ids.count)곳 방문", transport].map {
            PaddedLabel(text: $0, size: 11, weight: .heavy, color: .white, background: UIColor.white.withAlphaComponent(0.16))
        } + [UIView()])
        let column = JejuUI.stack(.vertical, spacing: 8, [title, route, facts])
        card.addSubview(column)
        NSLayoutConstraint.activate([
            ring.widthAnchor.constraint(equalToConstant: 152),
            ring.heightAnchor.constraint(equalToConstant: 152),
            ring.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: 51),
            ring.topAnchor.constraint(equalTo: card.topAnchor, constant: -83),
            column.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            column.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            column.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            column.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
        ])
        card.isAccessibilityElement = true
        card.accessibilityLabel = "\(title.text ?? ""), \(route.text ?? ""), 약 \(minutes)분 이동, \(ids.count)곳 방문, \(transport)"
        return card
    }
}

extension UIStackView {
    /// 자식들이 같은 너비로 나뉘게 한다.
    func distributed() -> UIStackView {
        distribution = .fillEqually
        return self
    }
}
