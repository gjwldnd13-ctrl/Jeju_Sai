import UIKit

/// 비 피하기 화면. 지도에서 권역을 선택하면 그 권역에서 갈 곳을 보여 준다.
final class AvoidViewController: PageViewController {
    private enum Condition: CaseIterable {
        case clear, cloud, rain, wind, snow, unavailable

        init(_ weather: CurrentWeather?) {
            switch weather?.sky {
            case .clear: self = .clear
            case .cloud: self = .cloud
            case .rain: self = .rain
            case .wind: self = .wind
            case .snow: self = .snow
            case nil: self = .unavailable
            }
        }

        var appearance: (name: String, symbol: String, background: UIColor, foreground: UIColor) {
            switch self {
            case .clear: ("맑음", "sun.max.fill", UIColor(hex: 0xF29A55), UIColor(hex: 0x2D1909))
            case .cloud: ("흐림", "cloud.fill", UIColor(hex: 0x5A6675), .white)
            case .rain: ("비", "cloud.rain.fill", UIColor(hex: 0x2263A9), .white)
            case .wind: ("강풍", "wind", UIColor(hex: 0x633A88), .white)
            case .snow: ("눈", "snowflake", UIColor(hex: 0xA9DDF7), UIColor(hex: 0x18293F))
            case .unavailable: ("미확인", "questionmark", UIColor(hex: 0x5A6675), .white)
            }
        }
    }

    private struct Area {
        let region: Region
        let name: String
        /// 지도 위 위치(0~1).
        let point: CGPoint
    }

    weak var editingCourse: WeatherCourseViewController?

    // 지도상의 시내 권역과 읍을 구분한다. 서로 겹치는 시 전체나 주소 문자열로 추정하지 않는다.
    private enum Region {
        case jeju, seogwipo, seongsan, aewol

        var weatherRegion: TravelRegion {
            switch self {
            case .jeju: .north
            case .seogwipo: .south
            case .seongsan: .east
            case .aewol: .west
            }
        }

        func contains(_ place: Place) -> Bool {
            switch self {
            case .jeju: place.region == "jejuCity" && place.area == "north"
            case .seogwipo: place.region == "seogwipoCity" && place.area == "south"
            case .seongsan: place.region == "seogwipoCity" && place.district == "성산읍"
            case .aewol: place.region == "jejuCity" && place.district == "애월읍"
            }
        }
    }

    /// `point`는 메인 지도와 같은 섬 일러스트(JejuIslandMap, 3:2) 위에서 날씨 아이콘을 놓을 위치(비율).
    private let areas: [Area] = [
        Area(region: .jeju, name: "제주시", point: CGPoint(x: 0.40, y: 0.34)),
        Area(region: .seogwipo, name: "서귀포", point: CGPoint(x: 0.44, y: 0.69)),
        Area(region: .seongsan, name: "성산", point: CGPoint(x: 0.68, y: 0.42)),
        Area(region: .aewol, name: "애월", point: CGPoint(x: 0.14, y: 0.60)),
    ]

    private lazy var selected: Int? = {
        let start = TripStartStore.resolved
        let region = start.region == .all ? TravelRegion.nearest(to: start.coordinate) : start.region
        return areas.firstIndex { $0.region.weatherRegion == region }
    }()
    private var ranking: (region: Region, revision: UUID, preferences: Set<TravelPreference>, ids: [String])?
    private var weatherByRegion: [Region: CurrentWeather] = [:]
    private var missingRegions: Set<Region> = []
    private var weatherTask: Task<Void, Never>?
    private var isWeatherVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated),
                                               name: PlaceCatalog.didChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshWeather),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopWeather),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isWeatherVisible = true
        refreshWeather()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isWeatherVisible = false
        stopWeather()
    }

    isolated deinit {
        weatherTask?.cancel()
    }

    @objc private func refreshWeather() {
        guard isWeatherVisible, weatherTask == nil, UIApplication.shared.applicationState == .active else { return }
        let regions = areas.map(\.region)
        weatherTask = Task { [weak self] in
            while !Task.isCancelled {
                let readings = await withTaskGroup(of: (Region, CurrentWeather?).self) { group in
                    for region in regions {
                        let coordinate = region.weatherRegion.weatherCoordinate
                        group.addTask {
                            let weather = try? await OpenMeteoWeather.fetch(latitude: coordinate.latitude,
                                                                          longitude: coordinate.longitude)
                            return (region, weather)
                        }
                    }
                    var readings: [Region: CurrentWeather] = [:]
                    for await (region, weather) in group { readings[region] = weather }
                    return readings
                }
                guard !Task.isCancelled else { break }
                let missing = Set(regions).subtracting(readings.keys)
                self?.applyWeather(readings, missing: missing)
                let now = Date.now
                let retry = now.addingTimeInterval(15)
                let next = regions.map { readings[$0]?.nextSampleCheck(after: now) ?? retry }.min() ?? retry
                try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSince(now))))
            }
        }
    }

    @objc private func stopWeather() {
        weatherTask?.cancel()
        weatherTask = nil
    }

    private func applyWeather(_ readings: [Region: CurrentWeather], missing: Set<Region>) {
        let updated = weatherByRegion.merging(readings) { _, current in current }
        guard weatherByRegion != updated || missingRegions != missing else { return }
        weatherByRegion = updated
        missingRegions = missing
        reload()
    }

    private func weatherLabel(for area: Area) -> String {
        let weather = weatherByRegion[area.region]
        return "\(area.name) · \(weather?.conditionName ?? "미확인")"
    }

    @objc private func catalogUpdated() {
        if view.window != nil { reload() }
    }

    private func selectArea(_ index: Int) {
        guard selected != index else { return }
        selected = index
        reload()
        scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: false)
    }

    // 날씨가 아직 없거나 갱신에 실패한 동안에도 야외 후보를 먼저 노출하지 않는다.
    private func requiresIndoor(in region: Region, plan: String) -> Bool {
        if plan == "B" || missingRegions.contains(region) { return true }
        switch Condition(weatherByRegion[region]) {
        case .clear, .cloud: return false
        case .rain, .wind, .snow, .unavailable: return true
        }
    }

    private func candidates(in region: Region, excluding included: Set<String>, indoorOnly: Bool) -> [Place] {
        let catalog = PlaceCatalog.shared
        let preferences = TravelPreference.selected
        if ranking?.region != region || ranking?.revision != catalog.revision || ranking?.preferences != preferences {
            let places = catalog.places.filter {
                region.contains($0) && $0.area != "central" && $0.category != "lodging"
                    && !["편의시설", "교통·주차"].contains($0.filter)
            }
            let ranked = TravelPreference.ranked(places, by: preferences)
            ranking = (region, catalog.revision, preferences, ranked.map(\.id))
        }
        // 순위는 재사용하되 날씨와 선택 코스가 바뀔 때마다 필터링한 뒤 5곳을 뽑는다.
        let places = (ranking?.ids ?? []).lazy.compactMap { catalog.byID[$0] }.filter {
            !included.contains($0.id) && (!indoorOnly || $0.isIndoor == true)
        }
        return Array(places.prefix(5))
    }

    override func buildContent() -> [UIView] {
        let area = selected.map { areas[$0] }
        var views: [UIView] = [
            heading(area.map { "\($0.name)에서 갈 곳" } ?? "지역을 선택해 주세요", size: 28),
            mapView(),
            weatherLegend()
        ]
        if let area {
            let label = weatherLabel(for: area)
            if let weather = weatherByRegion[area.region] {
                let status = missingRegions.contains(area.region) ? " · 갱신 실패" : ""
                views.append(bodyText("\(label) · \(weather.temperatureText)\n\(weather.detail)\(status)"))
            } else {
                let status = missingRegions.contains(area.region) ? "날씨를 불러오지 못했어요" : "현재 날씨를 불러오는 중"
                views.append(bodyText("\(area.name) · \(status)"))
            }
        }
        if let area, let course = editingCourse {
            let plan = course.plan
            let planName = CoursePlan(key: plan).displayName
            let category = JejuSample.categoryIndex
            views.append(heading("현재 \(planName) 코스에 추가 · \(course.ids.count)곳 선택됨", size: 18))
            let indoorOnly = requiresIndoor(in: area.region, plan: plan)
            let places = candidates(in: area.region, excluding: Set(course.ids), indoorOnly: indoorOnly)
            if places.isEmpty {
                let kind = indoorOnly ? "실내 장소" : "장소"
                views.append(bodyText("추가할 \(kind)가 없어요. 지도에서 다른 지역을 선택해 보세요."))
            } else if indoorOnly {
                views.append(bodyText("실내로 확인된 장소만 보여드려요."))
            }
            for place in places {
                let card = course.candidateCard(place: place) { [weak self, weak course] in
                    guard let self, let course, let selected = self.selected,
                          self.areas[selected].region == area.region,
                          course.plan == plan, JejuSample.categoryIndex == category,
                          !course.ids.contains(place.id),
                          let current = PlaceCatalog.shared.byID[place.id], area.region.contains(current),
                          !self.requiresIndoor(in: area.region, plan: plan) || current.isIndoor == true else { return }
                    course.replacePlaceIDs(with: course.ids + [place.id])
                    self.reload()
                    self.showToast("\(place.name) · \(planName) 코스에 추가했어요.", bottomOffset: 98, duration: 1.5)
                }
                card.accessibilityHint = "현재 \(planName) 코스에 추가합니다"
                views.append(card)
            }
        }
        return views
    }

    private func weatherIcon(for condition: Condition) -> UIImageView {
        let appearance = condition.appearance
        let configuration = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        let icon = UIImageView(image: UIImage(systemName: appearance.symbol, withConfiguration: configuration))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.contentMode = .center
        icon.backgroundColor = appearance.background
        icon.tintColor = appearance.foreground
        icon.layer.cornerRadius = 11
        icon.layer.borderWidth = 1.5
        icon.layer.borderColor = UIColor.white.cgColor
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 22),
            icon.heightAnchor.constraint(equalToConstant: 22),
        ])
        return icon
    }

    private func weatherLegend() -> UIView {
        let present = areas.map { Condition(weatherByRegion[$0.region]) }
        let conditions = Condition.allCases.filter { present.contains($0) }
        let items = conditions.map { condition in
            let name = condition.appearance.name
            let label = JejuUI.label(name, size: 13, weight: .semibold, color: pagePalette.ink)
            let item = JejuUI.stack(.horizontal, spacing: 5, [weatherIcon(for: condition), label])
            item.alignment = .center
            item.isAccessibilityElement = true
            item.accessibilityLabel = name
            return item
        }
        return JejuUI.stack(.horizontal, spacing: 8, items).distributed()
    }

    private func mapView() -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        let image = UIImageView(image: UIImage(named: "JejuIslandMap"))
        image.contentMode = .scaleAspectFit
        image.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(image)
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: container.topAnchor),
            image.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            image.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            container.heightAnchor.constraint(equalTo: container.widthAnchor, multiplier: 2.0 / 3.0),
        ])

        for (index, area) in areas.enumerated() {
            let isSelected = index == selected
            let icon = weatherIcon(for: Condition(weatherByRegion[area.region]))
            let name = weatherLabel(for: area)
            let label = PaddedLabel(text: name,
                                    size: 13, weight: .heavy, color: .white,
                                    background: UIColor(hex: isSelected ? 0x26296C : 0x18293F))
            label.allowShrink()
            label.isUserInteractionEnabled = false
            label.accessibilityElementsHidden = true
            container.addSubview(icon)
            container.addSubview(label)
            let xRatio = NSLayoutConstraint(item: icon, attribute: .centerX, relatedBy: .equal, toItem: container,
                                            attribute: .trailing, multiplier: area.point.x, constant: 0)
            let yRatio = NSLayoutConstraint(item: icon, attribute: .centerY, relatedBy: .equal, toItem: container,
                                            attribute: .bottom, multiplier: area.point.y, constant: 0)
            NSLayoutConstraint.activate([
                xRatio, yRatio,
                label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 5),
                label.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor),
                label.centerYAnchor.constraint(equalTo: icon.centerYAnchor, constant: area.region == .aewol ? -9 : 0),
            ])
            let target = UIControl()
            target.translatesAutoresizingMaskIntoConstraints = false
            target.isAccessibilityElement = true
            target.accessibilityLabel = name
            target.accessibilityTraits = isSelected ? [.button, .selected] : .button
            target.addAction(UIAction { [weak self] _ in self?.selectArea(index) }, for: .touchUpInside)
            container.addSubview(target)
            NSLayoutConstraint.activate([
                target.leadingAnchor.constraint(equalTo: icon.centerXAnchor, constant: -22),
                target.trailingAnchor.constraint(greaterThanOrEqualTo: icon.centerXAnchor, constant: 22),
                target.trailingAnchor.constraint(equalTo: label.trailingAnchor),
                target.centerYAnchor.constraint(equalTo: label.centerYAnchor),
                target.heightAnchor.constraint(equalToConstant: 44)
            ])
            if isSelected {
                icon.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
            }
        }
        return container
    }
}
