import UIKit

/// 비 피하기 화면. 지금 날씨가 나은 권역을 지도와 목록으로 보여 주고, 그 권역에서 갈 곳으로 이어 준다.
final class AvoidViewController: PageViewController {
    private enum Condition {
        case rain, clear, cloud
    }

    private struct Area {
        let region: Region
        let name: String
        let label: String
        let condition: Condition
        let detail: String
        /// 지도 위 위치(0~1).
        let point: CGPoint
        let isRecommended: Bool
        let isMine: Bool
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
        Area(region: .jeju, name: "제주시", label: "제주시 · 비", condition: .rain, detail: "차로 약 35분 · 16시쯤 그쳐요", point: CGPoint(x: 0.39, y: 0.30), isRecommended: false, isMine: false),
        Area(region: .seogwipo, name: "서귀포", label: "서귀포 · 맑음", condition: .clear, detail: "차로 약 50분 · 저녁까지 맑음", point: CGPoint(x: 0.42, y: 0.69), isRecommended: true, isMine: false),
        Area(region: .seongsan, name: "성산", label: "성산 · 흐림", condition: .cloud, detail: "차로 약 1시간 20분 · 비는 안 와요", point: CGPoint(x: 0.69, y: 0.39), isRecommended: false, isMine: false),
        Area(region: .aewol, name: "애월", label: "애월 · 비 (내 위치)", condition: .rain, detail: "16시쯤 그쳐요", point: CGPoint(x: 0.13, y: 0.59), isRecommended: false, isMine: true),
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
            mapView()
        ]
        if let area, let course = editingCourse {
            let plan = course.plan
            let category = JejuSample.categoryIndex
            views.append(bodyText("\(area.label) · 예시 날씨"))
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
        views.append(contentsOf: areas.enumerated().map { areaRow(index: $0.offset, area: $0.element) })
        return views
    }

    private func dotColor(_ condition: Condition) -> UIColor {
        switch condition {
        case .rain: UIColor(hex: 0x26296C)
        case .clear: UIColor(hex: 0xF29A55)
        case .cloud: UIColor(hex: 0xFFFFFF)
        }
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
            let dot = UIView()
            dot.backgroundColor = dotColor(area.condition)
            dot.layer.cornerRadius = 9
            dot.layer.borderWidth = 3
            dot.layer.borderColor = (area.condition == .cloud ? UIColor(hex: 0x8A8F99) : .white).cgColor
            dot.translatesAutoresizingMaskIntoConstraints = false
            let label = JejuUI.label(area.label.replacingOccurrences(of: " (내 위치)", with: " (나)"), size: 13, weight: .heavy, color: pagePalette.ink)
            container.addSubview(dot)
            container.addSubview(label)
            let xRatio = NSLayoutConstraint(item: dot, attribute: .centerX, relatedBy: .equal, toItem: container,
                                            attribute: .trailing, multiplier: area.point.x, constant: 0)
            let yRatio = NSLayoutConstraint(item: dot, attribute: .centerY, relatedBy: .equal, toItem: container,
                                            attribute: .bottom, multiplier: area.point.y, constant: 0)
            NSLayoutConstraint.activate([
                xRatio, yRatio,
                dot.widthAnchor.constraint(equalToConstant: 18), dot.heightAnchor.constraint(equalToConstant: 18),
                label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 5),
                label.centerYAnchor.constraint(equalTo: dot.centerYAnchor),
            ])
            let target = UIControl()
            target.translatesAutoresizingMaskIntoConstraints = false
            target.isAccessibilityElement = true
            target.accessibilityLabel = area.label
            target.accessibilityTraits = index == selected ? [.button, .selected] : .button
            target.addAction(UIAction { [weak self] _ in self?.selectArea(index) }, for: .touchUpInside)
            container.addSubview(target)
            NSLayoutConstraint.activate([
                target.leadingAnchor.constraint(equalTo: dot.centerXAnchor, constant: -22),
                target.trailingAnchor.constraint(greaterThanOrEqualTo: dot.centerXAnchor, constant: 22),
                target.trailingAnchor.constraint(equalTo: label.trailingAnchor),
                target.centerYAnchor.constraint(equalTo: dot.centerYAnchor),
                target.heightAnchor.constraint(equalToConstant: 44)
            ])
            label.isAccessibilityElement = false
            if index == selected {
                dot.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
            }
        }
        return container
    }

    private func areaRow(index: Int, area: Area) -> UIView {
        let isSelected = index == selected
        let control = UIControl()
        control.backgroundColor = isSelected ? UIColor(hex: 0x26296C) : pagePalette.card
        control.layer.cornerRadius = 22
        control.layer.borderWidth = isSelected ? 0 : 1
        control.layer.borderColor = pagePalette.line.cgColor

        let title = JejuUI.label(area.label, size: 20, weight: .heavy, color: isSelected ? .white : pagePalette.ink)
        let detail = JejuUI.label(area.detail, size: 15, color: isSelected ? UIColor(hex: 0xDCE0FF) : pagePalette.muted)
        let text = JejuUI.stack(.vertical, spacing: 4, [title, detail])
        var arranged: [UIView] = [text]
        if area.isRecommended {
            arranged.append(PaddedLabel(text: "추천", size: 14, weight: .heavy, color: UIColor(hex: 0x2B1A0D), background: UIColor(hex: 0xF4B860)))
        }
        let row = JejuUI.stack(.horizontal, spacing: 8, arranged)
        row.alignment = .center
        row.isUserInteractionEnabled = false
        control.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: control.topAnchor, constant: 18),
            row.bottomAnchor.constraint(equalTo: control.bottomAnchor, constant: -18),
            row.leadingAnchor.constraint(equalTo: control.leadingAnchor, constant: 22),
            row.trailingAnchor.constraint(equalTo: control.trailingAnchor, constant: -18),
        ])
        control.accessibilityLabel = "\(area.label), \(area.detail)" + (area.isRecommended ? ", 추천" : "")
        control.accessibilityTraits = isSelected ? [.button, .selected] : .button
        control.addAction(UIAction { [weak self] _ in
            self?.selectArea(index)
        }, for: .touchUpInside)
        return control
    }
}
