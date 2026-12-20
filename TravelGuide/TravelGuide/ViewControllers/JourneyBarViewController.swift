import UIKit

/// 모든 화면 아래에 붙는 하단 탭 바. 시안의 `.journey-nav` 모양(크림색 납작한 바, 위 구분선,
/// 아이콘 위 글자, 현재 탭의 둥근 배경)이다. 배치는 `Main.storyboard`의 `journeyBar` 장면에 있다.
final class JourneyBarViewController: UIViewController {
    /// 스토리보드에 놓인 다섯 버튼. `tag`가 탭 번호(홈, 발견, 코스, 저장, 마이)이다.
    @IBOutlet var tabButtons: [UIButton]!
    @IBOutlet weak var line: UIView!

    /// 버튼을 눌렀을 때. 인자는 탭 번호.
    var onSelect: ((Int) -> Void)?

    private static let symbols = ["house", "safari", "map", "heart", "person.crop.circle"]
    private var selectedIndex = 0
    /// 시트 안에 넣을 때 쓰는 색. `nil`이면 화면 아래에 붙는 기본 모양이다.
    private var sheetPalette: FlowPalette?

    override func viewDidLoad() {
        super.viewDidLoad()
        for button in tabButtons {
            button.addAction(UIAction { [weak self] _ in self?.onSelect?(button.tag) }, for: .touchUpInside)
        }
        applyStyle()
        update(selectedIndex: selectedIndex)
    }

    /// 시트 안에 넣는 모양으로 바꾼다. 배경 없이 시트 색 위에 올라가고, 색은 시트 팔레트를 따른다.
    func useSheetStyle(_ palette: FlowPalette) {
        sheetPalette = palette
        guard isViewLoaded else { return }
        applyStyle()
        update(selectedIndex: selectedIndex)
    }

    private func applyStyle() {
        if let sheetPalette {
            view.backgroundColor = .clear
            line.backgroundColor = sheetPalette.line
        } else {
            view.backgroundColor = FlowPalette.warm.sheet
            line.backgroundColor = PagePalette.adaptive.line
        }
    }

    /// 현재 탭을 표시한다.
    func update(selectedIndex: Int) {
        self.selectedIndex = selectedIndex
        guard isViewLoaded else { return }
        let normal = sheetPalette?.ink ?? UIColor(light: UIColor(hex: 0x6B636A), dark: UIColor(hex: 0xC2D1D8))
        let selected = sheetPalette?.ink ?? UIColor(light: UIColor(hex: 0x3049D8), dark: UIColor(hex: 0xE2E6FF))
        let selectedBackground = sheetPalette?.selected ?? UIColor(light: UIColor(hex: 0xEEF0FE), dark: UIColor(hex: 0x344770))
        for button in tabButtons {
            let isCurrent = button.tag == selectedIndex
            var config = button.configuration ?? .plain()
            config.image = UIImage(systemName: Self.symbols[button.tag])
            config.baseForegroundColor = isCurrent ? selected : normal
            config.background.backgroundColor = isCurrent ? selectedBackground : .clear
            config.background.cornerRadius = 9
            config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)
            config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
                var attributes = attributes
                attributes.font = .systemFont(ofSize: 11, weight: .heavy)
                return attributes
            }
            button.configuration = config
            button.accessibilityTraits = isCurrent ? [.button, .selected] : .button
        }
    }
}
