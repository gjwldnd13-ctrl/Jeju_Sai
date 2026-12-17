import UIKit

/// 비 피하기 화면. 지금 날씨가 나은 권역을 지도와 목록으로 보여 주고, 그 권역에서 갈 곳으로 이어 준다.
final class AvoidViewController: PageViewController {
    private enum Condition {
        case rain, clear, cloud
    }

    private struct Area {
        let name: String
        let label: String
        let condition: Condition
        let detail: String
        /// 지도 위 위치(0~1).
        let point: CGPoint
        let isRecommended: Bool
        let isMine: Bool
    }

    private static let showsPlaces = "WEA-VC-002-button-1-segue"

    private let areas: [Area] = [
        Area(name: "제주시", label: "제주시 · 비", condition: .rain, detail: "차로 약 35분 · 16시쯤 그쳐요", point: CGPoint(x: 0.39, y: 0.30), isRecommended: false, isMine: false),
        Area(name: "서귀포", label: "서귀포 · 맑음", condition: .clear, detail: "차로 약 50분 · 저녁까지 맑음", point: CGPoint(x: 0.42, y: 0.69), isRecommended: true, isMine: false),
        Area(name: "성산", label: "성산 · 흐림", condition: .cloud, detail: "차로 약 1시간 20분 · 비는 안 와요", point: CGPoint(x: 0.69, y: 0.39), isRecommended: false, isMine: false),
        Area(name: "애월", label: "애월 · 비 (내 위치)", condition: .rain, detail: "16시쯤 그쳐요", point: CGPoint(x: 0.13, y: 0.59), isRecommended: false, isMine: true),
    ]

    private var selected = 1

    override func buildContent() -> [UIView] {
        let area = areas[selected]
        var views: [UIView] = [
            heading("지금 맑은 쪽은\n\(area.name)\(josa(area.name))", size: 32),
            mapView(),
        ]
        views.append(contentsOf: areas.enumerated().map { areaRow(index: $0.offset, area: $0.element) })
        views.append(largeButton("\(area.name) 갈 곳 보기", filled: true, symbol: nil) { [weak self] in
            self?.go(Self.showsPlaces)
        })
        return views
    }

    /// "예요" 또는 "이에요"를 받침에 맞춰 붙인다.
    private func josa(_ name: String) -> String {
        guard let last = name.unicodeScalars.last?.value, last >= 0xAC00, last <= 0xD7A3 else { return "예요" }
        return (last - 0xAC00) % 28 > 0 ? "이에요" : "예요"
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
            if index == selected {
                dot.transform = CGAffineTransform(scaleX: 1.25, y: 1.25)
            }
        }
        container.isAccessibilityElement = true
        container.accessibilityLabel = "제주 지도, " + areas.map(\.label).joined(separator: ", ")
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
            self?.selected = index
            self?.reload()
        }, for: .touchUpInside)
        return control
    }
}
