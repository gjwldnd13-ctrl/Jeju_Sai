import UIKit

private enum OnboardingStyle {
    static let blue = UIColor(red: 0.184, green: 0.302, blue: 0.859, alpha: 1)
    static let selectedFill = UIColor(red: 0.91, green: 0.93, blue: 1.0, alpha: 1)
    static let normalFill = UIColor.white
    static let normalBorder = UIColor(red: 0.88, green: 0.86, blue: 0.82, alpha: 1)
    static let ink = UIColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1)

    static func apply(to cell: UICollectionViewCell, selected: Bool, highlighted: Bool, radius: CGFloat) {
        let content = cell.contentView
        content.layer.cornerRadius = radius
        content.layer.borderWidth = selected ? 1.5 : 1
        content.layer.borderColor = (selected ? blue : normalBorder).cgColor
        content.backgroundColor = selected ? selectedFill : normalFill
        content.alpha = highlighted ? 0.7 : 1
        cell.accessibilityTraits = selected ? [.button, .selected] : .button
    }

    /// 2열 그리드에서 셀 하나의 너비를 계산한다.
    static func columnWidth(in collectionView: UICollectionView, spacing: CGFloat) -> CGFloat {
        floor((collectionView.bounds.width - spacing) / 2)
    }
}

/// 온보딩 단계 공통 동작(이전 화면으로 돌아가기).
class OnboardingStepViewController: UIViewController {
    @IBAction func goBack(_ sender: Any?) {
        navigationController?.popViewController(animated: true)
    }
}

// MARK: - 취향 선택 (복수 선택)

final class PreferenceCell: UICollectionViewCell {
    @IBOutlet private weak var emojiLabel: UILabel!
    @IBOutlet private weak var titleLabel: UILabel!
    @IBOutlet private weak var detailLabel: UILabel!
    @IBOutlet private weak var checkLabel: UILabel!

    override var isSelected: Bool { didSet { updateAppearance() } }
    override var isHighlighted: Bool { didSet { updateAppearance() } }

    func configure(emoji: String, title: String, detail: String) {
        emojiLabel.text = emoji
        titleLabel.text = title
        detailLabel.text = detail
        updateAppearance()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        updateAppearance()
    }

    private func updateAppearance() {
        OnboardingStyle.apply(to: self, selected: isSelected, highlighted: isHighlighted, radius: 14)
        checkLabel?.isHidden = !isSelected
    }
}

final class PreferencesViewController: OnboardingStepViewController {
    private struct Option {
        let emoji: String
        let preference: TravelPreference
        let detail: String
    }

    private let options = [
        Option(emoji: "🍊", preference: .food, detail: "지역의 맛을 발견해요"),
        Option(emoji: "🌿", preference: .rest, detail: "편안히 쉬어가는 여행"),
        Option(emoji: "🥾", preference: .activity, detail: "자연 속을 가까이"),
        Option(emoji: "🎨", preference: .culture, detail: "동네와 이야기를 만나요")
    ]
    private let spacing: CGFloat = 12
    private let itemHeight: CGFloat = 120

    @IBOutlet private weak var collectionView: UICollectionView!

    override func viewDidLoad() {
        super.viewDidLoad()
        collectionView.allowsMultipleSelection = true
        let selected = TravelPreference.selected
        for item in options.indices where selected.contains(options[item].preference) {
            collectionView.selectItem(at: IndexPath(item: item, section: 0), animated: false, scrollPosition: [])
        }
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard segue.destination is TravelSetupViewController else { return }
        let selected = collectionView.indexPathsForSelectedItems ?? []
        TravelPreference.selected = Set(selected.map { options[$0.item].preference })
    }
}

extension PreferencesViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        options.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "PreferenceCell", for: indexPath)
        if let cell = cell as? PreferenceCell {
            let option = options[indexPath.item]
            cell.configure(emoji: option.emoji, title: option.preference.title, detail: option.detail)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: OnboardingStyle.columnWidth(in: collectionView, spacing: spacing), height: itemHeight)
    }
}

// MARK: - 지역 · 이동수단 선택 (각각 단일 선택)

final class ChoiceCell: UICollectionViewCell {
    @IBOutlet private weak var titleLabel: UILabel!

    override var isSelected: Bool { didSet { updateAppearance() } }
    override var isHighlighted: Bool { didSet { updateAppearance() } }

    func configure(title: String) {
        titleLabel.text = title
        updateAppearance()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        updateAppearance()
    }

    private func updateAppearance() {
        OnboardingStyle.apply(to: self, selected: isSelected, highlighted: isHighlighted, radius: 12)
        titleLabel?.textColor = isSelected ? OnboardingStyle.blue : OnboardingStyle.ink
        titleLabel?.font = .systemFont(ofSize: 14, weight: isSelected ? .bold : .semibold)
    }
}

final class TravelSetupViewController: OnboardingStepViewController {
    private let regions = ["제주 서부", "제주 동부", "제주 남부", "제주 북부"]
    private let transports = ["🚗 렌터카", "🚌 대중교통", "🚶 도보"]
    private let spacing: CGFloat = 10
    private let itemHeight: CGFloat = 44

    @IBOutlet private weak var regionCollectionView: UICollectionView!
    @IBOutlet private weak var transportCollectionView: UICollectionView!

    override func viewDidLoad() {
        super.viewDidLoad()
        // 시안 기본값: 제주 서부, 렌터카 선택
        for collectionView in [regionCollectionView, transportCollectionView] {
            collectionView?.selectItem(at: IndexPath(item: 0, section: 0), animated: false, scrollPosition: [])
        }
    }

    private func titles(for collectionView: UICollectionView) -> [String] {
        collectionView === regionCollectionView ? regions : transports
    }
}

extension TravelSetupViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        titles(for: collectionView).count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ChoiceCell", for: indexPath)
        (cell as? ChoiceCell)?.configure(title: titles(for: collectionView)[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: OnboardingStyle.columnWidth(in: collectionView, spacing: spacing), height: itemHeight)
    }
}
