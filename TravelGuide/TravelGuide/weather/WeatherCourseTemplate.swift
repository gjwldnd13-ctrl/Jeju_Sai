import UIKit

/// 기존 코스 스토리보드에서 야외 코스와 실내 대체 코스를 각각 여는 템플릿.
@MainActor
enum WeatherCourseTemplate {
    static func makePlanA() -> WeatherCourseViewController {
        make(plan: .standard)
    }

    static func makePlanB() -> WeatherCourseViewController {
        make(plan: .alternative)
    }

    private static func make(plan: CoursePlan) -> WeatherCourseViewController {
        let screen: WeatherCourseViewController = UIStoryboard(name: "Course", bundle: nil)
            .instantiateViewController(identifier: "weatherCourse")
        CourseContext(screen: screen, plan: plan).install()
        return screen
    }
}

@MainActor
private final class CourseContext {
    private static let actionPrefix = "weather-course-template."

    private weak var screen: WeatherCourseViewController?
    private let plan: CoursePlan
    private let categoryIndex = JejuSample.categoryIndex
    private let weatherIndex = JejuSample.weatherIndex

    init(screen: WeatherCourseViewController, plan: CoursePlan) {
        self.screen = screen
        self.plan = plan
    }

    func install() {
        guard let screen else { return }
        withCourseSelection {
            screen.updateHeading(plan.title)
            screen.loadViewIfNeeded()
        }

        let primary = screen.sheet.onPrimary
        screen.sheet.onPrimary = {
            self.perform { primary?() }
        }

        let savedButton: UIButton = screen.trailingButton
        savedButton.enumerateEventHandlers { action, _, events, _ in
            if let action, events.contains(.touchUpInside) {
                savedButton.removeAction(identifiedBy: action.identifier, for: .touchUpInside)
            }
        }
        savedButton.addAction(UIAction { [weak screen] _ in
            guard let screen else { return }
            if screen.tabBarController is JourneyTabBarController {
                screen.openSavedTab()
            } else {
                let saved = UIStoryboard(name: "Saved", bundle: nil).instantiateViewController(identifier: "saved")
                screen.show(saved, sender: nil)
            }
        }, for: .touchUpInside)
        bindCourseActions()
    }

    private func withCourseSelection(_ action: () -> Void) {
        // 기존 코스 화면은 공유 선택값을 사용하므로 현재 동작에만 템플릿의 선택값을 적용한다.
        let previousCategory = JejuSample.categoryIndex
        let previousWeather = JejuSample.weatherIndex
        JejuSample.categoryIndex = categoryIndex
        JejuSample.weatherIndex = weatherIndex
        defer {
            JejuSample.categoryIndex = previousCategory
            JejuSample.weatherIndex = previousWeather
        }
        action()
    }

    private func perform(_ action: () -> Void) {
        withCourseSelection(action)
        // 플랜 전환과 코스 편집으로 새 버튼이 만들어지면 새 버튼에도 선택값을 적용한다.
        bindCourseActions()
    }

    private func bindCourseActions() {
        guard let screen else { return }
        bindActions(in: screen.titleStack)
        bindActions(in: screen.sheet.content)
    }

    private func bindActions(in view: UIView) {
        if let control = view as? UIControl {
            control.enumerateEventHandlers { action, _, events, _ in
                guard let action, events.contains(.touchUpInside),
                      !action.identifier.rawValue.hasPrefix(Self.actionPrefix) else { return }
                let identifier = UIAction.Identifier(Self.actionPrefix + action.identifier.rawValue)
                control.removeAction(identifiedBy: action.identifier, for: .touchUpInside)
                control.addAction(UIAction(identifier: identifier) { [weak control] _ in
                    guard let control else { return }
                    self.perform { control.sendAction(action) }
                }, for: .touchUpInside)
            }
        }
        view.subviews.forEach { bindActions(in: $0) }
    }
}
