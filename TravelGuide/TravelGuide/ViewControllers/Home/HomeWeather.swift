import UIKit

/// 홈 지도에 보여 줄 권역별 현재 날씨. 날씨 화면과 같은 Open-Meteo 요청(`OpenMeteoWeather`)을 권역 좌표로 부른다.
final class HomeWeatherLoader {
    /// 날씨 카드에 쓰는 값. 실제 값을 못 받았으면 `isSample`이 참이고 예시 값이 들어 있다.
    struct Reading {
        let temperature: Double
        let detail: SampleWeather
        let sky: JejuWeatherPreview.Sky
        let isSample: Bool
    }

    /// 새 값을 받았거나 받지 못했을 때 부른다.
    var onChange: (() -> Void)?

    private var live: [JejuRegion: CurrentWeather] = [:]
    private var request: Task<Void, Never>?
    private var loadedAt: Date?
    private let areas = JejuRegion.allCases.filter { $0 != .overview }

    isolated deinit {
        request?.cancel()
    }

    /// 받아 온 지 10분이 지났거나 아직 못 받았을 때만 다시 받는다.
    func refreshIfNeeded() {
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 600 { return }
        guard request == nil else { return }
        request = Task { [weak self, areas] in
            var result: [JejuRegion: CurrentWeather] = [:]
            if !Self.forcesFailure {
                await withTaskGroup(of: (JejuRegion, CurrentWeather?).self) { group in
                    for region in areas {
                        let coordinate = region.travelRegion.weatherCoordinate
                        group.addTask {
                            (region, try? await OpenMeteoWeather.fetch(latitude: coordinate.latitude,
                                                                       longitude: coordinate.longitude))
                        }
                    }
                    for await (region, weather) in group {
                        result[region] = weather
                    }
                }
            }
            guard !Task.isCancelled, let self else { return }
            request = nil
            // 일부만 받으면 제주전역 평균이 틀어지므로 다섯 권역을 모두 받았을 때만 쓴다.
            if result.count == areas.count {
                live = result
                loadedAt = Date()
            }
            onChange?()
        }
    }

    func reading(for region: JejuRegion) -> Reading {
        let reading = region == .overview ? overviewReading : live[region].map { Self.reading(from: $0) }
        guard let reading else {
            return Reading(temperature: region.sampleTemperature, detail: region.sampleWeather,
                           sky: Self.forcedSky ?? .clear, isSample: true)
        }
        guard let forced = Self.forcedSky else { return reading }
        return Reading(temperature: reading.temperature, detail: reading.detail, sky: forced, isSample: false)
    }

    /// 제주전역은 해안 네 권역(서부·북부·동부·남부)의 평균이고, 하늘은 가장 많은 권역의 날씨를 따른다.
    /// 한라산은 정상(해발 약 1,900m) 기온이라 여행자가 다니는 곳보다 훨씬 낮으므로 평균에서 뺀다.
    private var overviewReading: Reading? {
        let coast = areas.filter { $0 != .hallasan }
        let readings = coast.compactMap { live[$0] }.map { Self.reading(from: $0) }
        guard readings.count == coast.count, let windiest = readings.max(by: { $0.detail.gustSpeed < $1.detail.gustSpeed })
        else { return nil }
        let count = Double(readings.count)
        let detail = SampleWeather(
            cloudCover: Int((Double(readings.reduce(0) { $0 + $1.detail.cloudCover }) / count).rounded()),
            windFrom: windiest.detail.windFrom, windSpeed: 0,
            gustSpeed: readings.reduce(0) { $0 + $1.detail.gustSpeed } / count)
        let skies = Dictionary(grouping: readings, by: \.sky).mapValues(\.count)
        let order: [JejuWeatherPreview.Sky] = [.snow, .rain, .wind, .cloud, .clear]
        let sky = order.max { (skies[$0] ?? 0) < (skies[$1] ?? 0) } ?? .clear
        return Reading(temperature: readings.reduce(0) { $0 + $1.temperature } / count,
                       detail: detail, sky: sky, isSample: false)
    }

    private static func reading(from weather: CurrentWeather) -> Reading {
        // API는 돌풍을 km/h로 주고 홈 카드는 m/s로 보여 준다.
        let detail = SampleWeather(cloudCover: Int((weather.cloudCover ?? 0).rounded()),
                                   windFrom: Int((weather.windDirection ?? 0).rounded()),
                                   windSpeed: 0, gustSpeed: weather.gusts / 3.6)
        return Reading(temperature: weather.temperature, detail: detail, sky: weather.sky, isSample: false)
    }

    // 시연·확인용 실행 인자. 디버그 빌드에서만 듣는다.
    // 예: -homeWeatherSky rain (clear·cloud·rain·wind·snow), -homeWeatherFail YES
    private static var forcedSky: JejuWeatherPreview.Sky? {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "homeWeatherSky") {
        case "clear": return .clear
        case "cloud": return .cloud
        case "rain": return .rain
        case "wind": return .wind
        case "snow": return .snow
        default: return nil
        }
        #else
        return nil
        #endif
    }

    private static var forcesFailure: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "homeWeatherFail")
        #else
        false
        #endif
    }
}

/// 흐림·비·눈·강풍일 때 지도 위를 흘러가는 구름 세 덩이(시안의 atlas-sky-cloud).
final class CloudDriftView: UIView {
    /// 구름 위치와 크기(뷰 폭·높이 기준 비율), 왕복 시간(초).
    private let layouts: [(x: CGFloat, y: CGFloat, width: CGFloat, seconds: Double, alpha: CGFloat)] = [
        (-0.10, 0.17, 0.36, 13, 0.88),
        (0.70, 0.13, 0.36, 16, 0.88),
        (0.78, 0.84, 0.30, 18, 0.64), // 제주전역에서 가운데 아래 날씨 카드와 겹치지 않게 오른쪽 끝에 둔다.
    ]
    private var clouds: [UIImageView] = []
    private var isDrifting = false
    /// 강풍일 때는 구름이 빨리 지나간다.
    var isWindy = false {
        didSet { if isWindy != oldValue { restart() } }
    }
    var isDimmed = false {
        didSet { clouds.forEach { $0.tintColor = cloudColor } }
    }

    private var cloudColor: UIColor {
        isDimmed ? UIColor(red: 0.72, green: 0.77, blue: 0.82, alpha: 1) : UIColor(red: 0.97, green: 0.99, blue: 1, alpha: 1)
    }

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
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        let image = UIImage(systemName: "cloud.fill")
        clouds = layouts.map { layout in
            let cloud = UIImageView(image: image)
            cloud.contentMode = .scaleAspectFit
            cloud.tintColor = cloudColor
            cloud.alpha = layout.alpha
            addSubview(cloud)
            return cloud
        }
        // 앱이 백그라운드로 가면 진행 중인 애니메이션이 지워지므로 돌아올 때 다시 건다.
        NotificationCenter.default.addObserver(self, selector: #selector(appWillEnterForeground),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    @objc private func appWillEnterForeground() {
        restart()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (cloud, layout) in zip(clouds, layouts) {
            let width = bounds.width * layout.width
            cloud.bounds = CGRect(x: 0, y: 0, width: width, height: width * 0.62)
            cloud.center = CGPoint(x: bounds.width * layout.x + width / 2, y: bounds.height * layout.y + width * 0.31)
        }
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    private func restart() {
        clouds.forEach { $0.layer.removeAnimation(forKey: "drift") }
        guard window != nil, !isHidden, !UIAccessibility.isReduceMotionEnabled else { return }
        for (cloud, layout) in zip(clouds, layouts) {
            let drift = CABasicAnimation(keyPath: "transform.translation.x")
            drift.fromValue = -cloud.bounds.width * 0.18
            drift.toValue = cloud.bounds.width * 0.33
            drift.duration = isWindy ? 4 : layout.seconds
            drift.autoreverses = true
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            cloud.layer.add(drift, forKey: "drift")
        }
    }
}
