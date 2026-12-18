import UIKit
import MapKit

/// 한라산 화면들이 함께 쓰는 부품.
enum HallaUI {
    enum Tone { case ok, tight, closed }

    /// 색 바탕의 안내 줄. 입산 가능 여부와 마감 임박을 알린다.
    static func banner(_ text: String, tone: Tone) -> UIView {
        // 시안 기준: 여유 있음은 초록, 마감 1시간 이내는 옅은 빨강, 입산 시작 전과 마감 후는 진한 빨강에 흰 글자.
        let colors: (text: UInt32, background: UInt32) = switch tone {
        case .ok: (0x2F5B29, 0xE3F1DE)
        case .tight: (0xC0261A, 0xFFE3DF)
        case .closed: (0xFFFFFF, 0xC0261A)
        }
        let label = JejuUI.label(text, size: 13, weight: .heavy, color: UIColor(hex: colors.text), lines: 0)
        let box = UIView()
        box.backgroundColor = UIColor(hex: colors.background)
        box.layer.cornerRadius = 12
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
        ])
        box.accessibilityLabel = text
        box.isAccessibilityElement = true
        return box
    }

    /// 선택한 출발 시각을 카탈로그의 계절별 통제 시각과 비교한다.
    static func entryBanners(_ planner: HallaPlanner, course: HallaCourse) -> UIView {
        let entry = planner.entry(for: course)
        var lines: [(String, Tone)] = []
        if entry.early { lines.append(("입산 시작 전 · \(course.access.opensAt)부터 입산", .closed)) }
        for check in entry.checks {
            let timing = check.usesUpperBound ? "전체 편도 시간 기준" : "예상 \(HallaPlanner.clock(check.arrival))"
            let slack = check.remaining > 0 ? " · \(HallaPlanner.duration(check.remaining)) 여유" : " · 마감 내 통과 불가"
            let tone: Tone = check.remaining <= 0 ? .closed : (check.remaining <= 60 ? .tight : .ok)
            lines.append(("\(check.name) 마감 \(check.cutoff) · \(timing)\(slack)", tone))
        }
        lines.append(contentsOf: entry.missingChecks.map { ("\($0) 확인 필요 · 추천 제외", .tight) })
        return JejuUI.stack(.vertical, spacing: 6, lines.map { banner($0.0, tone: $0.1) })
    }

    /// 코스 목록에는 모든 검증 조건 중 가장 중요한 결과만 표시한다.
    static func compactEntryBanner(_ planner: HallaPlanner, course: HallaCourse) -> UIView {
        let summary = entrySummary(planner, course: course)
        return banner(summary.text, tone: summary.tone)
    }

    static func entrySummary(_ planner: HallaPlanner, course: HallaCourse) -> (text: String, tone: Tone) {
        let entry = planner.entry(for: course)
        if entry.early { return ("입산 시작 전 · \(course.access.opensAt)부터 입산", .closed) }
        if let failed = entry.checks.first(where: { $0.remaining <= 0 }) {
            return ("\(failed.name) 마감 \(failed.cutoff) 내 통과 불가", .closed)
        }
        if let missing = entry.missingChecks.first { return ("\(missing) 확인 필요", .tight) }
        let slack = entry.minimumSlack ?? 0
        return ("예상 마감 여유 최소 \(HallaPlanner.duration(slack))", slack <= 60 ? .tight : .ok)
    }

    /// 코스의 표시용 태그(코스 종류, 편도 거리, 왕복 시간, 예약 여부).
    /// 목록 카드는 자리가 좁아서 코스 종류를 뺀다(`includesType: false`).
    static func tags(for course: HallaCourse, includesType: Bool = true) -> UIView {
        let reservation = course.requiresReservation ? "예약 필수" : "예약 불필요"
        let items = (includesType ? [course.type] : []) + [reservation]
        let tags = items.map { item -> PaddedLabel in
            let tag = PaddedLabel(text: item, size: 12, weight: .heavy, color: UIColor(hex: 0x5A4E57),
                                 background: UIColor(hex: 0xEFE8DF))
            tag.allowShrink()
            return tag
        }
        let spacer = UIView()
        spacer.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        let row = JejuUI.stack(.horizontal, spacing: 6, tags + [spacer])
        row.alignment = .center
        let duration = JejuUI.label(course.durationSummary, size: 12, color: UIColor(hex: 0x5A4E57), lines: 0)
        return JejuUI.stack(.vertical, spacing: 5, [row, duration])
    }

    static func sectionDifficulty(for course: HallaCourse, palette: FlowPalette) -> UIView? {
        let title = JejuUI.label("공식 구간 난이도", size: 15, weight: .heavy, color: palette.ink)
        var rows: [UIView] = [title]
        if course.difficultySections.isEmpty {
            rows.append(JejuUI.label("구간별 공식 난이도는 확인이 필요해요. 아래 공식 탐방로 안내를 참고해 주세요.",
                                    size: 13, color: palette.muted, lines: 0))
        } else {
            rows.append(contentsOf: course.difficultySections.map { section in
                JejuUI.label("\(section.from) → \(section.to) · \(section.difficultyLabel ?? "난이도 확인 필요")",
                             size: 13, color: palette.ink, lines: 0)
            })
        }
        if let source = course.difficultySourceURL {
            var config = UIButton.Configuration.plain()
            config.title = "공식 탐방로 안내 보기"
            config.baseForegroundColor = palette.accent
            config.contentInsets = .init(top: 10, leading: 0, bottom: 10, trailing: 0)
            let link = UIButton(configuration: config)
            link.contentHorizontalAlignment = .leading
            link.accessibilityTraits.insert(.link)
            link.addAction(UIAction { _ in UIApplication.shared.open(source) }, for: .touchUpInside)
            rows.append(link)
        }
        return JejuUI.stack(.vertical, spacing: 5, rows)
    }
}

extension HallaCourse {
    /// 장소 데이터에서 확인된 지도 위치만 표시한다.
    var mapStops: [(title: String, coordinate: CLLocationCoordinate2D)] {
        [(name, place.coordinate)]
    }
}

/// 코스 카드를 눌렀을 때 뜨는 미리보기. 지도와 설명을 보고 이 코스로 고를 수 있다.
final class HallaCoursePreviewViewController: UIViewController {
    private let course: HallaCourse
    private let planner: HallaPlanner
    private let palette: FlowPalette
    private let isChosen: Bool
    private let isSelectable: Bool
    private let onChoose: () -> Void
    private var trailTask: Task<Void, Never>?

    init(course: HallaCourse, planner: HallaPlanner, palette: FlowPalette, isChosen: Bool, isSelectable: Bool = true, onChoose: @escaping () -> Void) {
        self.course = course
        self.planner = planner
        self.palette = palette
        self.isChosen = isChosen
        self.isSelectable = isSelectable
        self.onChoose = onChoose
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        sheetPresentationController?.detents = [.large()]
        sheetPresentationController?.prefersGrabberVisible = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = palette.sheet

        let title = JejuUI.label(course.name, size: 24, weight: .heavy, color: palette.ink, lines: 0)
        let map = HallaCourseMapView()
        let points = [HallaCourseMapView.Point(place: course.place, number: 1, role: .trail)]
        map.showPoints(points)
        map.layer.cornerRadius = 18
        map.clipsToBounds = true
        map.heightAnchor.constraint(equalToConstant: 200).isActive = true
        let baseCredit = course.mapCredit
        let credit = JejuUI.label(baseCredit, size: 12, color: palette.muted, lines: 0)
        let place = course.place
        trailTask = Task { [weak map, weak credit] in
            let geometry = await HallaTrailGeometryStore.shared.geometry(for: place)
            guard !Task.isCancelled else { return }
            map?.showPoints(points, trail: geometry)
            let note = geometry?.caption ?? "탐방로 개요 확인 중 · 대표 위치 표시"
            credit?.text = HallaMapCaption.join([baseCredit, note])
        }
        let summary = JejuUI.label(course.summary, size: 15, color: palette.ink, lines: 0)

        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = palette.cta
        config.baseForegroundColor = palette.ctaText
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)
        var text = AttributedString(isChosen ? "선택된 코스" : (isSelectable ? "이 코스로 선택" : "출발 시각·시간 정보 확인 필요"))
        text.font = .systemFont(ofSize: 17, weight: .heavy)
        config.attributedTitle = text
        let choose = UIButton(configuration: config)
        choose.isEnabled = !isChosen && isSelectable
        choose.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let onChoose = self.onChoose
            self.dismiss(animated: true, completion: onChoose)
        }, for: .touchUpInside)

        var rows: [UIView] = [title, map, credit, summary, HallaUI.tags(for: course), HallaUI.entryBanners(planner, course: course)]
        if let difficulty = HallaUI.sectionDifficulty(for: course, palette: palette) { rows.append(difficulty) }
        rows.append(choose)
        let stack = JejuUI.stack(.vertical, spacing: 12, rows)
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -20),
        ])
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        trailTask?.cancel()
    }
}

// MARK: - 코스에 넣는 장소(저장한 장소, 숙박·식당·편의점)

/// 산행 전이나 하산 후에 코스에 넣은 장소 한 곳을 화면에 보여 주기 위한 값.
struct HallaExtra {
    let title: String
    /// 분류(예: "호텔", "트레킹 · 액티비티").
    let label: String
    let image: UIImage?
}

enum HallaExtras {
    static func resolve(_ key: String) -> HallaExtra? {
        if key.hasPrefix("fac:") {
            // 이전 버전의 시연 목록 순번은 실제 장소 ID로 매핑할 수 없다.
            return HallaExtra(title: "이전 버전에 추가한 장소", label: "장소 다시 선택 필요", image: nil)
        }
        guard let entry = PlaceEntry.find(key) else { return nil }
        return HallaExtra(title: entry.title, label: entry.filter, image: entry.image)
    }

    /// 숙박·식당·편의점은 사진이 없어서 종류별 아이콘 타일로 대신한다.
    private static func spec(for type: String) -> (symbol: String, color: UInt32) {
        switch type {
        case "숙박": ("bed.double.fill", 0x5B7DB1)
        case "식당": ("fork.knife", 0xD9774A)
        default: ("cart.fill", 0x4E9A6B)
        }
    }

    static func tileColor(for type: String) -> UIColor { UIColor(hex: spec(for: type).color) }

    static func tile(for type: String) -> UIImage? {
        let spec = spec(for: type)
        let size = CGSize(width: 128, height: 104)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(hex: spec.color).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let config = UIImage.SymbolConfiguration(pointSize: 44, weight: .bold)
            guard let symbol = UIImage(systemName: spec.symbol, withConfiguration: config)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) else { return }
            symbol.draw(at: CGPoint(x: (size.width - symbol.size.width) / 2, y: (size.height - symbol.size.height) / 2))
        }
    }

}

struct FacilityDetail {
    enum Position { case before, after }
    let course: HallaCourse
    let item: HallaFacility
    let current: Position?
    let onChange: (Position?) -> Void
}

extension RecommendationViewController {
    static func make(facility: FacilityDetail) -> RecommendationViewController {
        let sheet: RecommendationViewController = UIStoryboard(name: "Discover", bundle: nil)
            .instantiateViewController(identifier: "recommendation")
        sheet.facility = facility
        sheet.modalPresentationStyle = .formSheet
        return sheet
    }

    func choosePosition(for facility: FacilityDetail) {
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
