import UIKit

/// 여행코스 만들기 첫 화면. 카드 두 장(제주 로컬 무드, 날씨 지도) 중 하나를 고른다.
final class CourseStartViewController: ViewController {
    /// 코스 만들기 시작 화면은 탭 바 없이 보여 준다.
    override var hidesJourneyBar: Bool { true }

    private enum Tag {
        static let cards = [101, 102]
        static let imageOffset = 100
    }

    private let ink = UIColor(red: 0.106, green: 0.176, blue: 0.227, alpha: 1)
    private let cream = UIColor(red: 1, green: 0.992, blue: 0.969, alpha: 1)

    override func viewDidLoad() {
        super.viewDidLoad()
        styleCards()
        navigationItem.title = "여행코스 만들기"
        configureNavigationBar()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func styleCards() {
        for tag in Tag.cards {
            guard let card = view.viewWithTag(tag) else { continue }
            card.layer.shadowColor = UIColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1).cgColor
            card.layer.shadowOpacity = 0.12
            card.layer.shadowRadius = 10
            card.layer.shadowOffset = CGSize(width: 0, height: 4)

            // 사진은 카드 위쪽 모서리만 둥글게 한다.
            if let photo = view.viewWithTag(tag + Tag.imageOffset) {
                photo.layer.cornerRadius = 16
                photo.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
            }
        }
    }

    private func configureNavigationBar() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = cream
        appearance.shadowColor = nil
        appearance.titleTextAttributes = [.foregroundColor: ink, .font: UIFont.systemFont(ofSize: 17, weight: .bold)]
        navigationItem.standardAppearance = appearance
        navigationItem.scrollEdgeAppearance = appearance
        navigationItem.compactAppearance = appearance

        let saved = UIBarButtonItem(image: UIImage(systemName: "heart"), primaryAction: UIAction { [weak self] _ in
            self?.openSavedTab()
        })
        saved.tintColor = ink
        saved.accessibilityLabel = "저장한 코스"
        navigationItem.rightBarButtonItem = saved
        navigationController?.navigationBar.tintColor = ink
    }
}
