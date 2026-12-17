import UIKit

/// 사진·지도 위로 올라오는 바텀 시트. 접으면 손잡이와 주요 버튼만 보이고, 펼치면 옵션 목록이 보인다.
/// 모양과 배치는 스토리보드에 있고, 이 클래스는 색 적용과 펼침 상태만 맡는다.
final class FlowSheetView: UIView {
    @IBOutlet weak var handleButton: UIButton!
    @IBOutlet private weak var grabber: UIStackView!
    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var content: UIStackView!
    @IBOutlet weak var footerButton: UIButton!
    @IBOutlet private weak var footerIcon: UIImageView?
    /// 하단 탭 바가 들어가는 자리. 펼쳤을 때만 높이가 생긴다.
    @IBOutlet weak var tabNav: UIView!
    @IBOutlet weak var tabNavHeight: NSLayoutConstraint!

    /// 시트 안 탭 바 높이(시안의 61pt).
    static let tabNavExpandedHeight: CGFloat = 61

    var onToggle: (() -> Void)?
    var onPrimary: (() -> Void)?

    private var isExpanded = false

    override func awakeFromNib() {
        super.awakeFromNib()
        layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.18
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: -3)
        scrollView.alpha = 0
        scrollView.isUserInteractionEnabled = false

        handleButton.addAction(UIAction { [weak self] _ in self?.onToggle?() }, for: .touchUpInside)
        footerButton.addAction(UIAction { [weak self] _ in self?.onPrimary?() }, for: .touchUpInside)
        handleButton.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:))))
        for notification in [UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateHandleHint),
                                                   name: notification, object: nil)
        }
    }

    private var isSheetVisible = false

    func setSheetVisible(_ visible: Bool) {
        isSheetVisible = visible
        updateHandleHint()
    }

    @objc private func updateHandleHint() {
        let arrows = grabber.arrangedSubviews
        for arrow in arrows { arrow.layer.removeAnimation(forKey: "sheetHandlePulse") }
        grabber.layer.removeAnimation(forKey: "sheetHandleLift")
        grabber.transform = isExpanded ? CGAffineTransform(rotationAngle: .pi) : .identity
        handleButton.accessibilityHint = isExpanded ? "탭하거나 아래로 쓸어내리세요." : "탭하거나 위로 쓸어올리세요."
        guard isSheetVisible, !isExpanded, !UIAccessibility.isReduceMotionEnabled else { return }

        // 터치 영역은 고정하고 아래 화살표부터 차례로 강조한다.
        func repeatHint(_ keyPath: String, values: [NSNumber], times: [NSNumber]) -> CAKeyframeAnimation {
            let animation = CAKeyframeAnimation(keyPath: keyPath)
            animation.values = values
            animation.keyTimes = times
            animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut),
                                              count: times.count - 1)
            animation.duration = 1.6
            animation.repeatCount = .infinity
            return animation
        }
        let lift = repeatHint("transform.translation.y", values: [2, -6, 2, 2], times: [0, 0.34, 0.68, 1])
        grabber.layer.add(lift, forKey: "sheetHandleLift")
        for (index, arrow) in arrows.enumerated() {
            let peak: NSNumber = index == 0 ? 0.34 : 0.16
            let pulse = repeatHint("opacity", values: [0.4, 1, 0.4, 0.4], times: [0, peak, 0.68, 1])
            arrow.layer.add(pulse, forKey: "sheetHandlePulse")
        }
    }

    /// 화면 종류(로컬 무드, 날씨)에 맞는 색을 입힌다.
    func apply(_ palette: FlowPalette) {
        backgroundColor = palette.sheet
        let symbol = UIImage(systemName: "chevron.up", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .heavy))
        for case let arrow as UIImageView in grabber.arrangedSubviews {
            arrow.image = symbol
            arrow.tintColor = palette.ink
        }
    }

    func setPrimary(title: String, symbol: String?) {
        var config = JejuUI.actionStyle(title, primary: true, symbol: symbol, size: 17)
        if let footerIcon {
            footerIcon.image = config.image
            footerIcon.tintColor = config.baseForegroundColor
            config.image = nil
            config.titleAlignment = .leading
            config.contentInsets = .init(top: 0, leading: 15, bottom: 0, trailing: 43)
        }
        footerButton.configuration = config
        footerButton.accessibilityLabel = title
    }

    func setExpanded(_ expanded: Bool, showsTabBar: Bool) {
        isExpanded = expanded
        updateHandleHint()
        tabNavHeight.constant = expanded && showsTabBar ? Self.tabNavExpandedHeight : 0
        scrollView.alpha = expanded ? 1 : 0
        scrollView.isUserInteractionEnabled = expanded
        handleButton.accessibilityLabel = expanded ? "옵션 접기" : "옵션 펼치기"
        if !expanded { scrollView.setContentOffset(.zero, animated: false) }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let dy = gesture.translation(in: self).y
        if (dy < -24 && !isExpanded) || (dy > 24 && isExpanded) { onToggle?() }
    }
}
