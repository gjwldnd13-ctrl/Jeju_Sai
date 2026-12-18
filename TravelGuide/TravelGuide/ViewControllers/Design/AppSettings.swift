import CoreLocation
import UIKit

/// 취향은 다음 여행에도 유지하고, 여행 날짜는 제주 현지 시각으로 비교한다.
enum OnboardingStore {
    private static let themesKey = "jejusai-onboarding-themes"
    private static let transportKey = "jejusai-onboarding-transport"
    private static let regionKey = "jejusai-onboarding-region"
    private static let completedKey = "jejusai-onboarding-completed-at"

    private static let tripKey = "jejusai-trip-dates"
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()
    static var today: Date { calendar.startOfDay(for: Date()) }
    static var trip: ClosedRange<Date>? {
        get {
            guard let days = UserDefaults.standard.array(forKey: tripKey) as? [Date],
                  days.count == 2, days[0] <= days[1], days[1] >= today else { return nil }
            return days[0]...days[1]
        }
        set { UserDefaults.standard.set(newValue.map { [$0.lowerBound, $0.upperBound] }, forKey: tripKey) }
    }

    /// 취향 분류 이름. 시안의 `referenceThemes`와 같다.
    static let themeNames = ["로컬 맛집", "힐링 · 웰니스", "트레킹 · 액티비티", "문화 · 공간", "한라산 등반"]
    static let transportNames = ["자동차", "대중교통", "도보", "자전거"]

    static var themes: [String] {
        get { UserDefaults.standard.stringArray(forKey: themesKey) ?? ["로컬 맛집", "힐링 · 웰니스"] }
        set {
            UserDefaults.standard.set(newValue, forKey: themesKey)
            TravelPreference.selected = Set(TravelPreference.allCases.filter { newValue.contains($0.title) })
        }
    }

    static var transport: String {
        get { UserDefaults.standard.string(forKey: transportKey) ?? "자동차" }
        set { UserDefaults.standard.set(newValue, forKey: transportKey) }
    }

    static var region: String {
        get { UserDefaults.standard.string(forKey: regionKey) ?? "제주 서부" }
        set { UserDefaults.standard.set(newValue, forKey: regionKey) }
    }

    static var completedAt: Date? {
        get { UserDefaults.standard.object(forKey: completedKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: completedKey) }
    }

    static var isFresh: Bool { trip != nil }

    static func complete(themes: [String]? = nil, transport: String? = nil, region: String? = nil) {
        let selectedThemes = themes ?? []
        self.themes = selectedThemes.isEmpty ? self.themes : selectedThemes
        if let transport { self.transport = transport }
        if let region { self.region = region }
        completedAt = Date()
    }

    static func reset() {
        for key in [tripKey, themesKey, transportKey, regionKey, completedKey] { UserDefaults.standard.removeObject(forKey: key) }
        TravelPreference.reset()
    }
}

/// 라이트/다크 화면 설정. 앱은 항상 라이트로 시작하고, 마이에서 바꾼 값만 기억한다.
enum AppAppearance {
    private static let key = "jejusai-appearance"

    /// 저장된 값이 없으면 라이트. 기기의 다크 모드 설정은 따르지 않는다.
    static var isDark: Bool {
        get { UserDefaults.standard.string(forKey: key) == "dark" }
        set { UserDefaults.standard.set(newValue ? "dark" : "light", forKey: key) }
    }

    static var style: UIUserInterfaceStyle { isDark ? .dark : .light }

    /// 연결된 모든 창에 현재 설정을 적용한다.
    static func apply() {
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

/// 위치 권한 상태를 마이 화면에 보여 주기 위한 읽기 전용 도우미.
enum LocationAccess {
    enum State { case allowed, denied, notDetermined }

    static var state: State {
        switch CLLocationManager().authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: return .allowed
        case .denied, .restricted: return .denied
        default: return .notDetermined
        }
    }

    static var label: String {
        switch state {
        case .allowed: return "허용됨"
        case .denied: return "거부됨"
        case .notDetermined: return "확인 필요"
        }
    }
}

extension UIColor {
    /// 라이트와 다크에서 다른 색을 쓰는 동적 색.
    convenience init(light: UIColor, dark: UIColor) {
        self.init { trait in trait.userInterfaceStyle == .dark ? dark : light }
    }
}

/// 마이의 "여행 기본 설정". 로컬 무드 발견 화면이 처음 보여 줄 컨디션과 남은 시간이다.
enum JourneyDefaults {
    private static let paceKey = "jejusai-journey-active"
    private static let hoursKey = "jejusai-journey-hours"
    static let hourOptions = [2, 4, 6]

    /// `true`이면 활동적으로, `false`이면 여유롭게.
    static var isActive: Bool {
        get { UserDefaults.standard.bool(forKey: paceKey) }
        set { UserDefaults.standard.set(newValue, forKey: paceKey) }
    }

    static var hours: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: hoursKey)
            return hourOptions.contains(value) ? value : 4
        }
        set { UserDefaults.standard.set(newValue, forKey: hoursKey) }
    }
}

extension LocationAccess {
    private static let manager = CLLocationManager()

    /// 아직 묻지 않았으면 위치 권한을 요청한다.
    static func request() {
        guard state == .notDetermined else { return }
        manager.requestWhenInUseAuthorization()
    }

    /// 거부된 뒤에는 시스템 설정에서만 바꿀 수 있다.
    static func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
