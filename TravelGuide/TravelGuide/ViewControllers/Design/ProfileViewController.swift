import UIKit

/// 마이 탭(화면설계서 SC-15). 내 여행 취향, 활동 요약, 최근 코스, 기본 설정, 앱 설정, 안내와 데이터를 보여 준다.
final class ProfileViewController: PageViewController {
    private static let onboardingSegue = "PRO-VC-001-button-1-segue"

    private var openNotes: Set<String> = []

    override var pagePalette: PagePalette { .adaptive }

    private var chipOn: UIColor { UIColor(light: UIColor(hex: 0x3049D8), dark: UIColor(hex: 0x4A63EA)) }
    private var chipOff: UIColor { UIColor(light: UIColor(hex: 0xF2EBE3), dark: UIColor(hex: 0x2A3D49)) }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(sharedLocationChanged),
                                               name: DeviceLocationStore.didChange, object: nil)
    }

    @objc private func sharedLocationChanged() {
        guard viewIfLoaded?.window != nil, presentedViewController == nil else { return }
        reload()
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard segue.identifier == Self.onboardingSegue,
              let navigation = segue.destination as? UINavigationController,
              let chat = navigation.topViewController as? ChatOnboardingViewController else { return }
        chat.skipsSavedPreferences = true
    }

    override func buildContent() -> [UIView] {
        let courses = SavedCourses.all
        return [
            heading("My", size: 34),
            tasteCard(),
            stats(courses: courses.count, places: FavoritePlaces.ids.count),
            sectionTitle("최근 저장한 코스"),
            recentCard(Array(SavedCourses.recentFirst(courses).prefix(2))),
            sectionTitle("여행 기본 설정"),
            defaultsCard(),
            sectionTitle("한라산 기본 설정"),
            hallaCard(),
            sectionTitle("앱 설정"),
            appCard(),
            infoCard(),
        ]
    }

    // MARK: 부품

    private func sectionTitle(_ text: String) -> UILabel {
        JejuUI.label(text, size: 17, weight: .heavy, color: pagePalette.ink)
    }

    private func divider() -> UIView {
        let line = UIView()
        line.backgroundColor = pagePalette.line
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return line
    }

    /// 눌러서 고르는 칩. 고른 칩은 파랑 바탕에 흰 글자.
    private func chipButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseBackgroundColor = selected ? chipOn : chipOff
        config.baseForegroundColor = selected ? .white : pagePalette.ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 13, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.accessibilityTraits = selected ? [.button, .selected] : .button
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func preferenceChip(_ title: String, menu: UIMenu) -> UIView {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.titleLineBreakMode = .byTruncatingTail
        config.baseBackgroundColor = chipOff
        config.baseForegroundColor = pagePalette.ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 13, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.titleLabel?.numberOfLines = 1
        button.accessibilityLabel = title
        button.menu = menu
        button.showsMenuAsPrimaryAction = true
        return button
    }

    /// 줄 바꿈이 되는 칩 줄. 가로 스택 여러 개를 세로로 쌓는다.
    private func chipRows(_ chips: [UIView], perRow: Int) -> UIView {
        var rows: [UIView] = []
        var index = 0
        while index < chips.count {
            let slice = Array(chips[index..<min(index + perRow, chips.count)])
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            let row = JejuUI.stack(.horizontal, spacing: 6, slice + [spacer])
            row.alignment = .center
            rows.append(row)
            index += perRow
        }
        return JejuUI.stack(.vertical, spacing: 6, rows)
    }

    /// 왼쪽에 이름, 오른쪽에 값/칩이 오는 설정 줄.
    private func settingRow(_ name: String, trailing: UIView) -> UIView {
        let label = JejuUI.label(name, size: 14, weight: .heavy, color: pagePalette.ink)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        trailing.setContentHuggingPriority(.required, for: .horizontal)
        let row = JejuUI.stack(.horizontal, spacing: 8, [label, UIView(), trailing])
        row.alignment = .center
        return row
    }

    // MARK: 내 여행 취향

    private func tasteCard() -> UIView {
        let start = TripStartStore.profileStart
        let title = start.source == .manual ? "마지막 코스 권역 · \(start.region.placeName)" : start.locationLabel
        let location = JejuUI.label("⌖ \(title)", size: 13, weight: .heavy, color: pagePalette.accent, lines: 0)
        var views: [UIView] = [location]
        if start.source != .gps {
            views.append(bodyText("홈에서 권역을 선택하고 코스를 열면 여기에 반영돼요.", size: 12))
        }
        let icons = ["로컬 맛집": "🍊", "힐링 · 웰니스": "🌿", "트레킹 · 액티비티": "🥾",
                     "문화 · 공간": "🎨", "한라산 등반": "⛰️", "자동차": "🚙", "대중교통": "🚌",
                     "도보": "🚶", "자전거": "🚲"]
        func decorated(_ name: String) -> String {
            icons[name].map { $0 + " " + name } ?? name
        }
        let themes = OnboardingStore.themes
        let themeActions = OnboardingStore.themeNames.map { theme in
            UIAction(title: decorated(theme), state: themes.contains(theme) ? .on : .off) { [weak self] _ in
                var next = OnboardingStore.themes
                if let index = next.firstIndex(of: theme) {
                    guard next.count > 1 else { return }
                    next.remove(at: index)
                } else {
                    next.append(theme)
                }
                OnboardingStore.themes = next
                self?.reload()
            }
        }
        let transport = OnboardingStore.transport
        let transportActions = OnboardingStore.transportNames.map { choice in
            UIAction(title: decorated(choice), state: transport == choice ? .on : .off) { [weak self] _ in
                OnboardingStore.transport = choice
                self?.reload()
            }
        }
        let themeButton = preferenceChip(themes.map(decorated).joined(separator: ", "), menu: UIMenu(title: "여행 취향", children: themeActions))
        let transportButton = preferenceChip(decorated(transport), menu: UIMenu(title: "이동수단", options: .singleSelection, children: transportActions))
        transportButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        views.append(chipRows([themeButton, transportButton], perRow: 2))

        let next = JejuUI.label(OnboardingStore.trip.map { TripDateText.summary($0) } ?? "여행 기간 미설정", size: 13, weight: .heavy, color: pagePalette.accent, lines: 0)
        let nextBox = cardContainer(next, padding: 10, radius: 10)
        nextBox.backgroundColor = UIColor(light: UIColor(hex: 0xFFE4EC), dark: UIColor(hex: 0x482838))
        nextBox.layer.borderWidth = 0
        views.append(nextBox)
        let edit = UIAction(title: "여행 기간 변경") { [weak self] _ in
            guard let self else { return }
            TripDatesViewController.show(from: self, editing: OnboardingStore.trip) { [weak self] in OnboardingStore.trip = $0; self?.reload() }
        }
        let end = UIAction(title: "여행 종료", attributes: .destructive) { [weak self] _ in OnboardingStore.trip = nil; self?.reload() }
        views.append(preferenceChip("여행 기간 관리 ▾", menu: UIMenu(children: OnboardingStore.isFresh ? [edit, end] : [edit])))

        views.append(largeButton("취향 다시 설정", filled: true, symbol: nil) { [weak self] in
            self?.go(Self.onboardingSegue)
        })
        let card = cardContainer(JejuUI.stack(.vertical, spacing: 12, views))
        card.accessibilityLabel = "내 여행 취향"
        return card
    }

    private func makeSelectable(_ row: UIView, label: String, action: @escaping () -> Void) {
        let button = UIButton(type: .custom)
        button.accessibilityLabel = label
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.frame = row.bounds
        button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        row.addSubview(button)
        row.accessibilityElements = [button]
    }

    private func stats(courses: Int, places: Int) -> UIView {
        func tile(_ value: Int, _ title: String, _ section: SavedViewController.Section) -> UIView {
            let number = JejuUI.label("\(value)", size: 28, weight: .heavy, color: pagePalette.accent)
            number.textAlignment = .center
            let caption = JejuUI.label(title, size: 12, weight: .bold, color: pagePalette.muted)
            caption.textAlignment = .center
            let card = cardContainer(JejuUI.stack(.vertical, spacing: 2, [number, caption]), padding: 14, radius: 16)
            makeSelectable(card, label: "\(title) \(value)") { [weak self] in
                (self?.tabBarController as? JourneyTabBarController)?.showSaved(section)
            }
            return card
        }
        return JejuUI.stack(.horizontal, spacing: 8, [tile(courses, "저장한 코스", .courses), tile(places, "좋아요한 장소", .places)]).distributed()
    }

    private func recentCard(_ courses: [SavedCourse]) -> UIView {
        guard !courses.isEmpty else {
            let message = bodyText("아직 저장한 코스가 없어요.\n코스 화면에서 ♡를 눌러 저장해 보세요.", size: 14)
            message.textAlignment = .center
            return cardContainer(message)
        }
        var rows: [UIView] = []
        for (index, course) in courses.enumerated() {
            if index > 0 { rows.append(divider()) }
            let title = JejuUI.label(course.title, size: 15, weight: .heavy, color: pagePalette.ink, lines: 0)
            let facts = bodyText(course.factsLine, size: 12)
            let arrow = UIImageView(image: UIImage(systemName: "chevron.right"))
            arrow.tintColor = pagePalette.muted
            arrow.setContentHuggingPriority(.required, for: .horizontal)
            let row = JejuUI.stack(.horizontal, spacing: 8, [JejuUI.stack(.vertical, spacing: 2, [title, facts]), arrow])
            row.alignment = .center
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            makeSelectable(row, label: course.title + ", " + course.factsLine) { [weak self] in
                guard let self else { return }
                guard let screen = SavedViewController.courseScreen(for: course, departing: false) else {
                    let alert = UIAlertController(title: "방문할 수 있는 장소가 없어요", message: nil, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "확인", style: .default))
                    self.present(alert, animated: true)
                    return
                }
                self.navigationController?.pushViewController(screen, animated: true)
            }
            rows.append(row)
        }
        return cardContainer(JejuUI.stack(.vertical, spacing: 10, rows))
    }

    // MARK: 기본 설정

    private func defaultsCard() -> UIView {
        let pace = JejuUI.stack(.horizontal, spacing: 6, [
            chipButton("🌿 여유롭게", selected: !JourneyDefaults.isActive) { [weak self] in JourneyDefaults.isActive = false; self?.reload() },
            chipButton("⚡ 활동적으로", selected: JourneyDefaults.isActive) { [weak self] in JourneyDefaults.isActive = true; self?.reload() },
        ])
        let hours = JejuUI.stack(.horizontal, spacing: 6, JourneyDefaults.hourOptions.map { value in
            chipButton("\(value)시간", selected: JourneyDefaults.hours == value) { [weak self] in JourneyDefaults.hours = value; self?.reload() }
        })
        return cardContainer(JejuUI.stack(.vertical, spacing: 12, [
            settingRow("지금 컨디션", trailing: pace), divider(), settingRow("남은 여행 시간", trailing: hours),
        ]))
    }

    private func hallaCard() -> UIView {
        let goals = HallaGoal.allCases.map { goal in
            chipButton(goal.title, selected: HallaSelection.goal == goal) { [weak self] in HallaSelection.goal = goal; self?.reload() }
        }
        let hours = HallaPlanner.startHours.map { hour in
            chipButton(String(format: "%02d:00", hour), selected: HallaSelection.startHour == hour) { [weak self] in
                HallaSelection.startHour = hour
                self?.reload()
            }
        }
        let goalBlock = JejuUI.stack(.vertical, spacing: 8, [JejuUI.label("목표", size: 14, weight: .heavy, color: pagePalette.ink), chipRows(goals, perRow: 2)])
        let hourBlock = JejuUI.stack(.vertical, spacing: 8, [JejuUI.label("출발 시각", size: 14, weight: .heavy, color: pagePalette.ink), chipRows(hours, perRow: 4)])
        return cardContainer(JejuUI.stack(.vertical, spacing: 12, [goalBlock, divider(), hourBlock]))
    }

    // MARK: 앱 설정

    private func appCard() -> UIView {
        let screen = JejuUI.stack(.horizontal, spacing: 6, [
            chipButton("라이트", selected: !AppAppearance.isDark) { [weak self] in self?.setDark(false) },
            chipButton("다크", selected: AppAppearance.isDark) { [weak self] in self?.setDark(true) },
        ])
        let location = chipButton("\(LocationAccess.label) ›", selected: false) { [weak self] in self?.locationTapped() }
        return cardContainer(JejuUI.stack(.vertical, spacing: 12, [
            settingRow("화면", trailing: screen), divider(), settingRow("위치 권한", trailing: location),
        ]))
    }

    private func setDark(_ dark: Bool) {
        AppAppearance.isDark = dark
        AppAppearance.apply()
        reload()
    }

    private func locationTapped() {
        switch LocationAccess.state {
        case .notDetermined:
            LocationAccess.request()
        case .denied:
            let alert = UIAlertController(title: "위치 권한이 꺼져 있어요",
                                          message: "설정에서 위치를 허용하면 지금 있는 곳 기준으로 추천해요. 허용하지 않아도 앱은 쓸 수 있어요.",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "닫기", style: .cancel))
            alert.addAction(UIAlertAction(title: "설정 열기", style: .default) { _ in LocationAccess.openSettings() })
            present(alert, animated: true)
        case .allowed:
            break
        }
    }

    // MARK: 안내와 데이터

    private func foldRow(_ title: String, lines: [(String, String)]) -> UIView {
        let isOpen = openNotes.contains(title)
        let header = chipLikeHeader(title, open: isOpen) { [weak self] in
            guard let self else { return }
            if self.openNotes.contains(title) { self.openNotes.remove(title) } else { self.openNotes.insert(title) }
            self.reload()
        }
        var views: [UIView] = [header]
        if isOpen {
            views.append(contentsOf: lines.map { name, text -> UIView in
                let label = UILabel()
                label.numberOfLines = 0
                let string = NSMutableAttributedString(string: name.isEmpty ? "" : "\(name)  ", attributes: [
                    .font: UIFont.systemFont(ofSize: 13, weight: .heavy), .foregroundColor: pagePalette.ink,
                ])
                string.append(NSAttributedString(string: text, attributes: [
                    .font: UIFont.systemFont(ofSize: 13), .foregroundColor: pagePalette.muted,
                ]))
                label.attributedText = string
                return label
            })
        }
        return JejuUI.stack(.vertical, spacing: 8, views)
    }

    private func chipLikeHeader(_ title: String, open: Bool, tint: UIColor? = nil, tap: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.baseForegroundColor = tint ?? pagePalette.ink
        config.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0)
        config.image = UIImage(systemName: open ? "chevron.down" : "chevron.right",
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .bold))
        config.imagePlacement = .trailing
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 14, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .fill
        button.addAction(UIAction { _ in tap() }, for: .touchUpInside)
        return button
    }

    private func infoCard() -> UIView {
        let notes = foldRow("꼭 확인해 주세요", lines: [
            ("운영 시간", "장소의 운영 시간과 설명은 시연용 예시예요. 방문 전에 공식 안내를 확인해 주세요."),
            ("날씨", "날씨와 권역별 비 소식은 예시 값이에요. 실제 출발 전에 예보를 다시 확인해 주세요."),
            ("한라산", "예약 인원, 주차 자리, 숙박·식당 정보는 시연용 예시 값이에요."),
            ("저장 위치", "취향, 저장한 코스, 좋아요한 장소는 이 기기에만 저장돼요."),
            ("이동 시간", "이동 시간과 도착 예상 시각은 대략값이에요. 교통 상황에 따라 달라질 수 있어요."),
        ])
        let sources = foldRow("데이터 출처", lines: [
            ("날씨", "Open-Meteo (open-meteo.com)"),
            ("지명", "OpenStreetMap Nominatim"),
            ("한라산 입산 시각", "한라산 탐방예약시스템 (visithalla.jeju.go.kr)"),
        ])
        let reset = chipLikeHeader("데이터 초기화", open: false, tint: UIColor(light: UIColor(hex: 0xC0261A), dark: UIColor(hex: 0xFFB4A8))) { [weak self] in
            self?.confirmReset()
        }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        return cardContainer(JejuUI.stack(.vertical, spacing: 4, [
            notes, divider(), sources, divider(), reset, divider(), settingRow("앱 버전", trailing: bodyText(version, size: 13)),
        ]))
    }

    private func confirmReset() {
        let alert = UIAlertController(title: "데이터를 초기화할까요?",
                                      message: "취향, 저장한 코스, 좋아요한 장소, 담은 일정이 모두 지워지고 온보딩으로 돌아가요.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "취소", style: .cancel))
        alert.addAction(UIAlertAction(title: "초기화하고 다시 시작", style: .destructive) { [weak self] _ in
            guard let self else { return }
            let store = JourneyStore.shared
            store.clear()
            if let error = store.errorMessage {
                let failure = UIAlertController(title: "데이터를 초기화하지 못했어요", message: error, preferredStyle: .alert)
                failure.addAction(UIAlertAction(title: "확인", style: .default))
                self.present(failure, animated: true)
                return
            }
            OnboardingStore.reset()
            TripStartStore.reset()
            self.reload()
            self.go(Self.onboardingSegue)
        })
        present(alert, animated: true)
    }
}
