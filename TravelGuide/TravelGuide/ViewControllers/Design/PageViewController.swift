import UIKit

/// 사진 위가 아닌 일반 페이지(저장, 마이, 장소 목록 등)가 쓰는 색 모음.
struct PagePalette {
    let background: UIColor
    let card: UIColor
    let ink: UIColor
    let muted: UIColor
    let line: UIColor
    let accent: UIColor
    let highlight: UIColor
    let cta: UIColor
    /// 채운 큰 버튼 위의 글자색.
    var ctaInk: UIColor = .white

    static let cream = PagePalette(
        background: UIColor(hex: 0xF6F0E6), card: UIColor(hex: 0xFCF7F0), ink: UIColor(hex: 0x231F2B),
        muted: UIColor(hex: 0x6E626B), line: UIColor(hex: 0xE5D9C8), accent: UIColor(hex: 0x3049D8),
        highlight: UIColor(hex: 0xF2761E), cta: UIColor(hex: 0xB84A14))

    /// 화면설계서 v1.0의 색 체계. 라이트는 크림, 다크는 청록 네이비이고 앱 설정에 따라 바뀐다.
    static let adaptive = PagePalette(
        background: UIColor(light: UIColor(hex: 0xF6F0E6), dark: UIColor(hex: 0x17232C)),
        card: UIColor(light: UIColor(hex: 0xFFFDF8), dark: UIColor(hex: 0x22333E)),
        ink: UIColor(light: UIColor(hex: 0x231F2B), dark: UIColor(hex: 0xF7F5EF)),
        muted: UIColor(light: UIColor(hex: 0x6E626B), dark: UIColor(hex: 0xC2D1D8)),
        line: UIColor(light: UIColor(hex: 0xE5D9C8), dark: UIColor(hex: 0x455861)),
        accent: UIColor(light: UIColor(hex: 0x3049D8), dark: UIColor(hex: 0x8B9DFF)),
        highlight: UIColor(light: UIColor(hex: 0xF2761E), dark: UIColor(hex: 0xFFAB6E)),
        cta: UIColor(light: UIColor(hex: 0xFF9F66), dark: UIColor(hex: 0xFFAB6E)),
        ctaInk: UIColor(light: UIColor(hex: 0x2B1A0D), dark: UIColor(hex: 0x2B1A0D)))

    static let sky = PagePalette(
        background: UIColor(hex: 0xE9F4F7), card: UIColor(hex: 0xFFFDF5), ink: UIColor(hex: 0x17323B),
        muted: UIColor(hex: 0x4F6470), line: UIColor(hex: 0xBFD3D9), accent: UIColor(hex: 0x3049D8),
        highlight: UIColor(hex: 0xF2761E), cta: UIColor(hex: 0xB84A14))
}

/// 위에 머리글(뒤로 가기, 로고)이 있고 아래가 스크롤되는 일반 페이지의 뼈대.
class PageViewController: ViewController {
    var pagePalette: PagePalette { .adaptive }

    func buildContent() -> [UIView] { [] }

    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var content: UIStackView!
    /// 뒤로 가기 버튼. 마이 화면처럼 버튼이 없는 장면에서는 연결하지 않는다.
    @IBOutlet weak var backButton: UIButton?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = pagePalette.background
        // CALayer의 CGColor는 테마가 바뀌어도 자동 갱신되지 않는다.
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (page: PageViewController, _) in
            page.backButton?.layer.borderColor = page.pagePalette.line.resolvedColor(with: page.traitCollection).cgColor
            if page.viewIfLoaded?.window != nil { page.reload() }
        }
        if let backButton {
            backButton.backgroundColor = pagePalette.card
            backButton.configuration?.baseBackgroundColor = .clear
            backButton.configuration?.baseForegroundColor = pagePalette.ink
            backButton.configuration?.image = UIImage(systemName: "chevron.left",
                                                      withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold))
            backButton.layer.borderWidth = 1
            backButton.layer.borderColor = pagePalette.line.resolvedColor(with: traitCollection).cgColor
            backButton.addAction(UIAction { [weak self] _ in self?.goBack() }, for: .touchUpInside)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        view.backgroundColor = pagePalette.background
        reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if navigationController?.topViewController !== self {
            navigationController?.setNavigationBarHidden(false, animated: animated)
        }
    }

    /// 내용을 다시 만든다.
    func reload() {
        content.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buildContent().forEach { content.addArrangedSubview($0) }
    }

    func goBack() {
        if let navigation = navigationController, navigation.viewControllers.count > 1 {
            navigation.popViewController(animated: true)
        } else if let presenter = navigationController?.presentingViewController ?? presentingViewController {
            _ = presenter
            (navigationController ?? self).dismiss(animated: true)
        } else {
            tabBarController?.selectedIndex = 0
        }
    }

    func go(_ segueIdentifier: String) {
        performSegue(withIdentifier: segueIdentifier, sender: self)
    }

    // MARK: 부품

    func heading(_ text: String, size: CGFloat = 34) -> UILabel {
        JejuUI.label(text, size: size, weight: .heavy, color: pagePalette.ink, lines: 0)
    }

    func bodyText(_ text: String, size: CGFloat = 15) -> UILabel {
        JejuUI.label(text, size: size, color: pagePalette.muted, lines: 0)
    }

    func cardContainer(_ inner: UIView, padding: CGFloat = 16, radius: CGFloat = 18) -> UIView {
        let card = UIView()
        card.backgroundColor = pagePalette.card
        card.layer.cornerRadius = radius
        card.layer.borderWidth = 1
        card.layer.borderColor = pagePalette.line.resolvedColor(with: traitCollection).cgColor
        inner.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(inner)
        NSLayoutConstraint.activate([
            inner.topAnchor.constraint(equalTo: card.topAnchor, constant: padding),
            inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -padding),
            inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: padding),
            inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -padding),
        ])
        return card
    }

    /// 채운 배경의 큰 버튼. `filled`가 `false`이면 테두리만 있는 버튼이다.
    func largeButton(_ title: String, filled: Bool, symbol: String? = "arrow.right", action: @escaping () -> Void) -> UIButton {
        var config = filled ? UIButton.Configuration.filled() : UIButton.Configuration.plain()
        config.cornerStyle = .large
        config.baseBackgroundColor = filled ? pagePalette.cta : .clear
        config.baseForegroundColor = filled ? pagePalette.ctaInk : pagePalette.ink
        config.imagePlacement = .trailing
        config.imagePadding = 8
        config.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        config.image = symbol.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(weight: .bold)) }
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 16, weight: .heavy)
        config.attributedTitle = text
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        if !filled {
            button.layer.cornerRadius = 16
            button.layer.borderWidth = 1.5
            button.layer.borderColor = pagePalette.line.resolvedColor(with: traitCollection).cgColor
        }
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }
}
