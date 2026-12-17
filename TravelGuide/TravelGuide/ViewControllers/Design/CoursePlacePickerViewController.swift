import UIKit

/// 선택 화면이 기존 표시 형식을 유지하도록 원본을 변환한다.
private struct PickerPlace {
    let record: Place
    var id: String { record.id }
    var name: String { record.name }
    var image: UIImage? { record.image }
    var isIndoor: Bool { record.isIndoor == true }
    var stayMinutes: Int64 { record.expectedVisitMinutes ?? 55 }
    var caption: String { record.details }
}

private struct CoursePlaceCandidate {
    let record: Place
    var place: PickerPlace { PickerPlace(record: record) }
    var category: String { record.categoryName }
    var address: String { record.address }

    static var all: [Self] { PlaceCatalog.shared.places.map { Self(record: $0) } }

    var hoursText: String {
        OpeningHoursWarning.registeredHoursText(record.openingHours)
    }
}

final class CoursePlacePickerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    var includedIDs: Set<String> = []
    var onAdd: ((String) -> Void)?

    @IBOutlet private weak var searchBar: UISearchBar!
    @IBOutlet private weak var tableView: UITableView!
    @IBOutlet private weak var emptyLabel: UILabel!
    private var results = CoursePlaceCandidate.all

    override func viewDidLoad() {
        super.viewDidLoad()
        searchBar.delegate = self
        tableView.dataSource = self
        tableView.delegate = self
        tableView.keyboardDismissMode = .onDrag
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 76
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        let terms = searchText.split(whereSeparator: \.isWhitespace).map(String.init)
        results = CoursePlaceCandidate.all.filter { candidate in
            let text = [candidate.place.name, candidate.category, candidate.address].joined(separator: " ")
            return terms.allSatisfy { text.localizedStandardContains($0) }
        }
        emptyLabel.isHidden = !results.isEmpty
        tableView.reloadData()
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let candidate = results[indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "CoursePlaceCell", for: indexPath)
        let included = includedIDs.contains(candidate.place.id)
        var content = cell.defaultContentConfiguration()
        content.text = candidate.place.name
        content.secondaryText = [
            included ? "\(candidate.category) · 코스에 추가됨" : candidate.category,
            candidate.address,
        ].joined(separator: "\n")
        content.secondaryTextProperties.numberOfLines = 0
        content.image = candidate.place.image
        content.imageProperties.maximumSize = CGSize(width: 52, height: 52)
        content.imageProperties.cornerRadius = 8
        cell.contentConfiguration = content
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        searchBar.resignFirstResponder()
        performSegue(withIdentifier: "showCoursePlace", sender: results[indexPath.row])
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard let detail = segue.destination as? CoursePlaceDetailViewController,
              let candidate = sender as? CoursePlaceCandidate else { return }
        detail.configure(candidate, included: includedIDs.contains(candidate.place.id), onAdd: onAdd)
    }
}

final class CoursePlaceDetailViewController: ViewController {
    override var hidesJourneyBar: Bool { true }
    @IBOutlet private weak var photo: UIImageView!
    @IBOutlet private weak var nameLabel: UILabel!
    @IBOutlet private weak var categoryLabel: UILabel!
    @IBOutlet private weak var addressLabel: UILabel!
    @IBOutlet private weak var descriptionLabel: UILabel!
    @IBOutlet private weak var hoursLabel: UILabel!
    @IBOutlet private weak var scrollView: UIScrollView!
    private lazy var actions = PlaceActionBar(in: self, scroll: scrollView)

    private var candidate: CoursePlaceCandidate?
    private var included = false
    private var onAdd: ((String) -> Void)?

    fileprivate func configure(_ candidate: CoursePlaceCandidate, included: Bool, onAdd: ((String) -> Void)?) {
        self.candidate = candidate
        self.included = included
        self.onAdd = onAdd
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let candidate else { return }
        photo.image = candidate.place.image
        photo.layer.cornerRadius = 16
        nameLabel.text = candidate.place.name
        let environment = candidate.place.isIndoor ? "실내" : "야외"
        categoryLabel.text = "\(candidate.category) · \(environment) · 체류 약 \(candidate.place.stayMinutes)분"
        addressLabel.text = "\(candidate.address)\n상세 주소 미등록"
        descriptionLabel.text = candidate.place.caption
        hoursLabel.text = candidate.hoursText
        updateActions()
    }

    private func updateActions() {
        guard let id = candidate?.place.id else { return }
        actions.update(id: id, added: included, canToggle: !included, course: { [weak self] in
            self?.onAdd?(id)
        }, favoriteChanged: { [weak self] in self?.updateActions() })
    }
}
