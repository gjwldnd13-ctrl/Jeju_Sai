import UIKit

/// 화면 아래에 잠깐 떴다가 사라지는 안내(시안의 TO-01). 한 가지 동작 링크를 붙일 수 있다.
final class ToastView: UIView {
    private var dismissWork: DispatchWorkItem?

    init(message: String, actionTitle: String?, action: (() -> Void)?) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = UIColor(hex: 0x112E39, alpha: 0.96)
        layer.cornerRadius = 22
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.25
        layer.shadowRadius = 10
        layer.shadowOffset = CGSize(width: 0, height: 4)
        isAccessibilityElement = false

        let label = JejuUI.label(message, size: 14, weight: .bold, color: .white, lines: 0)
        // 안내 문구는 짧아서 한 줄로 보이게 하고, 화면보다 길 때만 줄바꿈한다.
        label.setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        var views: [UIView] = [label]
        if let actionTitle, let action {
            var config = UIButton.Configuration.plain()
            var title = AttributedString(actionTitle)
            title.font = .systemFont(ofSize: 14, weight: .heavy)
            config.attributedTitle = title
            config.baseForegroundColor = UIColor(hex: 0xFFC48F)
            config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 0)
            let button = UIButton(configuration: config)
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.addAction(UIAction { [weak self] _ in
                self?.dismiss(animated: false)
                action()
            }, for: .touchUpInside)
            views.append(button)
        }
        let row = JejuUI.stack(.horizontal, spacing: 6, views)
        row.alignment = .center
        addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
        ])
        accessibilityViewIsModal = false
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func scheduleDismiss(after seconds: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.dismiss(animated: true) }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func dismiss(animated: Bool) {
        dismissWork?.cancel()
        let remove = { self.removeFromSuperview() }
        if animated {
            UIView.animate(withDuration: 0.2, animations: { self.alpha = 0 }, completion: { _ in remove() })
        } else {
            remove()
        }
    }
}

extension UIViewController {
    /// 화면 아래쪽에 안내를 띄운다. 새 안내가 오면 이전 안내는 바로 치운다.
    /// `bottomOffset`은 화면 아래 끝에서 안내 아래쪽까지의 거리다. 바텀 시트가 있는 화면은 시트 위로 띄우려고 크게 준다.
    func showToast(_ message: String, actionTitle: String? = nil, action: (() -> Void)? = nil,
                   bottomOffset: CGFloat = 24, duration: TimeInterval = 4) {
        view.subviews.compactMap { $0 as? ToastView }.forEach { $0.dismiss(animated: false) }
        let toast = ToastView(message: message, actionTitle: actionTitle, action: action)
        toast.alpha = 0
        view.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -bottomOffset),
            toast.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 16),
            toast.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -16),
        ])
        toast.transform = CGAffineTransform(translationX: 0, y: 12)
        UIView.animate(withDuration: 0.2) {
            toast.alpha = 1
            toast.transform = .identity
        }
        toast.scheduleDismiss(after: duration)
    }
}
