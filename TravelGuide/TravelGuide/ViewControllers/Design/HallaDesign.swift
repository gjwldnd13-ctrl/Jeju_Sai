import UIKit

extension FlowPalette {
    /// HTML 시안의 한라산 전용 색. 다른 메뉴의 공통 팔레트에는 영향을 주지 않는다.
    static let hallasan = FlowPalette(
        sheet: UIColor(light: UIColor(hex: 0xF6F0E6), dark: UIColor(hex: 0x17232C)),
        ink: UIColor(light: UIColor(hex: 0x231F2B), dark: UIColor(hex: 0xF7F5EF)),
        muted: UIColor(light: UIColor(hex: 0x6E626B), dark: UIColor(hex: 0xC2D1D8)),
        line: UIColor(light: UIColor(hex: 0xE5D9C8), dark: UIColor(hex: 0x455861)),
        option: UIColor(light: UIColor(hex: 0xF2EBE3), dark: UIColor(hex: 0x2A3D49)),
        card: UIColor(light: UIColor(hex: 0xFCF7F0), dark: UIColor(hex: 0x22333E)),
        accent: UIColor(hex: 0x3049D8), accentText: .white,
        cta: UIColor(hex: 0xFFAB6E), ctaText: UIColor(hex: 0x231F2B),
        hero: UIColor(light: UIColor(hex: 0x26296C), dark: UIColor(hex: 0x252C78)))
}

/// 반복되는 카드의 배치·여백·크기는 Hallasan.storyboard의 템플릿 장면에 둔다.
enum HallaDesign {
    static func configureRecommendations(_ planner: inout HallaPlanner) {
        planner.preferences = TravelPreference.selected
        let start = TripStartStore.current
        planner.origin = start?.source == .gps ? start?.coordinate : nil
    }

    /// 기본 화면에는 핵심 상태만 남기고 개별 마감 안내는 펼쳐서 확인한다.
    static func entryDetails(_ planner: HallaPlanner, course: HallaCourse, expanded: Bool = false,
                             onToggle: ((Bool) -> Void)? = nil) -> UIView {
        let box = view("hallaEntryDetails")
        let summary = HallaUI.entrySummary(planner, course: course)
        label(box, 111, summary.text, color: summary.tone == .ok ? FlowPalette.hallasan.muted : UIColor(hex: 0xC0261A))
        let details = box.viewWithTag(130) as! UIStackView
        details.addArrangedSubview(HallaUI.entryBanners(planner, course: course))
        let button = box.viewWithTag(131) as! UIButton
        func configuration(expanded: Bool) -> UIButton.Configuration {
            var config = button.configuration ?? .plain()
            config.baseForegroundColor = FlowPalette.hallasan.ink
            config.background.backgroundColor = FlowPalette.hallasan.option
            config.cornerStyle = .capsule
            config.contentInsets = .init(top: 8, leading: 12, bottom: 8, trailing: 12)
            var title = AttributedString(expanded ? "접기" : "상세")
            title.font = .systemFont(ofSize: 12, weight: .bold)
            config.attributedTitle = title
            config.image = UIImage(systemName: expanded ? "chevron.up" : "chevron.down",
                                   withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold))
            config.imagePlacement = .trailing
            config.imagePadding = 6
            return config
        }
        let collapsedConfiguration = configuration(expanded: false)
        let expandedConfiguration = configuration(expanded: true)
        details.isHidden = !expanded
        button.configuration = expanded ? expandedConfiguration : collapsedConfiguration
        button.accessibilityLabel = expanded ? "입산·통제·하산 시간 상세 닫기" : "입산·통제·하산 시간 상세 보기"
        button.accessibilityValue = expanded ? "펼쳐짐" : "접힘"
        button.addAction(UIAction { [weak details, weak button] _ in
            guard let details, let button else { return }
            details.isHidden.toggle()
            onToggle?(!details.isHidden)
            button.configuration = details.isHidden ? collapsedConfiguration : expandedConfiguration
            button.accessibilityLabel = details.isHidden ? "입산·통제·하산 시간 상세 보기" : "입산·통제·하산 시간 상세 닫기"
            button.accessibilityValue = details.isHidden ? "접힘" : "펼쳐짐"
        }, for: .touchUpInside)
        return box
    }

    static func courseCard(_ course: HallaCourse, planner: HallaPlanner, selectedID: String?, onTap: @escaping () -> Void) -> UIView {
        let palette = FlowPalette.hallasan
        let card = view("hallaCourseCard") as! HallaDesignCard
        let recommended = planner.recommended()?.id == course.id
        let selected = selectedID == course.id
        let manuallySelected = selected && !recommended
        card.style = selected ? .selected : .card
        card.subviews.forEach { $0.isUserInteractionEnabled = false }
        image(card, 112, named: course.art)
        label(card, 111, course.name)
        label(card, 113, course.shortSummary, color: palette.muted)
        label(card, 114, recommended ? "추천" : (manuallySelected ? "선택됨" : nil),
              color: manuallySelected ? palette.accent : UIColor(hex: 0x8F3C14))
        card.viewWithTag(114)?.backgroundColor = manuallySelected
            ? UIColor(light: UIColor(hex: 0xE8ECFF), dark: UIColor(hex: 0xD8DFFF))
            : UIColor(hex: 0xFFEBDD)
        let sections = course.difficultySections
        let hardest = sections.min { $0.difficulty < $1.difficulty }?.difficultyLabel
        let level = sections.allSatisfy { $0.difficultyLabel != nil } ? hardest : nil
        label(card, 115, level.map { "\(course.type) · 최고 난이도 \($0)" } ?? course.type, color: palette.muted)
        (card.viewWithTag(117) as? UIImageView)?.tintColor = palette.muted
        facts(in: card, course: course)
        let candidate = planner.candidates().first { $0.course.id == course.id }
        label(card, 116, candidate?.additionalReason, color: palette.muted)
        (card.viewWithTag(130) as! UIStackView).addArrangedSubview(HallaUI.compactEntryBanner(planner, course: course))
        card.accessibilityLabel = "\(course.name)\(recommended ? ", 추천" : (manuallySelected ? ", 선택됨" : ""))"
        card.isAccessibilityElement = true
        card.accessibilityHint = "코스 설명과 전체 구간 난이도를 확인합니다."
        card.accessibilityTraits = selected ? [.button, .selected] : .button
        card.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        return card
    }

    static func applyFooter(to sheet: FlowSheetView) {
        var config = sheet.footerButton.configuration
        config?.baseBackgroundColor = FlowPalette.hallasan.cta
        config?.baseForegroundColor = FlowPalette.hallasan.ctaText
        sheet.footerButton.configuration = config
        sheet.viewWithTag(170)?.tintColor = FlowPalette.hallasan.ctaText
    }

    static func view(_ identifier: String) -> UIView {
        let template = UIStoryboard(name: "Hallasan", bundle: nil)
            .instantiateViewController(withIdentifier: identifier)
        let view = template.view!
        view.translatesAutoresizingMaskIntoConstraints = false
        applyTextColor(in: view)
        return view
    }

    private static func applyTextColor(in view: UIView) {
        // 버튼 글자색은 선택 상태별 configuration에서 관리한다.
        guard !(view is UIButton) else { return }
        if let label = view as? UILabel { label.textColor = FlowPalette.hallasan.ink }
        view.subviews.forEach { applyTextColor(in: $0) }
    }

    static func label(_ view: UIView, _ tag: Int, _ text: String?, color: UIColor? = nil) {
        let label = view.viewWithTag(tag) as! UILabel
        label.text = text
        label.textColor = color ?? FlowPalette.hallasan.ink
        label.isHidden = text?.isEmpty != false
    }

    static func image(_ view: UIView, _ tag: Int, named name: String) {
        (view.viewWithTag(tag) as! UIImageView).image = UIImage(named: name)
    }

    static func choices(in view: UIView, firstTag: Int, titles: [String], selected: Int,
                        onSelect: @escaping (Int) -> Void) {
        let palette = FlowPalette.hallasan
        for (index, title) in titles.enumerated() {
            let button = view.viewWithTag(firstTag + index) as! UIButton
            var config = button.configuration ?? .filled()
            var text = AttributedString(title)
            text.font = .systemFont(ofSize: 12, weight: .heavy)
            config.attributedTitle = text
            config.baseBackgroundColor = selected == index ? palette.accent : palette.option
            config.baseForegroundColor = selected == index ? palette.accentText : palette.ink
            config.background.strokeColor = selected == index ? palette.accent : palette.line
            config.background.strokeWidth = 1
            button.configuration = config
            button.isSelected = selected == index
            button.accessibilityTraits = selected == index ? [.button, .selected] : .button
            button.addAction(UIAction { _ in onSelect(index) }, for: .touchUpInside)
        }
    }

    static func facts(in view: UIView, course: HallaCourse, onHero: Bool = false) {
        let palette = FlowPalette.hallasan
        let facts = course.durationFacts + [course.requiresReservation ? "예약 필수" : "예약 불필요"]
        for index in 0..<3 {
            let text = facts.indices.contains(index) ? facts[index] : nil
            label(view, 121 + index, text, color: onHero ? .white : palette.ink)
            let tag = view.viewWithTag(121 + index)!
            tag.backgroundColor = onHero ? UIColor.white.withAlphaComponent(0.14) : palette.option
        }
    }
}

/// 카드의 상태색만 코드에서 바꾸고, 모서리와 내부 배치는 스토리보드에서 정한다.
final class HallaDesignCard: UIControl {
    enum Style { case card, option, route, selected }
    var style: Style = .card { didSet { applyStyle() } }

    override func awakeFromNib() {
        super.awakeFromNib()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (card: HallaDesignCard, _) in
            card.applyStyle()
        }
        applyStyle()
    }

    private func applyStyle() {
        let palette = FlowPalette.hallasan
        switch style {
        case .card: backgroundColor = palette.card
        case .option: backgroundColor = palette.option
        case .route: backgroundColor = palette.hero
        case .selected:
            backgroundColor = UIColor(light: UIColor(hex: 0xF3F5FF), dark: UIColor(hex: 0x25304F))
        }
        layer.borderWidth = style == .selected ? 1.5 : (style == .card ? 1 : 0)
        layer.borderColor = (style == .selected ? palette.accent : palette.line).resolvedColor(with: traitCollection).cgColor
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard style == .route else { return }
        let center = CGPoint(x: bounds.width + 25, y: -6)
        for (radius, alpha) in [(CGFloat(77), CGFloat(0.08)), (CGFloat(102), CGFloat(0.05))] {
            let ring = UIBezierPath(arcCenter: center, radius: radius, startAngle: 0,
                                    endAngle: .pi * 2, clockwise: true)
            ring.lineWidth = 24
            UIColor.white.withAlphaComponent(alpha).setStroke()
            ring.stroke()
        }
    }
}

/// 시안의 작은 정보 태그. 라벨의 배치와 글꼴은 스토리보드에서 지정한다.
final class HallaFactLabel: UILabel {
    private let insets = UIEdgeInsets(top: 3, left: 6, bottom: 3, right: 6)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right,
                      height: size.height + insets.top + insets.bottom)
    }
}
