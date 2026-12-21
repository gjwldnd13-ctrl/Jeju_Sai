import UIKit

enum CoursePlan: String, CaseIterable {
    case standard = "plan-a"
    case alternative = "plan-b"

    init(key: String) { self = key == "B" ? .alternative : .standard }

    var key: String { self == .alternative ? "B" : "A" }
    var displayName: String { self == .alternative ? "실내" : "야외" }
    var title: String { "날씨 맞춤 코스 · \(displayName)" }
}

final class FinishOnboardingSegue: UIStoryboardSegue {
    override func perform() {
        if let navigation = source.navigationController, navigation.presentingViewController != nil {
            (source.view.window?.rootViewController as? JourneyTabBarController)?.showHomeMap()
            navigation.dismiss(animated: true)
        } else {
            source.view.window?.rootViewController = destination
        }
    }
}

final class JourneyTabSegue: UIStoryboardSegue {
    override func perform() {
        guard let tabs = source.tabBarController as? JourneyTabBarController,
              let page = destination as? ViewController,
              let identifier = page.restorationIdentifier,
              let route = JourneyTabBarController.Route(rawValue: identifier) else { return }

        let plan = self.identifier.flatMap(CoursePlan.init(rawValue:))
        tabs.open(page, route: route, plan: plan)
    }
}

final class JourneyTabBarController: UITabBarController, UINavigationControllerDelegate {
    fileprivate enum Tab: Int {
        case home, discover, course, saved, my
    }

    fileprivate enum Route: String {
        case home, themes, mood, discover, weather, localCourse, weatherCourse, saved

        fileprivate var tab: Tab {
            switch self {
            case .home, .themes: .home
            case .mood, .discover, .weather: .discover
            case .localCourse, .weatherCourse: .course
            case .saved: .saved
            }
        }

        fileprivate var usesWeather: Bool? {
            switch self {
            case .mood, .discover, .localCourse: false
            case .weather, .weatherCourse: true
            default: nil
            }
        }
    }

    private var showsWeather = false
    // 홈에서 다른 테마를 둘러보고 돌아와도 편집 중인 일정과 플랜은 유지한다.
    private var inactiveTheme: (discover: DiscoverySheetViewController, course: RouteFlowViewController)?
    private weak var savedReturnTab: UIViewController?
    private weak var discoverReturnCourse: HallasanCourseViewController?

    // MARK: 하단 탭 바

    /// 시스템 탭 바는 숨기고(자리만 남겨 두어 화면 아래 여백은 그대로 유지된다) 시안 모양의 바를 대신 붙인다.
    private var bar: JourneyBarViewController?
    private var barHeight: NSLayoutConstraint?
    /// 바 안쪽 높이(시안의 61pt). 아래에 안전 영역(홈 인디케이터)이 더해진다.
    private static let barContentHeight: CGFloat = 61
    /// 숨겨 둔 시스템 탭 바가 이미 잡아 두는 높이. 모자란 만큼만 화면 아래 여백을 더한다.
    private static let systemBarContentHeight: CGFloat = 49

    override func viewDidLoad() {
        super.viewDidLoad()
        guard let bar = UIStoryboard(name: "Main", bundle: nil)
            .instantiateViewController(withIdentifier: "journeyBar") as? JourneyBarViewController,
              let barView = bar.view else { return }
        tabBar.isHidden = true
        tabBar.isUserInteractionEnabled = false

        // `addChild`를 쓰면 탭 목록(`viewControllers`)에 들어가 버리므로, 뷰만 붙이고 참조는 이 속성으로 유지한다.
        barView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(barView)
        let height = barView.heightAnchor.constraint(equalToConstant: Self.barContentHeight + view.safeAreaInsets.bottom)
        NSLayoutConstraint.activate([
            barView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            barView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            barView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
        barHeight = height
        self.bar = bar
        bar.onSelect = { [weak self] index in self?.barTapped(index) }

        let tabs = viewControllers as? [UINavigationController] ?? []
        for navigation in tabs { navigation.delegate = self }
        if tabs.indices.contains(Tab.course.rawValue) {
            connectCourseMaps(discover: tabs[Tab.discover.rawValue].viewControllers.first,
                              course: tabs[Tab.course.rawValue].viewControllers.first)
        }
        refreshBar(animated: false)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        barHeight?.constant = Self.barContentHeight + view.safeAreaInsets.bottom
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let barView = bar?.view { view.bringSubviewToFront(barView) }
    }

    override var selectedIndex: Int {
        didSet { refreshBar(animated: false) }
    }

    override var selectedViewController: UIViewController? {
        didSet { refreshBar(animated: false) }
    }

    func showSaved(_ section: SavedViewController.Section, returningToCourse: Bool = false) {
        guard let tabs = viewControllers as? [UINavigationController],
              let saved = tabs[Tab.saved.rawValue].viewControllers.first as? SavedViewController else { return }
        let previous = selectedViewController
        saved.section = section
        tabs[Tab.saved.rawValue].popToRootViewController(animated: false)
        selectedIndex = Tab.saved.rawValue
        savedReturnTab = returningToCourse && previous !== tabs[Tab.saved.rawValue] ? previous : nil
    }

    func showHomeMap() {
        guard let home = viewControllers?.first as? UINavigationController else { return }
        home.popToRootViewController(animated: selectedIndex == Tab.home.rawValue)
        if selectedIndex != Tab.home.rawValue { selectedIndex = Tab.home.rawValue }
    }

    func barTapped(_ index: Int) {
        if index == Tab.home.rawValue {
            showHomeMap()
        } else if index == selectedIndex {
            (selectedViewController as? UINavigationController)?.popToRootViewController(animated: true)
        } else {
            selectJourneyTab(at: index)
        }
    }

    func selectJourneyTab(at index: Int) {
        guard index != selectedIndex else { return }
        let course = (selectedViewController as? UINavigationController)?.topViewController as? HallasanCourseViewController
        selectedIndex = index
        if index == Tab.discover.rawValue { discoverReturnCourse = course }
    }

    /// 현재 탭과 지금 보이는 화면에 맞춰 바를 갱신한다.
    private func refreshBar(animated: Bool) {
        if #available(iOS 18.0, *), traitCollection.userInterfaceIdiom == .pad {
            // 홈(메인 지도)은 iPhone과 같이 탭 바 없이 지도만 보여 준다.
            setTabBarHidden([Tab.home.rawValue, Tab.discover.rawValue, Tab.saved.rawValue, Tab.my.rawValue].contains(selectedIndex), animated: false)
        }
        if selectedIndex != Tab.saved.rawValue { savedReturnTab = nil }
        if selectedIndex != Tab.discover.rawValue { discoverReturnCourse = nil }
        guard let bar else { return }
        bar.update(selectedIndex: selectedIndex)
        let top = (selectedViewController as? UINavigationController)?.topViewController
        if let top { applyBarState(to: top) }
        setBarHidden(Self.hidesBar(top), animated: animated)
    }

    fileprivate static func hidesBar(_ viewController: UIViewController?) -> Bool {
        (viewController as? ViewController)?.hidesJourneyBar ?? false
    }

    /// 화면 아래 여백을 바 상태에 맞춘다. 숨겨 둔 시스템 탭 바가 잡는 높이를 기준으로,
    /// 바가 보이면 모자란 만큼 더하고 숨기면 그만큼 뺀다(홈 인디케이터 영역만 남는다).
    fileprivate func applyBarState(to viewController: UIViewController) {
        let hidden = Self.hidesBar(viewController)
        viewController.additionalSafeAreaInsets.bottom = hidden
            ? -Self.systemBarContentHeight
            : Self.barContentHeight - Self.systemBarContentHeight
    }

    private func setBarHidden(_ hidden: Bool, animated: Bool) {
        guard let barView = bar?.view else { return }
        let change = { barView.alpha = hidden ? 0 : 1 }
        barView.isUserInteractionEnabled = !hidden
        animated ? UIView.animate(withDuration: 0.25, animations: change) : change()
    }

    func openDiscoverTab() { selectedIndex = Tab.discover.rawValue }

    func returnFromDiscoverToHallasan() -> Bool {
        guard selectedIndex == Tab.discover.rawValue,
              let course = discoverReturnCourse,
              let navigation = course.navigationController,
              navigation.topViewController === course else { return false }
        selectedViewController = navigation
        return true
    }

    func returnFromSavedToCourse() -> Bool {
        guard let savedReturnTab else { return false }
        selectedViewController = savedReturnTab
        return true
    }

    fileprivate func open(_ destination: ViewController, route: Route, plan: CoursePlan?) {
        guard let tabs = viewControllers as? [UINavigationController] else { return }
        let previous = selectedViewController as? UINavigationController
        if route == .saved,
           previous?.topViewController is RouteFlowViewController || previous?.topViewController is HallasanCourseViewController {
            showSaved(.courses, returningToCourse: true)
            return
        }
        if let usesWeather = route.usesWeather, usesWeather != showsWeather {
            switchRecommendationTabs(tabs, toWeather: usesWeather)
        }

        let navigation = tabs[route.tab.rawValue]
        let animated = selectedViewController === navigation
        if let existing = navigation.viewControllers.last(where: { $0.restorationIdentifier == route.rawValue }) as? ViewController {
            if let course = existing as? LocalCourseViewController,
               let incoming = destination as? LocalCourseViewController,
               let placeIDs = incoming.selectedPlaceIDs {
                course.onMoodEdit = nil
                course.transport = incoming.transport
                course.origin = incoming.origin
                course.draftDeparture = incoming.draftDeparture ?? course.draftDeparture
                course.replacePlaceIDs(with: placeIDs)
                course.onMoodEdit = incoming.onMoodEdit
            }
            if let course = existing as? WeatherCourseViewController {
                if let incoming = destination as? WeatherCourseViewController, let sky = incoming.weatherSky {
                    course.weatherSky = sky
                }
                if let plan { course.openPlan(plan) }
            }
            if existing !== navigation.topViewController {
                navigation.popToViewController(existing, animated: animated)
            }
        } else {
            if let plan, let course = destination as? WeatherCourseViewController { course.openPlan(plan) }
            navigation.pushViewController(destination, animated: animated)
        }
        selectedViewController = navigation
    }

    // 편집 탭 한 쌍만 연결한다. 저장 목록에서 새로 여는 코스는 독립적으로 조회한다.
    private func connectCourseMaps(discover: UIViewController?, course: UIViewController?) {
        guard let discover = discover as? DiscoverySheetViewController,
              let course = course as? RouteFlowViewController else { return }
        discover.routeDirections.shareResults(with: course.routeDirections)
    }

    private func switchRecommendationTabs(_ tabs: [UINavigationController], toWeather: Bool) {
        let previous = inactiveTheme
        if let discover = tabs[Tab.discover.rawValue].viewControllers.first as? DiscoverySheetViewController,
           let course = tabs[Tab.course.rawValue].viewControllers.first as? RouteFlowViewController {
            inactiveTheme = (discover, course)
        } else {
            inactiveTheme = nil
        }
        if let previous, previous.course.isWeather == toWeather {
            tabs[Tab.discover.rawValue].setViewControllers([previous.discover], animated: false)
            tabs[Tab.course.rawValue].setViewControllers([previous.course], animated: false)
            showsWeather = toWeather
            return
        }
        let discover = UIStoryboard(name: toWeather ? "Weather" : "Discover", bundle: nil)
            .instantiateViewController(withIdentifier: toWeather ? Route.weather.rawValue : Route.mood.rawValue)
        let course = UIStoryboard(name: "Course", bundle: nil)
            .instantiateViewController(withIdentifier: toWeather ? Route.weatherCourse.rawValue : Route.localCourse.rawValue)
        if let weather = course as? WeatherCourseViewController {
            weather.transport = OnboardingStore.transport == "대중교통" ? "버스" : OnboardingStore.transport
        }

        connectCourseMaps(discover: discover, course: course)
        tabs[Tab.discover.rawValue].setViewControllers([discover], animated: false)
        tabs[Tab.course.rawValue].setViewControllers([course], animated: false)
        showsWeather = toWeather
    }
}

extension JourneyTabBarController {
    /// 화면이 바뀔 때, 하단 바를 숨겨야 하는 화면(`hidesJourneyBar`)이면 함께 숨긴다.
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {
        guard navigationController === selectedViewController, let barView = bar?.view else { return }
        let hidden = Self.hidesBar(viewController)
        applyBarState(to: viewController)
        barView.isUserInteractionEnabled = !hidden
        if let coordinator = navigationController.transitionCoordinator, animated {
            coordinator.animate(alongsideTransition: { _ in barView.alpha = hidden ? 0 : 1 }, completion: { context in
                if context.isCancelled { self.refreshBar(animated: false) }
            })
        } else {
            barView.alpha = hidden ? 0 : 1
        }
    }
}

