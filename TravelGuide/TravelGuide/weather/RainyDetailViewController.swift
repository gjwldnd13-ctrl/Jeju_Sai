import CoreLocation
import UIKit

final class RainyDetailViewController: PageViewController {
    var place: Place?

    override var pagePalette: PagePalette { .adaptive }

    private let cardFill = UIColor(light: UIColor(hex: 0xFCF7F0), dark: UIColor(hex: 0x22333E))

    @IBOutlet private weak var photo: UIImageView!
    @IBOutlet private weak var photoCaption: UILabel!
    @IBOutlet private weak var placeName: UILabel!
    @IBOutlet private weak var locationLabel: UILabel!
    @IBOutlet private weak var recommendation: UIStackView!
    @IBOutlet private weak var visitDetails: UIStackView!
    @IBOutlet private weak var kakaoButton: UIButton!
    @IBOutlet private weak var naverButton: UIButton!
    @IBOutlet private weak var feedbackCard: UIStackView!
    @IBOutlet private weak var feedbackTitle: UILabel!
    @IBOutlet private weak var feedbackMessage: UILabel!
    @IBOutlet private weak var voteOptions: UIStackView!
    @IBOutlet private weak var positiveVote: UIButton!
    @IBOutlet private weak var negativeVote: UIButton!
    weak var sourceCourse: RouteFlowViewController?
    var visit: PlaceDetailViewController.CourseVisit?
    var draftIDs: [String]?
    var onDraftChange: (([String]) -> Void)?
    override var hidesJourneyBar: Bool { true }
    private lazy var actions = PlaceActionBar(in: self, scroll: scrollView)

    override func viewDidLoad() {
        super.viewDidLoad()
        photoCaption.textAlignment = .center
        guard let place else { return }
        PlacePhoto.show(place, in: photo) { [weak self] in
            self?.photoCaption.isHidden = true
        }
    }

    override func reload() {
        guard let place else {
            content.isHidden = true
            return
        }
        placeName.text = place.name
        placeName.textColor = pagePalette.ink
        photoCaption.textColor = pagePalette.muted
        locationLabel.text = locationText(for: place)
        locationLabel.textColor = pagePalette.muted

        let rainy = draftIDs == nil && sourceCourse == nil
        let matches = TravelPreference.allCases.filter { TravelPreference.selected.contains($0) && $0.matches(place) }
        let summary = matches.isEmpty ? "\(place.locality)의 \(place.categoryName)" : "내 취향과 일치 · " + matches.map(\.title).joined(separator: ", ")
        var reason: [UIView] = [
            heading(rainy ? "왜 오늘 가면 좋을까?" : "장소 정보", size: 16),
            JejuUI.label(rainy ? recommendationText(for: place) : summary, size: 14, color: pagePalette.ink, lines: 0),
        ]
        if let visit {
            let stop = visit.stop
            let range = "\(JejuSample.clockText(stop.arrive)) ~ \(JejuSample.clockText(stop.arrive + stop.stay))"
            reason.append(bodyText("예상 방문 시간 \(range)\n\(visit.warning?.text ?? "예상 방문 시간에 운영 중")", size: 14))
        }
        if place.name == "엉또폭포" {
            reason.append(bodyText("권역 예보만으로 폭포 물줄기를 확인할 수 없어요.", size: 13))
            let cctv = URL(string: "https://www.funjeju.com/bbs/board.php?bo_table=cctv&wr_id=53")
            reason.append(textLink("엉또폭포 CCTV 보기", url: cctv))
        }
        replaceContent(in: recommendation, with: [detailCard(JejuUI.stack(.vertical, spacing: 8, reason))])
        replaceContent(in: visitDetails, with: [rainyVisitCard(for: place)])
        updateDirections()
        updateFeedback(for: place)

        let route = sourceCourse ?? weatherCourse
        guard let ids = draftIDs ?? route?.ids else { return }
        let added = ids.contains(place.id)
        let canToggle = route?.itineraryIDs == nil && (!added || ids.count > 1)
        actions.update(id: place.id, added: added, canToggle: canToggle, course: { [weak self, weak route] in
            guard let self else { return }
            if let onDraftChange {
                onDraftChange(added ? ids.filter { $0 != place.id } : ids + [place.id])
            } else {
                route?.togglePlace(place.id)
            }
            self.goBack()
        }, favoriteChanged: { [weak self] in self?.reload() })
    }

    private func updateDirections() {
        var kakao = JejuUI.actionStyle("카카오맵 길찾기", primary: true, size: 16)
        kakao.baseBackgroundColor = PagePalette.cream.accent
        kakaoButton.configuration = kakao
        kakaoButton.accessibilityTraits.insert(.link)

        var naver = JejuUI.actionStyle("네이버지도 열기", primary: false, size: 16)
        naver.baseBackgroundColor = .clear
        naver.baseForegroundColor = pagePalette.ink
        naver.background.strokeColor = pagePalette.ink
        naver.background.strokeWidth = 1.5
        naverButton.configuration = naver
        naverButton.accessibilityTraits.insert(.link)
    }

    @IBAction private func openKakaoMap(_ sender: UIButton) {
        guard let place, let name = encodedMapName(for: place),
              let url = URL(string: "https://map.kakao.com/link/to/\(name),\(place.latitude),\(place.longitude)") else { return }
        UIApplication.shared.open(url)
    }

    @IBAction private func openNaverMap(_ sender: UIButton) {
        guard let place, let name = encodedMapName(for: place),
              let url = URL(string: "https://map.naver.com/p/search/\(name)") else { return }
        UIApplication.shared.open(url)
    }

    private func encodedMapName(for place: Place) -> String? {
        place.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~")))
    }

    @IBAction private func recordVote(_ sender: UIButton) {
        guard let place else { return }
        JourneyStore.shared.recordRainyVote(sender === positiveVote, for: place.id)
        updateFeedback(for: place)
    }

    private func updateFeedback(for place: Place) {
        let store = JourneyStore.shared
        let vote = store.rainyVote(for: place.id)
        feedbackCard.backgroundColor = cardFill
        feedbackCard.layer.cornerRadius = 16
        feedbackTitle.textColor = pagePalette.ink
        feedbackMessage.textColor = pagePalette.muted
        feedbackMessage.text = store.errorMessage ?? (vote == nil ? "다녀온 뒤 한 번 눌러 주세요." : "이 기기에 평가를 기록했어요.")
        voteOptions.backgroundColor = UIColor(light: UIColor(hex: 0xF2EBE3), dark: UIColor(hex: 0x2A3D49))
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

    private func recommendationText(for place: Place) -> String {
        switch place.name.replacingOccurrences(of: " ", with: "") {
        case "엉또폭포": return "산지에 큰비가 온 뒤, 평소 마른 절벽에서 물줄기를 볼 수도 있어요."
        case "사려니숲길", "한라산둘레길7구간사려니숲길": return "가벼운 비가 내리면 삼나무 숲의 향과 소리가 더 선명해져요."
        case "비자림": return "빗방울이 남은 비자나무 사이로 천천히 산책하기 좋아요."
        case "절물자연휴양림", "제주절물자연휴양림": return "삼나무 사이 데크길에서 잔잔한 빗소리를 들을 수 있어요."
        case "제주도립김창열미술관": return "빗소리를 뒤로하고 물방울을 그린 회화에 집중할 수 있어요."
        case "국립제주박물관": return "비를 피하면서 제주와 탐라의 이야기를 둘러볼 수 있어요."
        case "빛의벙커": return "제주 옛 통신 벙커 안에서 빛과 음악을 감상할 수 있어요."
        case "기당미술관": return "비 오는 날, 변시지 화백이 그린 제주 풍경을 감상할 수 있어요."
        case "애월더선셋": return "큰 창 너머로 비 내리는 애월 바다를 보며 쉬어 갈 수 있어요."
        case "이춘옥원조고등어쌈밥제주애월본점": return "고등어와 묵은지로 제주식 한 끼를 즐길 수 있어요."
        case "인터뷰책방": return "비 오는 오후, 제주를 다룬 책과 독립출판물을 살펴볼 수 있어요."
        default:
            if place.isIndoor == true { return "비를 피해 쉬어 갈 수 있는 \(place.locality)의 실내 장소예요." }
            return "비 오는 날 둘러볼 곳으로 분류된 \(place.locality)의 \(place.categoryName)예요."
        }
    }

    private func rainyVisitCard(for place: Place) -> UIView {
        let name = place.name.replacingOccurrences(of: " ", with: "")
        let guide = Self.visitGuides[name == "제주절물자연휴양림" ? "절물자연휴양림" : name]
        let weekdays = ["mon": "월", "tue": "화", "wed": "수", "thu": "목", "fri": "금", "sat": "토", "sun": "일"]
        var hours = place.openingHours.intervals.map { interval in
            let time = "\(interval.opensAt)–\(interval.closesAt)"
            guard Set(interval.weekdays) != Set(weekdays.keys) else { return time }
            let days = interval.weekdays.compactMap { weekdays[$0] }.joined(separator: "·")
            return days.isEmpty ? time : "\(days) \(time)"
        }
        if place.openingHours.status == "alwaysOpen" { hours = ["상시 개방"] }
        if let note = place.openingHours.note, !note.isEmpty { hours.append(note) }
        if hours.isEmpty { hours = [guide?.hours ?? "공식 안내 확인"] }
        if let lastAdmission = place.lastAdmissionTime, !lastAdmission.isEmpty,
           !hours.contains(where: { $0.contains(lastAdmission) }) {
            hours[0] += " · 입장 마감 \(lastAdmission)"
        }
        var values = [
            ("주소", place.address), ("카테고리", guide?.category ?? place.categoryName),
            ("장소 유형", place.indoorLabel), ("체류 시간", place.visitLabel),
            ("운영시간", hours.joined(separator: "\n")),
        ] + Self.visitFields(for: place)
        if let phone = place.phoneNumber, !phone.isEmpty { values.append(("전화", phone)) }
        if let time = place.recommendedTimeLabel { values.append(("추천 시간", time)) }
        if !place.displayTags.isEmpty { values.append(("특징", place.displayTags.joined(separator: " · "))) }
        var rows: [UIView] = values.map { title, value in
            let label = bodyText(title, size: 13)
            label.widthAnchor.constraint(equalToConstant: 72).isActive = true
            let valueLabel = JejuUI.label(value, size: 13, weight: .semibold, color: pagePalette.ink, lines: 0)
            let row = JejuUI.stack(.horizontal, spacing: 10, [label, valueLabel])
            row.alignment = .top
            return row
        }
        if let url = URL(string: place.detailsSourceURL ?? place.sourceURL), url.scheme == "https" || url.scheme == "http" {
            rows.append(textLink("공식 장소 정보", url: url))
        }
        return detailCard(JejuUI.stack(.vertical, spacing: 9, rows))
    }

    private static func visitFields(for place: Place) -> [(String, String)] {
        let names = [place.name] + (place.aliases ?? [])
        if let guide = names.lazy.compactMap({ visitGuide(named: $0) }).first {
            return guide.fields
        }
        let shortestWalk = place.usageTime?.minimumMinutes ?? place.usageTime?.ascentMinutes
        let longestWalk = place.usageTime?.maximumMinutes
        let walking = [shortestWalk, longestWalk == shortestWalk ? nil : longestWalk].compactMap { $0 }.filter { $0 > 0 }
        let walkingTime = walking.isEmpty ? "현장 확인" : walking.map(String.init).joined(separator: "~") + "분"
        let fee = place.admissionFeeAdultWon.map { $0 == 0 ? "무료" : "일반 성인 \($0.formatted())원" }
        let parking = place.parkingCapacity.map { "\($0)면" }
        return [
            ("걷기", walkingTime), ("요금", fee ?? "공식 안내 확인"),
            ("주차", parking ?? "공식 안내 확인"), ("준비물", place.preparationNote ?? "공식 안내 확인"),
        ]
    }

    private func detailCard(_ stack: UIStackView) -> UIView {
        let card = cardContainer(stack, radius: 16)
        card.backgroundColor = cardFill
        card.layer.borderWidth = 0
        return card
    }

    private func textLink(_ title: String, url: URL?) -> UIButton {
        var config = UIButton.Configuration.plain()
        var text = AttributedString(title)
        text.font = .systemFont(ofSize: 13, weight: .bold)
        config.attributedTitle = text
        config.baseForegroundColor = pagePalette.accent
        config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)
        let button = UIButton(configuration: config)
        button.contentHorizontalAlignment = .leading
        button.accessibilityTraits.insert(.link)
        button.isEnabled = url != nil
        button.addAction(UIAction { _ in
            if let url { UIApplication.shared.open(url) }
        }, for: .touchUpInside)
        return button
    }

    private struct VisitGuide {
        let category: String
        var hours: String? = nil
        var walk = "현장 확인"
        let fee: String
        var parking = "공식 안내 확인"
        var preparation = "공식 안내 확인"

        var fields: [(String, String)] {
            [("걷기", walk), ("요금", fee), ("주차", parking), ("준비물", preparation)]
        }
    }

    private static func visitGuide(named name: String) -> VisitGuide? {
        let key = name.filter { !$0.isWhitespace }
        switch key {
        case "한라산둘레길7구간사려니숲길": return visitGuides["사려니숲길"]
        case "제주절물자연휴양림": return visitGuides["절물자연휴양림"]
        case "이춘옥의원조고등어쌈밥": return visitGuides["이춘옥원조고등어쌈밥제주애월본점"]
        default: return visitGuides[key]
        }
    }

    // 시안에 나오는 장소는 걷기, 요금, 주차, 준비물의 문구와 기본값을 그대로 표시한다.
    private static let visitGuides: [String: VisitGuide] = [
        "엉또폭포": VisitGuide(
            category: "야외 명소", hours: "09:00–18:00", walk: "주차장에서 전망대까지 도보",
            fee: "공식 안내 확인", parking: "공용주차장", preparation: "미끄럼 방지 신발 · 아이 손 잡기"
        ),
        "사려니숲길": VisitGuide(
            category: "야외 명소", hours: "09:00–17:00", walk: "붉은오름 입구 기준 왕복 2~2.5시간",
            fee: "무료", parking: "붉은오름 입구 주차장", preparation: "우비 · 방수 신발 · 생수"
        ),
        "비자림": VisitGuide(
            category: "야외 명소", hours: "09:00–18:00 · 입장 마감 17:00", walk: "A코스 40분~1시간",
            fee: "일반 3,000원", parking: "공용주차장", preparation: "우비 · 일부 경사는 유모차 동행 도움"
        ),
        "절물자연휴양림": VisitGuide(
            category: "야외 명소", hours: "07:00–17:00", walk: "탐방로별 소요 시간은 현장 확인",
            fee: "성인 1,000원", parking: "휴양림 주차장", preparation: "우비 · 젖은 나무데크 주의"
        ),
        "제주도립김창열미술관": VisitGuide(
            category: "실내 전시", hours: "09:00–18:00 · 입장 마감 17:30 · 월요일 휴관",
            walk: "실내 관람형", fee: "일반 성인 2,000원", preparation: "반려동물 출입 제한"
        ),
        "국립제주박물관": VisitGuide(
            category: "실내 전시", hours: "09:00–18:00 · 입장 마감 17:30 · 월요일 휴관",
            walk: "상설전시 해설 약 40분", fee: "상설 전시 무료",
            parking: "박물관 주차장", preparation: "아이와 함께 어린이박물관 이용 가능"
        ),
        "빛의벙커": VisitGuide(
            category: "실내 전시", hours: "10:00–18:00 · 입장 마감 17:30", walk: "전시 회차는 공식 안내 확인",
            fee: "일반 성인 19,000원", parking: "공용주차장", preparation: "어두운 공간과 큰 소리에 민감한 경우 참고"
        ),
        "기당미술관": VisitGuide(
            category: "실내 전시", hours: "09:00–18:00 · 입장 마감 17:30 · 월요일 휴관",
            walk: "실내 관람형", fee: "일반 성인 1,000원", parking: "무료 주차", preparation: "7세 이하는 보호자 동반"
        ),
        "애월더선셋": VisitGuide(category: "로컬 카페", hours: "10:00–19:00 · 입장 마감 18:20", fee: "메뉴별"),
        "이춘옥원조고등어쌈밥제주애월본점": VisitGuide(category: "맛집", hours: "10:00–20:30 · 입장 마감 19:30", fee: "메뉴별"),
        "인터뷰책방": VisitGuide(category: "책방", hours: "13:00–18:00", fee: "도서별"),
    ]
}
