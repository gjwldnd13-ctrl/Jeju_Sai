import UIKit

/// 홈(제주 지도) 화면. 권역 칩이나 지도의 이름표로 권역을 고르면
/// 제주 전역(케이크)과 권역 지도 사이를 전환하고 기온, 하단 시트 문구를 갱신한다.
final class HomeViewController: ViewController {
    /// 홈은 지도를 크게 보여 주려고 탭 바를 숨긴다.
    override var hidesJourneyBar: Bool { true }

    @IBOutlet private weak var skyView: SkyBackgroundView!
    @IBOutlet private weak var sunView: UIView!
    /// 흐림·비·눈·강풍일 때 지도 위에 보이는 구름과, 비·눈·바람 입자(날씨 화면과 같은 효과 뷰).
    @IBOutlet private weak var cloudsView: CloudDriftView!
    @IBOutlet private weak var weatherEffectView: MapWeatherEffectView!
    @IBOutlet private weak var cakeImageView: UIImageView!
    @IBOutlet private weak var mapView: IslandMapView!
    @IBOutlet private weak var temperatureTitleLabel: UILabel!
    @IBOutlet private weak var temperatureValueLabel: UILabel!
    @IBOutlet private weak var savedButton: UIButton!
    @IBOutlet private weak var chipsCollectionView: UICollectionView!
    @IBOutlet private weak var sheetView: UIView!
    @IBOutlet private weak var statusLabel: UILabel!
    /// 위치 권한을 거부했을 때만 위치 문구 자리에 보이고, 누르면 설정 앱을 연다.
    @IBOutlet private weak var locationSettingsButton: UIButton!
    @IBOutlet private weak var themePhoto: UIImageView!
    @IBOutlet private weak var themeTitle: UILabel!
    @IBOutlet private weak var themeSubtitle: UILabel!
    @IBOutlet private weak var courseButton: UIButton!
    @IBOutlet private weak var weatherButton: UIButton!
    /// 날씨 카드를 지도 아래(기본)나 위(세로로 긴 지도에서 권역을 골랐을 때)에 붙이는 제약. iPhone 가로 배치에서는 둘 다 쓰지 않는다.
    @IBOutlet private weak var weatherBottomConstraint: NSLayoutConstraint!
    @IBOutlet private weak var weatherTopConstraint: NSLayoutConstraint!

    private let regions = JejuRegion.allCases
    private var currentRegion = JejuRegion.overview
    private var metric = WeatherMetric.temperature
    private let hintLabel = UILabel()
    /// GPS 현재 위치. 하단 위치 문구와 출발 좌표에만 쓰고, 권역을 대신 고르지 않는다.
    private let location = HomeLocationTracker()
    /// 권역별 현재 날씨. 받지 못하면 예시 값을 쓰고 카드에 "예시 값"이라고 적는다.
    private let weather = HomeWeatherLoader()
    private var chipLayoutWidth: CGFloat = 0

    private let rust = UIColor(red: 0.694, green: 0.31, blue: 0.145, alpha: 1)

    override func viewDidLoad() {
        super.viewDidLoad()
        configureHeaderButtons()
        configureSheet()

        chipsCollectionView.contentInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        chipsCollectionView.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: [])
        mapView.onSelectRegion = { [weak self] region in self?.select(region) }
        mapView.onSwipeRegion = { [weak self] step in self?.selectNeighbor(step) }
        configureLocationSettingsButton()
        configureTemperatureTap()
        // 홈 지도에서는 색 덮개 없이 입자만 쓴다. 하늘색은 배경(skyView)에서 바꾼다.
        weatherEffectView.showsAtmosphere = false
        apply(.overview, animated: false)
        weather.onChange = { [weak self] in
            self?.updateWeatherCard()
            self?.updateWeatherScene(animated: true)
        }
        // 홈을 띄워 둔 채 다른 앱에 다녀와도 오래된 날씨를 다시 받는다.
        NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)

        // 가로 화면에서는 권역 칩이 하단 시트 안에 놓이므로 시트보다 앞에 둔다.
        view.bringSubviewToFront(chipsCollectionView)
        location.onChange = { [weak self] in self?.updateStatus() }
        location.start()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 화면이 돌면 지도 모양이 바뀌므로 날씨 카드 위치를 다시 정한다.
        updateWeatherCardPosition()
        // 칩 폭은 목록 폭으로 계산하므로 화면이 돌면 다시 계산한다.
        let width = chipsCollectionView.bounds.width
        guard width != chipLayoutWidth else { return }
        chipLayoutWidth = width
        chipsCollectionView.collectionViewLayout.invalidateLayout()
        chipsCollectionView.scrollToItem(at: IndexPath(item: currentRegion.rawValue, section: 0),
                                         at: .centeredHorizontally, animated: false)
    }

    private func updateStatus() {
        let text = location.statusText(selected: currentRegion.travelRegion)
        statusLabel.text = text
        statusLabel.accessibilityLabel = text
        let showsSettings = location.needsPermission
        statusLabel.isHidden = showsSettings
        locationSettingsButton.isHidden = !showsSettings
        if showsSettings {
            locationSettingsButton.configuration?.title = text
            locationSettingsButton.accessibilityLabel = text + ". 위치 권한 켜기"
        }
    }

    @objc private func appWillEnterForeground() {
        guard viewIfLoaded?.window != nil else { return }
        weather.refreshIfNeeded()
    }

    private func configureLocationSettingsButton() {
        var config = UIButton.Configuration.plain()
        config.subtitle = "위치 권한 켜기"
        config.titleAlignment = .trailing
        config.titleLineBreakMode = .byTruncatingTail
        config.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 12, weight: .medium)
            return attributes
        }
        config.image = UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
        config.imagePlacement = .trailing
        config.imagePadding = 4
        config.baseForegroundColor = UIColor(light: rust, dark: UIColor(hex: 0xFFAB6E))
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 12, weight: .bold)
            return attributes
        }
        locationSettingsButton.configuration = config
        locationSettingsButton.titleLabel?.adjustsFontSizeToFitWidth = true
        locationSettingsButton.titleLabel?.minimumScaleFactor = 0.8
        // 거부한 권한은 앱에서 다시 물을 수 없으므로 설정 앱으로 보낸다. 돌아오면 위치 추적이 권한 변경을 받아 문구를 바꾼다.
        locationSettingsButton.addAction(UIAction { _ in
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        }, for: .touchUpInside)
    }

    /// 하트 옆 숫자는 기기에 저장한(JourneyStore) 좋아요한 장소와 저장한 코스의 합이다.
    private func updateSavedCount() {
        let count = JourneyStore.shared.ids(.favorite).count + JourneyStore.shared.courses.count
        savedButton.configuration?.title = "\(count)"
        savedButton.accessibilityLabel = "저장한 장소와 코스 \(count)개"
    }

    /// 코스 만들기(한라산 정보 포함)로 넘어갈 때 출발 정보를 남긴다.
    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard let identifier = segue.identifier,
              ["home-mood", "home-weather", Self.hallasanSegue].contains(identifier) else { return }
        let start = location.tripStart(selected: currentRegion.travelRegion)
        TripStartStore.save(start)
        (segue.destination as? TripStartReceiving)?.tripStart = start
    }

    private func configureTemperatureTap() {
        guard let stack = temperatureValueLabel.superview as? UIStackView, let card = stack.superview else { return }
        card.backgroundColor = UIColor(light: UIColor.white.withAlphaComponent(0.72),
                                       dark: UIColor(hex: 0x17232C, alpha: 0.94))
        temperatureTitleLabel.textColor = UIColor(light: UIColor(hex: 0x1E4A4A), dark: UIColor(hex: 0xBCE9E5))
        temperatureValueLabel.textColor = temperatureTitleLabel.textColor
        hintLabel.text = "터치하여 날씨 지표 바꾸기"
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = temperatureTitleLabel.textColor
        hintLabel.textAlignment = .center
        hintLabel.setContentHuggingPriority(.defaultHigh, for: .vertical)
        stack.addArrangedSubview(hintLabel)
        card.isUserInteractionEnabled = true
        card.isAccessibilityElement = true
        card.accessibilityTraits = .button
        card.accessibilityHint = "누를 때마다 기온, 구름, 돌풍 순으로 바뀝니다"
        card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(cycleMetric)))
    }

    @objc private func cycleMetric() {
        metric = metric.next
        guard let card = temperatureValueLabel.superview?.superview else { return updateWeatherCard() }
        UIView.transition(with: card, duration: 0.2, options: .transitionCrossDissolve) { self.updateWeatherCard() }
    }

    private func updateWeatherCard() {
        let region = currentRegion
        let reading = weather.reading(for: region)
        let detail = reading.detail
        let title: String
        switch metric {
        case .temperature:
            title = region == .overview ? "평균 기온" : "기온"
            temperatureValueLabel.text = String(format: "%.1f°C", reading.temperature)
        case .cloud:
            title = "구름 · \(detail.cloudDescription)"
            temperatureValueLabel.text = "\(detail.cloudCover)%"
        case .gust:
            title = "돌풍 · \(detail.windDirectionName) \(detail.blowArrow) · \(detail.gustLevel)"
            temperatureValueLabel.text = String(format: "%.1fm/s", detail.gustSpeed)
        }
        // 실제 날씨를 받지 못했을 때는 예시 값임을 밝힌다(화면설계서 SC-02 실패 처리).
        temperatureTitleLabel.text = reading.isSample ? "\(title) · 예시 값" : title
        temperatureValueLabel.superview?.superview?.accessibilityLabel =
            "\(region.chipTitle) \(temperatureTitleLabel.text ?? "") \(temperatureValueLabel.text ?? "")"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        updateSavedCount()
        weather.refreshIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // 다음 화면이 이 화면 위에 쌓일 때만 내비게이션 바를 되살린다(탭 전환 때 깜빡임 방지).
        if navigationController?.topViewController !== self {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    // MARK: - 설정

    private func configureHeaderButtons() {
        var saved = UIButton.Configuration.filled()
        saved.image = UIImage(systemName: "heart")
        saved.preferredSymbolConfigurationForImage = .init(pointSize: 19, weight: .medium)
        saved.imagePadding = 8
        saved.title = "0"
        saved.baseBackgroundColor = PagePalette.adaptive.card.withAlphaComponent(0.85)
        saved.baseForegroundColor = PagePalette.adaptive.ink
        saved.cornerStyle = .capsule
        saved.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
        saved.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 15, weight: .bold)
            return attributes
        }
        savedButton.configuration = saved
        savedButton.addAction(UIAction { [weak self] _ in self?.openSavedTab() }, for: .touchUpInside)
    }

    private func configureSheet() {
        sheetView.backgroundColor = FlowPalette.warm.sheet
        statusLabel.textColor = PagePalette.adaptive.muted
        sheetView.layer.cornerRadius = 24
        sheetView.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        sheetView.layer.borderWidth = 1
        sheetView.layer.borderColor = PagePalette.adaptive.line.resolvedColor(with: traitCollection).cgColor
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (screen: HomeViewController, _) in
            screen.sheetView.layer.borderColor = PagePalette.adaptive.line.resolvedColor(with: screen.traitCollection).cgColor
        }
    }

    private func updateCourseCard() {
        let isMountain = currentRegion == .hallasan
        for case let button? in [courseButton, weatherButton] {
            button.superview?.layer.cornerRadius = 16
            button.superview?.accessibilityElements = [button]
        }
        weatherButton.superview?.isHidden = isMountain
        themePhoto.image = UIImage(named: isMountain ? "HallaSpring" : "CourseLocalMood")
        themeTitle.text = isMountain ? "한라산 등반" : "제주 로컬 무드"
        themeSubtitle.text = isMountain ? "탐방로 추천과 산행 일정" : "취향에 맞는 코스"
        courseButton.accessibilityLabel = themeTitle.text
        courseButton.accessibilityHint = themeSubtitle.text
    }

    // MARK: - 권역 선택

    private static let hallasanSegue = "HOM-VC-001-hallasan-segue"

    /// 한라산 권역에서는 코스 버튼이 일반 코스 만들기 대신 한라산 일정 편집 화면으로 이동한다.
    override func shouldPerformSegue(withIdentifier identifier: String, sender: Any?) -> Bool {
        guard currentRegion == .hallasan, identifier != Self.hallasanSegue else { return true }
        performSegue(withIdentifier: Self.hallasanSegue, sender: sender)
        return false
    }

    private func select(_ region: JejuRegion) {
        guard region != currentRegion else { return }
        chipsCollectionView.selectItem(at: IndexPath(item: region.rawValue, section: 0),
                                       animated: true, scrollPosition: .centeredHorizontally)
        apply(region, animated: true)
    }

    /// 지도를 좌우로 밀면 칩 순서대로 옆 권역을 고른다. 처음과 끝에서는 그대로 둔다.
    private func selectNeighbor(_ step: Int) {
        let index = currentRegion.rawValue + step
        guard regions.indices.contains(index) else { return }
        select(regions[index])
    }

    private func apply(_ region: JejuRegion, animated: Bool) {
        currentRegion = region
        let isOverview = region == .overview

        updateWeatherCard()
        updateCourseCard()
        updateStatus()

        mapView.setRegion(isOverview ? nil : region, animated: animated)
        updateWeatherCardPosition()
        updateWeatherScene(animated: animated)
        let changes = { [self] in
            cakeImageView.alpha = isOverview ? 1 : 0
            view.layoutIfNeeded()
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.35, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction],
                           animations: changes)
        } else {
            changes()
        }
    }

    /// 고른 권역의 날씨에 맞춰 해·구름·비·눈·바람과 하늘색을 바꾼다(시안의 지도 영역 날씨 효과).
    private func updateWeatherScene(animated: Bool) {
        let sky = weather.reading(for: currentRegion).sky
        let tone: UIColor = switch sky {
        case .clear: .clear
        case .cloud: UIColor(white: 0, alpha: 0.08)
        case .wind: UIColor(white: 0, alpha: 0.12)
        case .rain: UIColor(white: 0, alpha: 0.23)
        case .snow: UIColor(white: 1, alpha: 0.17)
        }
        skyView.weatherTone = tone
        cloudsView.isWindy = sky == .wind
        cloudsView.isDimmed = sky == .rain
        weatherEffectView.apply(sky)
        let changes = { [self] in
            sunView.alpha = sky == .clear ? 1 : 0
            cloudsView.alpha = sky == .clear ? 0 : 1
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.35, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction],
                           animations: changes)
        } else {
            changes()
        }
    }

    /// 제주전역은 날씨 카드를 지도 아래에, 권역을 고르면 지도를 크게 보여 주므로 카드를 위로 올린다.
    /// 지도가 가로로 넓을 때(iPad 가로)는 위쪽 카드가 고른 권역의 핀을 가리므로 아래에 둔다.
    private func updateWeatherCardPosition() {
        let mapIsTall = mapView.bounds.height >= mapView.bounds.width
        let weatherOnTop = mapIsTall && currentRegion != .overview
        let top = weatherOnTop ? UILayoutPriority(999) : UILayoutPriority(1)
        guard weatherTopConstraint.priority != top else { return }
        // 쓰지 않는 쪽은 우선순위를 1로 내려 카드가 늘어나지 않게 한다.
        weatherTopConstraint.priority = top
        weatherBottomConstraint.priority = weatherOnTop ? UILayoutPriority(1) : UILayoutPriority(999)
    }
}

// MARK: - 권역 칩

extension HomeViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        regions.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "RegionChipCell", for: indexPath)
        (cell as? RegionChipCell)?.configure(title: regions[indexPath.item].chipTitle)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        // 칩 6개가 한 줄에 균등하게 들어가면 그 폭을 쓰고, 좁은 기기에서는 글자 폭에 맞춰 스크롤한다.
        let spacing = (collectionViewLayout as? UICollectionViewFlowLayout)?.minimumInteritemSpacing ?? 6
        let available = collectionView.bounds.width - collectionView.contentInset.left - collectionView.contentInset.right
        let equalWidth = floor((available - spacing * CGFloat(regions.count - 1)) / CGFloat(regions.count))
        let font = UIFont.systemFont(ofSize: 13, weight: .bold)
        let widest = regions.map { ($0.chipTitle as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return CGSize(width: max(equalWidth, ceil(widest) + 20), height: 44)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let region = regions[indexPath.item]
        if region != currentRegion { apply(region, animated: true) }
    }
}

/// 기온 카드에 번갈아 보여 줄 날씨 지표.
private enum WeatherMetric {
    case temperature, cloud, gust

    var next: WeatherMetric {
        switch self {
        case .temperature: .cloud
        case .cloud: .gust
        case .gust: .temperature
        }
    }
}
