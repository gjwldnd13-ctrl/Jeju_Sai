import UIKit

/// 한라산에서 여는 장소 상세. 공통 화면 코드는 수정하지 않고 기존 조회·표시 기능만 사용한다.
final class HallaPlaceDetailViewController: PageViewController {
    weak var editor: HallasanCourseViewController?
    var preferredPosition: FacilityDetail.Position?
    var entry: Place?
    var onCourseChanged: (() -> Void)?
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
    @IBOutlet private weak var visitContainer: UIStackView!
    private lazy var visitView = PlaceVisitView.make()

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
            PlacePhoto.show(item.place, in: photo) { [weak self] in self?.photoCaption.isHidden = true }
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
        visitView.configure(place: place, in: self, container: visitContainer)

        let position: FacilityDetail.Position? = HallaSelection.before.contains(place.id) ? .before
            : HallaSelection.after.contains(place.id) ? .after : nil
        let added = editor.map { $0.position(of: place.id) != nil } ?? facility.map { $0.current != nil } ?? (position != nil)
        actions.update(id: place.id, added: added, course: { [weak self] in
            guard let self else { return }
            if let editor = self.editor {
                let current = editor.position(of: place.id)
                if let preferredPosition = self.preferredPosition, current == nil {
                    self.dismiss(animated: true) {
                        editor.setPosition(preferredPosition, for: place.id)
                    }
                } else {
                    self.choosePosition(name: place.name, current: current) { [weak editor] in
                        editor?.setPosition($0, for: place.id)
                    }
                }
            } else if let facility = self.facility {
                self.choosePosition(name: facility.item.place.name, current: facility.current,
                                    onChange: facility.onChange)
            } else {
                self.choosePosition(name: place.name, current: position) { [weak self] choice in
                    HallaSelection.before.removeAll { $0 == place.id }
                    HallaSelection.after.removeAll { $0 == place.id }
                    switch choice {
                    case .before?: HallaSelection.before.append(place.id)
                    case .after?: HallaSelection.after.append(place.id)
                    case nil: break
                    }
                    self?.onCourseChanged?()
                }
            }
        }, favoriteChanged: { [weak self] in self?.reload() })
    }

    private func choosePosition(name: String, current: FacilityDetail.Position?,
                                onChange: @escaping (FacilityDetail.Position?) -> Void) {
        func finish(_ position: FacilityDetail.Position?) {
            dismiss(animated: true) { onChange(position) }
        }
        if current != nil {
            finish(nil)
            return
        }
        let choice = UIAlertController(title: "코스에 담기", message: name, preferredStyle: .alert)
        choice.addAction(UIAlertAction(title: "산행 전", style: .default) { _ in finish(.before) })
        choice.addAction(UIAlertAction(title: "하산 후", style: .default) { _ in finish(.after) })
        choice.addAction(UIAlertAction(title: "취소", style: .cancel))
        present(choice, animated: true)
    }
}
