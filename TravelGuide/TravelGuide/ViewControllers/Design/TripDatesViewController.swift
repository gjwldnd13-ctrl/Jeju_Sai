import UIKit

final class TripDatesViewController: UIViewController, UICalendarSelectionMultiDateDelegate, UICalendarViewDelegate {
    @IBOutlet private weak var calendarView: UICalendarView!
    @IBOutlet private weak var heading: UILabel!
    @IBOutlet private weak var summary: UILabel!
    @IBOutlet private weak var confirmButton: UIButton!
    private var dates: ClosedRange<Date>?
    private var lockedStart: Date? { dates.flatMap { $0.lowerBound < OnboardingStore.today ? $0.lowerBound : nil } }
    private var choosingEnd = false
    private let language = OnboardingLanguage.selected
    private let calendar = OnboardingStore.calendar
    private var onConfirm: ((ClosedRange<Date>) -> Void)?

    static func show(from owner: UIViewController, editing: ClosedRange<Date>? = nil, confirm: @escaping (ClosedRange<Date>) -> Void) {
        let picker = UIStoryboard(name: "Onboarding", bundle: nil).instantiateViewController(withIdentifier: "tripDates") as! TripDatesViewController
        picker.dates = editing
        picker.onConfirm = confirm
        owner.present(picker, animated: true)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        calendarView.locale = Locale(identifier: language.rawValue)
        calendarView.calendar = calendar
        calendarView.timeZone = calendar.timeZone
        calendarView.availableDateRange = DateInterval(start: OnboardingStore.today, end: .distantFuture)
        calendarView.selectionBehavior = UICalendarSelectionMultiDate(delegate: self)
        calendarView.delegate = self
        let initial = lockedStart == nil ? dates?.lowerBound : dates?.upperBound
        calendarView.visibleDateComponents = calendar.dateComponents([.year, .month], from: initial ?? OnboardingStore.today)
        confirmButton.configuration?.title = language.text("여행 기간 확정")
        refresh()
    }

    func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didSelectDate day: DateComponents) { select(day) }
    func multiDateSelection(_ selection: UICalendarSelectionMultiDate, didDeselectDate day: DateComponents) { select(day) }
    func calendarView(_ calendarView: UICalendarView, didChangeVisibleDateComponentsFrom previousDateComponents: DateComponents) { refresh() }

    private func select(_ day: DateComponents) {
        guard let date = calendar.date(from: day), date >= OnboardingStore.today else { return }
        let start = lockedStart ?? (choosingEnd ? dates?.lowerBound : nil)
        choosingEnd = start == nil || date < (start ?? date)
        dates = min(start ?? date, date)...date
        refresh()
    }

    private func refresh() {
        heading.text = language.text(lockedStart != nil ? "종료일 변경" : choosingEnd ? "종료일 선택 또는 당일치기 확정" : "여행 기간 선택")
        confirmButton.isEnabled = dates != nil
        summary.text = dates.map { language.tripSummary($0) } ?? language.text("시작일을 선택해 줘")
        // 장기 여행도 현재 보이는 달에 해당하는 날짜만 강조한다.
        let month = calendarView.visibleDateComponents
        let selected = (1...31).map { DateComponents(year: month.year, month: month.month, day: $0) }.filter {
            guard $0.isValidDate(in: calendar), let day = calendar.date(from: $0) else { return false }
            return day >= OnboardingStore.today && dates?.contains(day) == true
        }
        (calendarView.selectionBehavior as? UICalendarSelectionMultiDate)?.setSelectedDates(selected, animated: false)
    }

    @IBAction private func cancel() { dismiss(animated: true) }
    @IBAction private func confirm() {
        guard let dates, dates.upperBound >= OnboardingStore.today else { return }
        dismiss(animated: true) { self.onConfirm?(dates) }
    }
}
