import UIKit

/// 비 피하기 화면. 지도에서 권역을 선택하면 그 권역에서 갈 곳을 보여 준다.
final class AvoidViewController: PageViewController {
    private enum Condition: CaseIterable {
        case clear, cloud, rain

        var appearance: (name: String, symbol: String, background: UIColor, foreground: UIColor) {
            switch self {
            case .clear: ("맑음", "sun.max.fill", UIColor(hex: 0xF29A55), UIColor(hex: 0x2D1909))
            case .cloud: ("흐림", "cloud.fill", UIColor(hex: 0x5A6675), .white)
            case .rain: ("비", "cloud.rain.fill", UIColor(hex: 0x2263A9), .white)
            }
        }
    }

    private struct Area {
        let region: Region
        let name: String
        let condition: Condition
        let detail: String
        /// 지도 위 위치(0~1).
        let point: CGPoint
        let isRecommended: Bool
        let isMine: Bool

        var label: String {
            "\(name) · \(condition.appearance.name)" + (isMine ? " (내 위치)" : "")
        }
    }

    weak var editingCourse: WeatherCourseViewController?

    // 지도상의 시내 권역과 읍을 구분한다. 서로 겹치는 시 전체나 주소 문자열로 추정하지 않는다.
    private enum Region {
        case jeju, seogwipo, seongsan, aewol

        func contains(_ place: Place) -> Bool {
            switch self {
            case .jeju: place.region == "jejuCity" && place.area == "north"
            case .seogwipo: place.region == "seogwipoCity" && place.area == "south"
            case .seongsan: place.region == "seogwipoCity" && place.district == "성산읍"
            case .aewol: place.region == "jejuCity" && place.district == "애월읍"
            }
        }
    }

    private let areas: [Area] = [
        Area(region: .jeju, name: "제주시", condition: .rain, detail: "차로 약 35분 · 16시쯤 그쳐요", point: CGPoint(x: 0.39, y: 0.30), isRecommended: false, isMine: false),
        Area(region: .seogwipo, name: "서귀포", condition: .clear, detail: "차로 약 50분 · 저녁까지 맑음", point: CGPoint(x: 0.42, y: 0.69), isRecommended: true, isMine: false),
        Area(region: .seongsan, name: "성산", condition: .cloud, detail: "차로 약 1시간 20분 · 비는 안 와요", point: CGPoint(x: 0.69, y: 0.39), isRecommended: false, isMine: false),
        Area(region: .aewol, name: "애월", condition: .rain, detail: "16시쯤 그쳐요", point: CGPoint(x: 0.13, y: 0.59), isRecommended: false, isMine: true),
    ]

    private lazy var selected = areas.firstIndex(where: \.isRecommended)
    private var ranking: (region: Region, revision: UUID, preferences: Set<TravelPreference>, ids: [String])?

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated),
                                               name: PlaceCatalog.didChange, object: nil)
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

    private func candidates(in region: Region, excluding included: Set<String>) -> [Place] {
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
        let ids = (ranking?.ids ?? []).lazy.filter { !included.contains($0) }.prefix(5)
        return ids.compactMap { catalog.byID[$0] }
    }

    override func buildContent() -> [UIView] {
        let area = selected.map { areas[$0] }
        var views: [UIView] = [
            heading(area.map { "\($0.name)에서 갈 곳" } ?? "지역을 선택해 주세요", size: 28),
            mapView(),
            weatherLegend()
        ]
        if let area {
            views.append(bodyText("\(area.label) · 예시 날씨\n\(area.detail)"))
        }
        if let area, let course = editingCourse {
            let plan = course.plan
            let category = JejuSample.categoryIndex
            views.append(heading("현재 플랜 \(plan)에 추가 · \(course.ids.count)곳 선택됨", size: 18))
            let places = candidates(in: area.region, excluding: Set(course.ids))
            if places.isEmpty {
                views.append(bodyText("추가할 장소가 없어요. 지도에서 다른 지역을 선택해 보세요."))
            }
            for place in places {
                let card = course.candidateCard(place: place) { [weak self, weak course] in
                    guard let self, let course, let selected = self.selected,
                          self.areas[selected].region == area.region,
                          course.plan == plan, JejuSample.categoryIndex == category,
                          !course.ids.contains(place.id),
                          let current = PlaceCatalog.shared.byID[place.id], area.region.contains(current) else { return }
                    course.replacePlaceIDs(with: course.ids + [place.id])
                    self.reload()
                    self.showToast("\(place.name) · 플랜 \(plan)에 추가했어요.", bottomOffset: 98, duration: 1.5)
                }
                card.accessibilityHint = "현재 플랜 \(plan)에 추가합니다"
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
        let conditions = Condition.allCases.filter { condition in areas.contains { $0.condition == condition } }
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
        let image = UIImageView(image: UIImage(named: "JejuMap"))
        image.contentMode = .scaleAspectFit
        image.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(image)
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: container.topAnchor),
            image.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            image.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            container.heightAnchor.constraint(equalTo: container.widthAnchor, multiplier: 0.64),
        ])

        for (index, area) in areas.enumerated() {
            let isSelected = index == selected
            let icon = weatherIcon(for: area.condition)
            let label = PaddedLabel(text: area.label.replacingOccurrences(of: " (내 위치)", with: " (나)"),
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
            target.accessibilityLabel = area.isRecommended ? "\(area.label), 추천" : area.label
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
