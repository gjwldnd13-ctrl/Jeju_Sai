import UIKit

/// 비, 눈, 바람 같은 날씨 입자를 사진 위에 흘려 보내는 뷰.
final class WeatherEffectView: UIView {
    private let emitter = CAEmitterLayer()
    private let tint = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        isUserInteractionEnabled = false
        translatesAutoresizingMaskIntoConstraints = false
        tint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tint)
        NSLayoutConstraint.activate([
            tint.topAnchor.constraint(equalTo: topAnchor), tint.bottomAnchor.constraint(equalTo: bottomAnchor),
            tint.leadingAnchor.constraint(equalTo: leadingAnchor), tint.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        layer.addSublayer(emitter)
        emitter.emitterShape = .line
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -20)
        emitter.emitterSize = CGSize(width: bounds.width * 1.3, height: 1)
    }

    func apply(_ sky: JejuWeatherPreview.Sky) {
        emitter.birthRate = 1
        switch sky {
        case .rain:
            tint.backgroundColor = UIColor(hex: 0x0E1B2E, alpha: 0.32)
            emitter.emitterCells = [cell(image: Self.streak(), rate: 38, velocity: 620, lifetime: 1.6, angle: .pi - 0.18, scale: 1)]
        case .wind:
            tint.backgroundColor = UIColor(hex: 0x0E1B2E, alpha: 0.18)
            emitter.emitterCells = [cell(image: Self.streak(), rate: 10, velocity: 760, lifetime: 1.3, angle: .pi - 0.9, scale: 1.6)]
        case .snow:
            tint.backgroundColor = UIColor(hex: 0xDDE8F2, alpha: 0.22)
            emitter.emitterCells = [cell(image: Self.dot(), rate: 26, velocity: 90, lifetime: 9, angle: .pi - 0.2, scale: 1)]
        case .cloud:
            tint.backgroundColor = UIColor(hex: 0x2A3644, alpha: 0.2)
            emitter.birthRate = 0
        case .clear:
            tint.backgroundColor = .clear
            emitter.birthRate = 0
        }
    }

    private func cell(image: UIImage?, rate: Float, velocity: CGFloat, lifetime: Float, angle: CGFloat, scale: CGFloat) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = image?.cgImage
        cell.birthRate = rate
        cell.lifetime = lifetime
        cell.velocity = velocity
        cell.velocityRange = velocity * 0.25
        cell.emissionLongitude = angle
        cell.emissionRange = 0.06
        // 이미지는 화면 배율로 그려지므로 점 단위 크기로 되돌린다.
        let unit = scale / max(traitCollection.displayScale, 1)
        cell.scale = unit
        cell.scaleRange = unit * 0.3
        cell.alphaRange = 0.35
        return cell
    }

    private static func streak() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 18)).image { context in
            UIColor.white.withAlphaComponent(0.75).setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 2, height: 18))
        }
    }

    private static func dot() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 6, height: 6)).image { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 6, height: 6)).fill()
        }
    }
}

/// 날씨 지도 화면. 지금 날씨를 사진 위에 보여 주고, 시트에서 날씨에 맞는 코스와 장소를 고른다.
final class WeatherFlowViewController: DiscoverySheetViewController {
    private enum Segue {
        static let avoid = "WEA-VC-001-button-3-segue"
        static let enjoy = "places:비 오는 날 즐기기"
        static let discover = "WEA-VC-001-discover"
        static let localPlaceDetail = "WEA-VC-001-local-place-detail"
    }

    private static let retryDelay: TimeInterval = 15
    private var current: JejuWeatherPreview?
    private var lastWeather: CurrentWeather?
    private var region: TravelRegion?
    private var weatherStart: TripStart?
    private var refreshTimer: Timer?
    private var isWeatherVisible = false
    private var request: Task<Void, Never>?
    private var refreshFailed = false
    private var followsWeatherRecommendation = true
    private var demoIndex: Int? = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "weatherDemo") { return 0 }
        #endif
        return nil
    }()

    private var categoryIndex: Int {
        get { JejuSample.categoryIndex }
        set { JejuSample.categoryIndex = newValue }
    }
    @IBOutlet private weak var effects: WeatherEffectView!
    @IBOutlet private weak var readingLabel: UILabel!
    @IBOutlet private weak var readingStack: UIStackView!

    override var showsSheetTabBar: Bool { false }
    override var trailingButtonSpec: (symbol: String, label: String)? {
        ("shuffle", "로컬 발견 추천 장소 바꾸기")
    }
    override var prefersIndoor: Bool { current?.plan == "B" || weatherCourse?.plan == "B" }

    private var weatherRefreshLabel: String { demoIndex == nil ? "현재 날씨 새로고침" : "시연 날씨 전환" }
    private var weatherTitle: String { current?.headline ?? "현재 날씨" }
    private var recommendedPlan: CoursePlan { CoursePlan(key: current?.plan ?? "A") }
    private var weatherReading: String {
        if let current {
            let detail = refreshFailed ? "갱신 실패 · 이전 날씨" : current.detail
            return "\(current.temperatureText) · \(detail)"
        }
        return refreshFailed ? "날씨를 불러오지 못했어요" : "날씨 정보를 불러오는 중"
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: WeatherFlowViewController, _) in
            controller.reloadSheet()
        }
        NotificationCenter.default.addObserver(self, selector: #selector(refreshWeatherIfVisible),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        if let demoIndex { current = JejuSample.weatherPreviews[demoIndex] }
        updateEffects()
        renderWeather()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !restoreDiscoveryIfNeeded() {
            let start = TripStartStore.resolved.coordinate
            weatherCourse?.origin = .init(latitude: start.latitude, longitude: start.longitude)
            showEditor()
        }
        if demoIndex != nil, weatherCourse?.weatherSky == nil {
            syncWeatherCourse(previousPlan: nil)
            reloadSheet()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isWeatherVisible = true
        refreshWeatherIfVisible()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isWeatherVisible = false
        refreshTimer?.invalidate()
        refreshTimer = nil
    }

    private var backgroundTask: Task<Void, Never>?
    private weak var sheetWeatherImageView: UIImageView?
    private weak var weatherRefreshButton: UIButton?

    isolated deinit {
        request?.cancel()
        backgroundTask?.cancel()
        refreshTimer?.invalidate()
    }

    @objc private func refreshWeatherIfVisible() {
        guard demoIndex == nil, isWeatherVisible, UIApplication.shared.applicationState == .active else { return }
        refreshWeather()
    }

    private func scheduleWeatherRefresh(from weather: CurrentWeather?) {
        refreshTimer?.invalidate()
        guard isWeatherVisible, UIApplication.shared.applicationState == .active else { return }
        let now = Date.now
        let nextCheck = weather?.nextSampleCheck(after: now) ?? now.addingTimeInterval(Self.retryDelay)
        let timer = Timer(fire: nextCheck, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshWeatherIfVisible() }
        }
        refreshTimer = timer
        RunLoop.main.add(timer, forMode: .default)
    }

    private func refreshWeather() {
        let start = TripStartStore.resolved
        let nextRegion = start.region == .all ? TravelRegion.nearest(to: start.coordinate) ?? .west : start.region
        if nextRegion != region || weatherStart != start {
            weatherStart = start
            request?.cancel()
            request = nil
            region = nextRegion
            current = nil
            lastWeather = nil
            refreshFailed = false
            followsWeatherRecommendation = true
            weatherCourse?.weatherSky = nil
            updateEffects()
        }
        guard request == nil else { return }

        refreshTimer?.invalidate()
        refreshTimer = nil
        let coordinate = start.source == .example ? start.coordinate : nextRegion.weatherCoordinate
        request = Task { [weak self] in
            let weather = try? await OpenMeteoWeather.fetch(latitude: coordinate.latitude, longitude: coordinate.longitude)
            guard !Task.isCancelled, let self else { return }
            let wasFailed = refreshFailed
            var changed = false
            if let weather, let preset = JejuSample.weatherPreviews.first(where: { $0.sky == weather.sky }) {
                refreshFailed = false
                if weather != lastWeather {
                    let previousSky = current?.sky
                    let previousPlan = current?.plan
                    current = JejuWeatherPreview(sky: weather.sky, temperatureText: weather.temperatureText,
                                                 detail: weather.detail, plan: preset.plan,
                                                 headline: weather.conditionName, guide: preset.guide)
                    lastWeather = weather
                    changed = true
                    syncWeatherCourse(previousPlan: previousPlan)
                    if previousSky != weather.sky { updateEffects() }
                }
            } else {
                refreshFailed = true
            }
            request = nil
            if changed || refreshFailed != wasFailed {
                renderWeather()
            } else {
                weatherRefreshButton?.isEnabled = true
            }
            scheduleWeatherRefresh(from: weather)
        }
        if current == nil, !refreshFailed {
            renderWeather()
        } else {
            weatherRefreshButton?.isEnabled = false
        }
    }

    private func renderWeather() {
        eyebrowLabel?.text = "날씨 지도 · \(TripStartStore.resolved.locationLabel) · Open-Meteo"
        titleLabel.text = weatherTitle
        readingLabel.text = weatherReading
        reloadSheet()
    }

    private func updateEffects() {
        effects.apply(current?.sky ?? .clear)
        backgroundTask?.cancel()
        let fallback = UIImage(named: "WeatherSheetCoast")
        guard let sky = current?.sky else {
            backgroundImageView.image = fallback
            return
        }
        backgroundTask = TravelBackground.show(
            String(describing: sky),
            in: backgroundImageView,
            fallbackImage: fallback,
            allowsTimeFallback: false,
            onImageLoaded: { [weak self] image in
                self?.sheetWeatherImageView?.image = image
            }
        )
    }

    override func trailingTapped() {
        if !isSheetExpanded { setSheetExpanded(true, animated: false) }
        refreshRecommendations(message: nil)
        revealDiscoveryCards()
    }

    private func refreshWeatherHeader() {
        guard let demoIndex else {
            refreshWeather()
            return
        }
        let previousPlan = current?.plan
        let nextIndex = (demoIndex + 1) % JejuSample.weatherPreviews.count
        self.demoIndex = nextIndex
        current = JejuSample.weatherPreviews[nextIndex]
        syncWeatherCourse(previousPlan: previousPlan)
        updateEffects()
        renderWeather()
    }

    private func syncWeatherCourse(previousPlan: String?) {
        guard let course = weatherCourse else { return }
        course.weatherSky = current?.sky
        let next = recommendedPlan.key
        // 새 날씨의 추천을 적용하되 이미 다른 코스를 고른 경우에는 그 선택을 유지한다.
        if followsWeatherRecommendation, course.plan != next, previousPlan == nil || course.plan == previousPlan {
            course.selectPlan(next)
        }
    }

    override func editStops(_ ids: [String]) {
        weatherCourse?.replacePlaceIDs(with: ids)
        reloadSheet()
    }

    override func openMorePlaces() { go(Segue.discover) }
    override func openStop(_ place: Place) { performSegue(withIdentifier: Segue.localPlaceDetail, sender: place) }

    override func primaryTapped() {
        guard let course = weatherCourse else { return }
        saveRecommendation(course.course)
    }

    private func showMap(_ plan: CoursePlan? = nil) {
        if plan != nil { followsWeatherRecommendation = false }
        let selected = plan ?? CoursePlan(key: weatherCourse?.plan ?? recommendedPlan.key)
        go(selected.rawValue)
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if isWalkUnavailable { weatherCourse?.discardWalkingPlan() }
        super.prepare(for: segue, sender: sender)
        (segue.destination as? WeatherCourseViewController)?.weatherSky = current?.sky
        (segue.destination as? AvoidViewController)?.editingCourse = weatherCourse
        if let enjoy = segue.destination as? RainyPlacesViewController, let weather = sender as? JejuWeatherPreview {
            enjoy.weather = weather
            enjoy.updateHeading(weather.guide.title)
        }
        if let discover = segue.destination as? DiscoverListViewController {
            discover.initialScope = (sender as? DiscoverListViewController.Scope) ?? .all
            discover.editingRoute = weatherCourse
        } else if segue.identifier == Segue.localPlaceDetail,
                  let detail = segue.destination as? RainyDetailViewController,
                  let place = sender as? Place {
            openingDiscoveryDetail(detail)
            detail.place = place
            if let course = weatherCourse {
                detail.sourceCourse = course
                detail.onDraftChange = { [weak self, weak course] ids in
                    course?.replacePlaceIDs(with: ids)
                    self?.reloadAfterDraftChange()
                }
            }
        }
    }

    override func sheetStateChanged(_ expanded: Bool) {
        super.sheetStateChanged(expanded)
        readingStack.alpha = expanded ? 0 : 1
    }

    // MARK: 시트 내용

    override func buildSheetContent() -> [UIView] {
        let course = weatherCourse
        var views = [weatherHeader()]
        if let current { views.append(enjoyCard(current)) }
        views.append(avoidRestRow(avoidText: current?.guide.avoid ?? "날씨에 따른 이동 안내"))
        views += courseHeader(course?.course) { [weak self] in self?.showMap() }
        views.append(categoryRow())

        let plans = CoursePlan.allCases.map { option in
            let button = OptionButton(title: course?.planTitle(option.key) ?? option.displayName,
                                      palette: palette, height: 44)
            button.isSelected = course?.plan == option.key
            button.addAction(UIAction { [weak self] _ in
                self?.followsWeatherRecommendation = false
                self?.weatherCourse?.selectPlan(option.key)
                self?.reloadSheet()
            }, for: .touchUpInside)
            return button
        }
        views.append(JejuUI.stack(.horizontal, spacing: 6, plans).distributed())
        views += editorRows(course: course?.course)
        let discoveryTitle = recommendationPage == 0 ? "내 취향의 로컬 발견" : "새로 추천한 로컬 장소"
        views.append(sectionTitle(discoveryTitle, linkTitle: "더 보기 ›", link: { [weak self] in self?.openMorePlaces() }))
        views.append(localDiscoveryCards(detailSegue: Segue.localPlaceDetail))
        return views
    }

    private func weatherHeader() -> UIView {
        let header = UIView()
        let photo = UIView()
        photo.translatesAutoresizingMaskIntoConstraints = false
        photo.clipsToBounds = true
        photo.isUserInteractionEnabled = false

        let image = UIImageView(image: backgroundImageView.image)
        image.contentMode = .scaleAspectFill
        sheetWeatherImageView = image

        let tint = UIColor(hex: 0x101B2C)
        let scrim = ScrimView(
            colors: [tint.withAlphaComponent(0.86), tint.withAlphaComponent(0.76), tint.withAlphaComponent(0.65)],
            locations: [0.05, 0.62, 1]
        )
        let gradient = scrim.layer as! CAGradientLayer
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)

        let sheetEffects = WeatherEffectView()
        sheetEffects.apply(current?.sky ?? .clear)
        for layerView in [image, scrim, sheetEffects] {
            layerView.translatesAutoresizingMaskIntoConstraints = false
            photo.addSubview(layerView)
            NSLayoutConstraint.activate([
                layerView.topAnchor.constraint(equalTo: photo.topAnchor),
                layerView.bottomAnchor.constraint(equalTo: photo.bottomAnchor),
                layerView.leadingAnchor.constraint(equalTo: photo.leadingAnchor),
                layerView.trailingAnchor.constraint(equalTo: photo.trailingAnchor),
            ])
        }

        let refresh = UIStoryboard(name: "Weather", bundle: nil)
            .instantiateViewController(withIdentifier: "weatherExampleSwitch").view as! UIButton
        refresh.configuration?.image = UIImage(systemName: demoIndex == nil ? "arrow.clockwise" : "cloud.sun")
        refresh.accessibilityLabel = weatherRefreshLabel
        refresh.isEnabled = request == nil
        weatherRefreshButton = refresh
        refresh.addAction(UIAction { [weak self] _ in self?.refreshWeatherHeader() }, for: .touchUpInside)

        let title = JejuUI.label(weatherTitle, size: 26, weight: .heavy, color: .white)
        title.accessibilityTraits.insert(.header)
        title.adjustsFontSizeToFitWidth = true
        title.minimumScaleFactor = 0.75
        let reading = JejuUI.label(weatherReading, size: 14, weight: .bold, color: .white, lines: 0)
        let labels = JejuUI.stack(.vertical, spacing: 4, [title, reading])
        let placeName = TripStartStore.resolved.source == .gps
            ? (region?.placeName ?? "현재 위치") : TripStartStore.resolved.locationLabel
        let regionLabel = JejuUI.label("⌖ \(placeName)", size: 13, weight: .heavy, color: palette.ink)
        regionLabel.accessibilityLabel = placeName
        let location = JejuUI.stack(.horizontal, spacing: 0, [regionLabel])
        location.isLayoutMarginsRelativeArrangement = true
        location.directionalLayoutMargins = .init(top: 7, leading: 12, bottom: 7, trailing: 12)
        location.backgroundColor = palette.option
        location.layer.cornerRadius = 22
        location.heightAnchor.constraint(equalToConstant: 44).isActive = true
        location.isUserInteractionEnabled = false
        let controls = JejuUI.stack(.horizontal, spacing: 8, [location, UIView(), refresh])

        [photo, controls, labels].forEach(header.addSubview)
        // 사진을 스크롤 영역 끝까지 펼친다. 스토리보드에서 내용의 양옆 여백은 20pt, 위 여백은 4pt다.
        NSLayoutConstraint.activate([
            photo.topAnchor.constraint(equalTo: header.topAnchor, constant: -4),
            photo.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: -20),
            photo.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: 20),
            photo.heightAnchor.constraint(equalToConstant: 150),
            controls.topAnchor.constraint(equalTo: photo.topAnchor, constant: 8),
            controls.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            controls.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            labels.topAnchor.constraint(equalTo: controls.bottomAnchor),
            labels.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            labels.trailingAnchor.constraint(equalTo: header.trailingAnchor),
        ])
        if let current {
            let warning = warningButton(current)
            warning.translatesAutoresizingMaskIntoConstraints = false
            header.addSubview(warning)
            NSLayoutConstraint.activate([
                warning.topAnchor.constraint(equalTo: photo.bottomAnchor, constant: -12),
                warning.leadingAnchor.constraint(equalTo: header.leadingAnchor),
                warning.trailingAnchor.constraint(equalTo: header.trailingAnchor),
                warning.bottomAnchor.constraint(equalTo: header.bottomAnchor),
            ])
        } else {
            photo.bottomAnchor.constraint(equalTo: header.bottomAnchor).isActive = true
        }
        return header
    }

    private func warningButton(_ current: JejuWeatherPreview) -> UIView {
        let text = current.plan == "B" ? "⚠ 해안 산책 대신 실내 코스" : "⚠ 해안 산책과 실내 대체 코스 비교"
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = UIColor(hex: 0xF2DF73)
        config.baseForegroundColor = UIColor(hex: 0x211B08)
        config.cornerStyle = .fixed
        config.background.cornerRadius = 11
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12)
        config.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
        config.imagePlacement = .trailing
        config.imagePadding = 8
        var title = AttributedString(text)
        title.font = .systemFont(ofSize: 15, weight: .heavy)
        config.attributedTitle = title
        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .fill
        button.addAction(UIAction { [weak self] _ in self?.showMap(.alternative) }, for: .touchUpInside)
        return button
    }

    private func enjoyCard(_ current: JejuWeatherPreview) -> UIView {
        let card = UIControl()
        card.layer.cornerRadius = 19
        card.clipsToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        let artwork = switch current.sky {
        case .rain: "ArtFalls"
        case .wind, .snow: "ArtGallery"
        case .clear: "ArtCoast"
        case .cloud: "ThemeGrove"
        }
        let image = UIImageView(image: UIImage(named: artwork))
        image.contentMode = .scaleAspectFill
        image.isUserInteractionEnabled = false
        image.translatesAutoresizingMaskIntoConstraints = false
        let tint = UIColor(hex: 0x0A1018)
        let scrim = ScrimView(
            colors: [tint.withAlphaComponent(0.05), tint.withAlphaComponent(0.65), tint.withAlphaComponent(0.88)],
            locations: [0, 0.42, 1]
        )
        let small = JejuUI.label("즐기기", size: 12, weight: .bold, color: .white.withAlphaComponent(0.9))
        let title = JejuUI.label(current.guide.title, size: 24, weight: .heavy, color: .white, lines: 0)
        let sub = JejuUI.label(current.guide.subtitle, size: 13, color: .white.withAlphaComponent(0.92), lines: 0)
        let texts = JejuUI.stack(.vertical, spacing: 4, [small, title, sub])
        texts.isUserInteractionEnabled = false
        [image, scrim, texts].forEach(card.addSubview)
        NSLayoutConstraint.activate([
            card.heightAnchor.constraint(equalToConstant: 210),
            image.topAnchor.constraint(equalTo: card.topAnchor), image.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            image.leadingAnchor.constraint(equalTo: card.leadingAnchor), image.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            scrim.topAnchor.constraint(equalTo: card.topAnchor), scrim.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            scrim.leadingAnchor.constraint(equalTo: card.leadingAnchor), scrim.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            texts.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            texts.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
            texts.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -18),
        ])
        card.accessibilityLabel = "즐기기, \(current.guide.title), \(current.guide.subtitle)"
        card.addAction(UIAction { [weak self] _ in
            self?.performSegue(withIdentifier: Segue.enjoy, sender: current)
        }, for: .touchUpInside)
        return card
    }

    private func avoidRestRow(avoidText: String) -> UIView {
        func tile(symbol: String, title: String, text: String, onTap: @escaping () -> Void) -> UIView {
            let control = UIControl()
            control.backgroundColor = palette.option
            control.layer.cornerRadius = 19
            control.layer.borderWidth = 1
            control.layer.borderColor = palette.line.cgColor
            let heading = JejuUI.label("\(symbol) \(title)", size: 16, weight: .heavy, color: palette.ink)
            let arrow = JejuUI.label("›", size: 20, weight: .heavy, color: palette.muted)
            let top = JejuUI.stack(.horizontal, spacing: 4, [heading, UIView(), arrow])
            let body = JejuUI.label(text, size: 12, color: palette.muted, lines: 0)
            let column = JejuUI.stack(.vertical, spacing: 6, [top, body])
            column.isUserInteractionEnabled = false
            control.addSubview(column)
            NSLayoutConstraint.activate([
                column.topAnchor.constraint(equalTo: control.topAnchor, constant: 14),
                column.bottomAnchor.constraint(equalTo: control.bottomAnchor, constant: -14),
                column.leadingAnchor.constraint(equalTo: control.leadingAnchor, constant: 14),
                column.trailingAnchor.constraint(equalTo: control.trailingAnchor, constant: -12),
            ])
            control.accessibilityLabel = "\(title), \(text)"
            control.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
            return control
        }
        return JejuUI.stack(.horizontal, spacing: 10, [
            tile(symbol: "☼", title: "피하기", text: avoidText) { [weak self] in
                self?.go(Segue.avoid)
            },
            tile(symbol: "☕", title: "쉬기", text: "카페·실내 문화공간") { [weak self] in
                self?.performSegue(withIdentifier: Segue.discover, sender: DiscoverListViewController.Scope.indoor)
            },
        ]).distributed()
    }

    private func categoryRow() -> UIView {
        let buttons = JejuSample.weatherCategories.enumerated().map { index, category in
            let button = OptionButton(title: category.name, palette: palette, height: 44)
            button.isSelected = index == categoryIndex
            button.addAction(UIAction { [weak self] _ in
                guard let self, categoryIndex != index else { return }
                categoryIndex = index
                if let course = weatherCourse {
                    course.openPlan(CoursePlan(key: course.plan))
                }
                reloadSheet()
            }, for: .touchUpInside)
            return button
        }
        return JejuUI.stack(.horizontal, spacing: 8, buttons).distributed()
    }
}
