//
//  ViewController.swift
//  TravelGuide
//
//  Created by 장주진 on 12/11/26.
//

import UIKit

class ViewController: UIViewController {
    /// `true`이면 이 화면에서는 하단 탭 바를 보이지 않는다. 화면 종류에 따라 하위 클래스가 정한다.
    var hidesJourneyBar: Bool { false }

    /// 상단의 하트 버튼에서 저장 화면(탭 4번째)으로 이동한다.
    func openSavedTab() {
        tabBarController?.selectedIndex = 3
    }

    @IBOutlet private weak var headingLabel: UILabel!

    override func viewDidLoad() {
        super.viewDidLoad()
        headingLabel?.text = title
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        super.prepare(for: segue, sender: sender)
        guard let identifier = segue.identifier,
              let destination = segue.destination as? ViewController else { return }

        for prefix in ["region:", "places:"] where identifier.hasPrefix(prefix) {
            destination.updateHeading(String(identifier.dropFirst(prefix.count)))
        }
    }

    @IBAction private func choosePlan(_ sender: UIButton) {
        let plan: CoursePlan = sender.tag == 2 ? .alternative : .standard
        if let course = self as? WeatherCourseViewController {
            course.openPlan(plan)
        } else {
            updateHeading(plan.title)
        }
    }

    @IBAction func unwindFromPlaceDetail(_ segue: UIStoryboardSegue) {}

    func updateHeading(_ heading: String) {
        title = heading
        headingLabel?.text = heading
    }
}
