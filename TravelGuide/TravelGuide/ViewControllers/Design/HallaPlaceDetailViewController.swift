import UIKit

/// 한라산에서 여는 장소 상세. 공통 화면 코드는 수정하지 않고 기존 조회·표시 기능만 사용한다.
final class HallaPlaceDetailViewController: PageViewController {
    var entry: Place?
    private var facility: FacilityDetail?

    @IBOutlet private weak var photo: UIImageView!
    @IBOutlet private weak var photoCaption: UILabel!
    @IBOutlet private weak var placeName: UILabel!
    @IBOutlet private weak var locationLabel: UILabel!
    @IBOutlet private weak var recommendation: UIStackView!
    @IBOutlet private weak var reasonTitle: UILabel!
    @IBOutlet private weak var reasonText: UILabel!
    @IBOutlet private weak var visitDetails: UIStackView!
    @IBOutlet private weak var actions: PlaceActionBar!
    @IBOutlet private weak var hallaMapLinksContainer: UIStackView!
    @IBOutlet private weak var feedbackCard: UIStackView!
    @IBOutlet private weak var feedbackTitle: UILabel!
    @IBOutlet private weak var feedbackMessage: UILabel!
    @IBOutlet private weak var voteOptions: UIStackView!
    @IBOutlet private weak var positiveVote: UIButton!
    @IBOutlet private weak var negativeVote: UIButton!
    private lazy var mapLinks = HallaPlaceMapLinksView.make()

    override var pagePalette: PagePalette { .adaptive }

    static func make(facility: FacilityDetail) -> HallaPlaceDetailViewController {
        let screen: HallaPlaceDetailViewController = UIStoryboard(name: "Hallasan", bundle: nil)
            .instantiateViewController(identifier: "hallaPlaceDetail")
        screen.facility = facility
        screen.modalPresentationStyle = .formSheet
        return screen
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        preferredContentSize = CGSize(width: 490, height: 720)
        if let item = facility?.item {
            photo.image = HallaExtras.tile(for: item.type)
            photo.contentMode = .scaleAspectFit
            photo.backgroundColor = HallaExtras.tileColor(for: item.type)
            photoCaption.isHidden = true
        } else if let entry {
            PlacePhoto.show(entry, in: photo) { [weak self] in self?.photoCaption.isHidden = true }
        }
    }

    override func reload() {
        guard let place = facility?.item.place ?? entry else {
            content.isHidden = true
            return
        }
        content.isHidden = false
        placeName.text = place.name
        placeName.textColor = pagePalette.ink
        locationLabel.text = facility.map { "\($0.course.trailhead) 기준 · \($0.item.distanceLabel)" }
            ?? locationText(for: place)
        locationLabel.textColor = pagePalette.muted
        photoCaption.textColor = pagePalette.muted
        recommendation.backgroundColor = pagePalette.card
        reasonTitle.textColor = pagePalette.ink
        reasonText.textColor = pagePalette.muted
        reasonText.text = facility.map { "탐방로 주변의 \($0.item.type)입니다." } ?? PlaceEntry(place: place).story
        replaceContent(in: visitDetails, with: [visitCard(for: place)])
        if mapLinks.superview == nil { hallaMapLinksContainer.addArrangedSubview(mapLinks) }
        mapLinks.configure(place: place, palette: pagePalette) { [weak self] in
            self?.showToast("지도를 열 수 없어요. 잠시 후 다시 시도해 주세요.")
        }
        hallaMapLinksContainer.isHidden = false
        updateFeedback(for: place)

        let added = facility.map { $0.current != nil } ?? JourneyStore.shared.ids(.itinerary).contains(place.id)
        actions.update(id: place.id, added: added, course: { [weak self] in
            guard let self else { return }
            if let facility = self.facility {
                self.choosePosition(for: facility)
            } else {
                Itinerary.toggle(place.id)
                self.reload()
            }
        }, favoriteChanged: { [weak self] in self?.reload() })
    }

    @IBAction private func recordVote(_ sender: UIButton) {
        guard let place = facility?.item.place ?? entry else { return }
        JourneyStore.shared.recordRainyVote(sender === positiveVote, for: place.id)
        updateFeedback(for: place)
    }

    private func updateFeedback(for place: Place) {
        let store = JourneyStore.shared
        let vote = store.rainyVote(for: place.id)
        feedbackCard.backgroundColor = FlowPalette.hallasan.card
        feedbackCard.layer.cornerRadius = 16
        feedbackTitle.textColor = pagePalette.ink
        feedbackMessage.textColor = pagePalette.muted
        feedbackMessage.text = store.errorMessage ?? (vote == nil ? "다녀온 뒤 한 번 눌러 주세요." : "이 기기에 평가를 기록했어요.")
        voteOptions.backgroundColor = FlowPalette.hallasan.option
        voteOptions.layer.cornerRadius = 14
        styleVote(positiveVote, title: "좋았어요", selected: vote == true)
        styleVote(negativeVote, title: "별로였어요", selected: vote == false)
    }

    private func styleVote(_ button: UIButton, title: String, selected: Bool) {
        var config = JejuUI.actionStyle(title, primary: selected)
        config.baseBackgroundColor = selected ? PagePalette.cream.accent : .clear
        config.background.strokeWidth = 0
        button.configuration = config
        button.isSelected = selected
        button.accessibilityTraits = selected ? [.button, .selected] : .button
    }

    private func choosePosition(for facility: FacilityDetail) {
        func finish(_ position: FacilityDetail.Position?) {
            dismiss(animated: true) { facility.onChange(position) }
        }
        if facility.current != nil {
            finish(nil)
            return
        }
        let choice = UIAlertController(title: "코스에 담기", message: facility.item.place.name, preferredStyle: .alert)
        choice.addAction(UIAlertAction(title: "산행 전", style: .default) { _ in finish(.before) })
        choice.addAction(UIAlertAction(title: "하산 후", style: .default) { _ in finish(.after) })
        choice.addAction(UIAlertAction(title: "취소", style: .cancel))
        present(choice, animated: true)
    }
}

/// 한라산의 '더 보기' 목록. 공통 목록 구현을 읽기 전용으로 재사용한다.
final class HallaLocalPlacesViewController: PlaceListViewController {
    override var hidesJourneyBar: Bool { true }
    override var pagePalette: PagePalette { .adaptive }
    override var eyebrow: String { "HALLASAN LOCAL DISCOVERY" }
    override var headline: String { "내 취향의 로컬 발견" }
    override var subtitle: String { "취향에 맞는 장소를 찾아 산행 전후의 일정을 채워 보세요." }
    override var searchPlaceholder: String { "장소 이름이나 주소를 검색하세요" }
    override var filters: [String] { ["전체", "맛집·카페", "자연·관광", "문화·시장", "산책·액티비티"] }
    override var detailSegue: String { "HAL-LOCAL-place-detail" }

    private var revision: UUID?
    private var preferences: Set<TravelPreference> = []
    private var ranked: [Place] = []

    override func buildContent() -> [UIView] {
        let views = super.buildContent()
        func styleChoices(in view: UIView) {
            if let button = view as? OptionButton {
                var config = button.configuration
                config?.baseBackgroundColor = button.isSelected ? PagePalette.cream.accent : pagePalette.card
                config?.baseForegroundColor = button.isSelected ? .white : pagePalette.ink
                config?.background.strokeColor = button.isSelected ? PagePalette.cream.accent : pagePalette.line
                button.configuration = config
            }
            view.subviews.forEach { styleChoices(in: $0) }
        }
        views.forEach { styleChoices(in: $0) }
        return views
    }

    override func entries(forSegment index: Int) -> [Place] {
        if revision != PlaceCatalog.shared.revision || preferences != TravelPreference.selected {
            revision = PlaceCatalog.shared.revision
            preferences = TravelPreference.selected
            ranked = TravelPreference.ranked(PlaceCatalog.shared.places, by: preferences)
        }
        return ranked
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(catalogUpdated),
                                               name: PlaceCatalog.didChange, object: nil)
    }

    @objc private func catalogUpdated() {
        if viewIfLoaded?.window != nil { reload() }
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        if let detail = segue.destination as? HallaPlaceDetailViewController, let place = sender as? Place {
            detail.entry = place
        }
    }
}
