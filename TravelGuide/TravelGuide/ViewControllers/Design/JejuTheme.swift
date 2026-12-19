import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

/// 바텀 시트 화면(발견, 날씨 지도, 코스)이 쓰는 색 모음.
/// `warm`은 로컬 무드, `cool`은 날씨 지도용이다.
struct FlowPalette {
    let sheet: UIColor
    let ink: UIColor
    let muted: UIColor
    let line: UIColor
    let option: UIColor
    let card: UIColor
    let accent: UIColor
    let accentText: UIColor
    let cta: UIColor
    let ctaText: UIColor
    let hero: UIColor
    /// 시트 안 하단 탭 바에서 현재 탭을 칠하는 색.
    var selected: UIColor = UIColor(light: UIColor(hex: 0xFAE0CE), dark: UIColor(hex: 0x414569))

    static let warm = FlowPalette(
        sheet: UIColor(light: UIColor(hex: 0xFFFAF0), dark: UIColor(hex: 0x17232C)),
        ink: UIColor(light: UIColor(hex: 0x231F2B), dark: UIColor(hex: 0xF7F5EF)),
        muted: UIColor(light: UIColor(hex: 0x6E626B), dark: UIColor(hex: 0xC2D1D8)),
        line: UIColor(light: UIColor(hex: 0xE5D9C8), dark: UIColor(hex: 0x455861)),
        option: UIColor(light: UIColor(hex: 0xF2EBE3), dark: UIColor(hex: 0x2A3D49)),
        card: UIColor(light: UIColor(hex: 0xFCF7F0), dark: UIColor(hex: 0x22333E)),
        accent: UIColor(hex: 0x3049D8), accentText: .white,
        cta: UIColor(hex: 0xB84A14), ctaText: .white, hero: UIColor(hex: 0x26296C))

    static let cool = FlowPalette(
        sheet: UIColor(light: UIColor(hex: 0xEEF3FC), dark: UIColor(hex: 0x141F32)),
        ink: UIColor(light: UIColor(hex: 0x18293F), dark: UIColor(hex: 0xEEF4FF)),
        muted: UIColor(light: UIColor(hex: 0x4E6079), dark: UIColor(hex: 0xBBCDE3)),
        line: UIColor(light: UIColor(hex: 0xC5D3E8), dark: UIColor(hex: 0x415774)),
        option: UIColor(light: UIColor(hex: 0xDCE6F5), dark: UIColor(hex: 0x2B405F)),
        card: UIColor(light: UIColor(hex: 0xF7FAFF), dark: UIColor(hex: 0x1E304A)),
        accent: UIColor(hex: 0xA9D4FF), accentText: UIColor(hex: 0x18293F),
        cta: UIColor(hex: 0xA9D4FF), ctaText: UIColor(hex: 0x18293F), hero: UIColor(hex: 0x1F3A68), selected: UIColor(light: UIColor(hex: 0xCEE5FC), dark: UIColor(hex: 0x324969)))
}

enum JejuUI {
    static func label(_ text: String = "", size: CGFloat, weight: UIFont.Weight = .regular,
                      color: UIColor, lines: Int = 1) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = lines
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }

    static func stack(_ axis: NSLayoutConstraint.Axis, spacing: CGFloat = 0, _ views: [UIView] = []) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = axis
        stack.spacing = spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    /// 어두운 반투명 원형 아이콘 버튼. 사진 위 머리글에 쓴다.
    static func circleButton(symbol: String, label: String) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold))
        config.baseBackgroundColor = UIColor(hex: 0x1B2530, alpha: 0.72)
        config.baseForegroundColor = .white
        config.cornerStyle = .capsule
        let button = UIButton(configuration: config)
        button.accessibilityLabel = label
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([button.widthAnchor.constraint(equalToConstant: 44),
                                     button.heightAnchor.constraint(equalToConstant: 44)])
        return button
    }

    static func cardShadow(_ view: UIView) {
        view.layer.shadowColor = UIColor(hex: 0x1A2D3A).cgColor
        view.layer.shadowOpacity = 0.10
        view.layer.shadowRadius = 8
        view.layer.shadowOffset = CGSize(width: 0, height: 3)
    }
}

/// 선택 상태를 가진 둥근 선택 버튼(칩, 분할 버튼 공통).
final class OptionButton: UIButton {
    private let palette: FlowPalette
    private let titleText: String
    private let fontSize: CGFloat

    init(title: String, palette: FlowPalette, height: CGFloat = 42, fontSize: CGFloat = 14) {
        self.palette = palette
        self.titleText = title
        self.fontSize = fontSize
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
        isSelected = false
        applyStyle()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isSelected: Bool {
        didSet { applyStyle() }
    }

    private func applyStyle() {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        config.titleAlignment = .center
        config.baseBackgroundColor = isSelected ? palette.accent : palette.option
        config.baseForegroundColor = isSelected ? palette.accentText : palette.ink
        config.background.strokeColor = isSelected ? palette.accent : palette.line
        config.background.strokeWidth = 1
        var title = AttributedString(titleText)
        title.font = .systemFont(ofSize: fontSize, weight: isSelected ? .heavy : .bold)
        config.attributedTitle = title
        configuration = config
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}

/// 사진 위를 어둡게 덮는 그라데이션. 코드에서는 색을 정해 만들고, 스토리보드에서는 아래 하위 클래스를 쓴다.
class ScrimView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(colors: [UIColor], locations: [NSNumber]) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        configure(colors: colors, locations: locations)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func configure(colors: [UIColor], locations: [NSNumber]) {
        isUserInteractionEnabled = false
        let gradient = layer as! CAGradientLayer
        gradient.colors = colors.map(\.cgColor)
        gradient.locations = locations
    }
}

/// 화면 위쪽을 어둡게 해서 머리글 글자를 읽기 쉽게 한다.
final class TopScrimView: ScrimView {
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure(colors: [UIColor(hex: 0x0A1018, alpha: 0.55), UIColor(hex: 0x0A1018, alpha: 0)], locations: [0, 1])
    }
}

/// 화면 아래쪽을 어둡게 해서 사진 위 글자를 읽기 쉽게 한다.
final class BottomScrimView: ScrimView {
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure(colors: [UIColor(hex: 0x0A1018, alpha: 0), UIColor(hex: 0x0A1018, alpha: 0.78)], locations: [0, 1])
    }
}

/// 장소 목록과 상세, 코스 시트에서 사용하는 공통 동작 버튼.
extension JejuUI {
    static func actionStyle(_ title: String, primary: Bool, symbol: String? = nil, size: CGFloat = 14) -> UIButton.Configuration {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .fixed
        config.background.cornerRadius = 14
        config.baseBackgroundColor = primary ? PagePalette.cream.cta : PagePalette.adaptive.card
        config.baseForegroundColor = primary ? .white : PagePalette.adaptive.ink
        if !primary {
            config.background.strokeWidth = 1
            config.background.strokeColor = PagePalette.adaptive.line
        }
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: size, weight: .heavy)
        config.attributedTitle = text
        config.image = symbol.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .bold)) }
        config.imagePlacement = .trailing
        config.imagePadding = 5
        config.contentInsets = .init(top: 0, leading: 4, bottom: 0, trailing: 4)
        return config
    }

    static func placeButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(configuration: actionStyle(title, primary: primary))
        button.titleLabel?.numberOfLines = 1
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.78
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}

/// 상세 본문을 다시 그려도 하단 버튼의 위치와 스크롤 여백은 유지한다.
final class PlaceActionBar: UIView {
    @IBOutlet private weak var buttons: UIStackView!

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    init(in host: UIViewController, scroll: UIScrollView) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = PagePalette.adaptive.background
        host.view.addSubview(self)
        let stack = JejuUI.stack(.horizontal, spacing: 8)
        addSubview(stack)
        buttons = stack
        let safe = host.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: host.view.leadingAnchor),
            trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
            bottomAnchor.constraint(equalTo: host.view.bottomAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -16),
        ])
        scroll.contentInset.bottom += 68
        scroll.verticalScrollIndicatorInsets.bottom += 68
    }

    func update(id: String, added: Bool, canToggle: Bool = true, course: @escaping () -> Void,
                favoriteChanged: @escaping () -> Void = {}) {
        buttons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let title = added ? (canToggle ? "코스에서 빼기" : "추가됨") : "코스에 담기"
        let add = JejuUI.placeButton(title, primary: true, action: course)
        if !added { add.configuration = JejuUI.actionStyle(title, primary: true, symbol: "plus") }
        add.configuration?.baseBackgroundColor = PagePalette.cream.accent
        add.isEnabled = canToggle
        let like = JejuUI.placeButton("저장", primary: false) {
            JourneyStore.shared.toggle(.favorite, id: id)
            favoriteChanged()
        }
        let liked = JourneyStore.shared.ids(.favorite).contains(id)
        like.configuration = JejuUI.actionStyle("저장", primary: false, symbol: liked ? "heart.fill" : "heart")
        if liked {
            like.configuration?.baseForegroundColor = UIColor(light: UIColor(hex: 0xB43C35), dark: UIColor(hex: 0xFF958D))
            like.accessibilityTraits.insert(.selected)
        }
        like.accessibilityLabel = liked ? "저장 취소" : "저장"
        buttons.distribution = .fillEqually
        [add, like].forEach(buttons.addArrangedSubview)
    }
}
