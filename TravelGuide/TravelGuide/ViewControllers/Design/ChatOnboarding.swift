import CoreLocation
import UIKit

/// 마이에서 다시 열어도 기기별 화면 방향을 유지한다.
final class OnboardingNavigationController: UINavigationController {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        traitCollection.userInterfaceIdiom == .pad ? .landscape : .portrait
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        guard traitCollection.userInterfaceIdiom == .pad else { return .portrait }
        let orientation = presentingViewController?.viewIfLoaded?.window?.windowScene?.effectiveGeometry.interfaceOrientation
        return orientation == .landscapeLeft ? .landscapeLeft : .landscapeRight
    }
}

/// 첫 실행과 여행 종료 후 날짜를 확인하는 대화형 온보딩(SC-01).
/// 날씨 인사 뒤 질문 두 개(오늘 하고 싶은 것, 이동수단)에 답하면 지도로 간다.
final class ChatOnboardingViewController: UIViewController, CLLocationManagerDelegate {
    // MARK: 화면 부품(스토리보드)

    @IBOutlet private weak var cancelButton: UIButton!
    @IBOutlet private weak var heroHeightLimit: NSLayoutConstraint!
    @IBOutlet private weak var speakerLabel: UILabel!
    @IBOutlet private weak var brandLabel: UILabel!
    @IBOutlet private weak var illustration: UIImageView!
    @IBOutlet private weak var mapButton: UIButton!
    @IBOutlet private weak var resetButton: UIButton!
    @IBOutlet private weak var weatherEffects: OnboardingWeatherView!
    @IBOutlet private weak var locationButton: UIButton!
    @IBOutlet private weak var weatherLabel: UILabel!
    @IBOutlet private weak var chatScroll: UIScrollView!
    @IBOutlet private weak var chatStack: UIStackView!
    @IBOutlet private weak var repliesStack: UIStackView!
    @IBOutlet private weak var completionActions: UIStackView!

    // MARK: 색

    private enum Look {
        static let paper = UIColor(named: "OnboardingBackground") ?? PagePalette.adaptive.background
        static let cream = UIColor(named: "OnboardingCard") ?? PagePalette.adaptive.card
        static let line = UIColor(named: "OnboardingLine") ?? PagePalette.adaptive.line
        static let ink = UIColor(named: "OnboardingInk") ?? PagePalette.adaptive.ink
        static let blue = UIColor(hex: 0x3049D8)
    }

    // MARK: 대화 내용

    private struct Region {
        let name: String
        let label: String
        let latitude: Double
        let longitude: Double
    }

    private static let regions = [
        Region(name: "애월", label: "서부 · 애월/한림", latitude: 33.463, longitude: 126.320),
        Region(name: "제주시", label: "북부 · 제주시/공항", latitude: 33.500, longitude: 126.531),
        Region(name: "성산", label: "동부 · 성산/구좌", latitude: 33.462, longitude: 126.934),
        Region(name: "서귀포", label: "남부 · 서귀포/중문", latitude: 33.253, longitude: 126.561),
    ]

    private struct Weather {
        var sky = OnboardingWeatherView.Sky.clear
        var label = "맑음"
        var temperature = 8
        var windText = "바람 잔잔"
        var isSample = true
        var isWet = false
        var isWindy = false
    }

    private enum ReplyAction {
        case keepPreferences, restartQuestions
        case tripDates
        case theme(String), transport(String)
    }

    private struct ChatLine: ExpressibleByStringLiteral {
        let text: () -> String

        init(stringLiteral key: String) {
            text = { key }
        }

        init(text: @escaping () -> String) {
            self.text = text
        }
    }

    private struct Reply {
        let title: String
        let action: ReplyAction
    }

    var skipsSavedPreferences = false
    private var trip = OnboardingStore.trip

    private enum Question { case theme, transport }

    private let fallbackRegion: Region = {
        let sample = ExampleLocationStore.current
        return Region(name: sample.name, label: sample.regionLabel,
                      latitude: sample.latitude, longitude: sample.longitude)
    }()
    private enum LocationFallback {
        case permission, unavailable, outsideJeju

        var explanation: String {
            switch self {
            case .permission: return "위치 권한이 없어 예시 위치로 안내할게."
            case .unavailable: return "현재 위치를 찾지 못해 예시 위치로 안내할게."
            case .outsideJeju: return "제주 밖에서는 예시 위치로 안내할게."
            }
        }
    }
    private var locationFallback: LocationFallback = .unavailable
    private var isLocating = true

    private lazy var region = fallbackRegion
    private var weather = Weather()
    private var answers: (theme: String?, transport: String?) = (nil, nil)
    private var displayedLines: [(label: UILabel, line: ChatLine)] = []
    private var pendingReplies: [Reply] = []
    private var currentQuestion: ChatLine?
    private var busy = false
    private var finished = false

    private let locator = CLLocationManager()
    private var tracking = false
    private var latestLocation: CLLocation?
    private var locationTimeoutTask: Task<Void, Never>?
    private var weatherTask: Task<Void, Never>?
    private var receivedWeather = false

    // MARK: 생명 주기

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Look.paper
        locator.delegate = self
        locator.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locator.distanceFilter = 500
        NotificationCenter.default.addObserver(self, selector: #selector(startTracking),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopTracking),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(sharedLocationChanged),
                                               name: DeviceLocationStore.didChange, object: nil)
        chatStack.accessibilityTraits = .updatesFrequently
        cancelButton.isHidden = !skipsSavedPreferences
        cancelButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .systemFont(ofSize: 17, weight: .semibold)
            return attributes
        }
        updateChatLayout()
        configureLabels()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: ChatOnboardingViewController, _) in
            controller.refreshBubbleBorders()
            controller.renderReplies()
            controller.updateChips()
        }
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (controller: ChatOnboardingViewController, _: UITraitCollection) in
            for (label, _) in controller.displayedLines {
                label.font = controller.chatFont(lead: label.tag == 1, mine: label.tag == 2)
            }
            controller.renderReplies()
            controller.updateChatLayout()
            // 글자 크기가 바뀐 뒤 스택의 실제 높이가 정해지면 마지막 답변까지 표시한다.
            DispatchQueue.main.async { [weak controller] in
                controller?.scrollToBottom(animated: false)
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }

    private var started = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startTracking()
        guard !started else { return }
        started = true
        Task { await start() }
    }

    private func updateChatLayout() {
        // 큰 글자에서는 삽화보다 질문과 답변 영역에 공간을 더 배정한다.
        heroHeightLimit.priority = UILayoutPriority(traitCollection.preferredContentSizeCategory.isAccessibilityCategory ? 751 : 749)
    }

    private func configureLabels() {
        brandLabel.text = "제주사이"
        speakerLabel.text = "제주 사는 친구 · 방금"
        illustration.accessibilityLabel = "귤이 올라간 제주 미니어처 일러스트"
        mapButton.configuration?.title = "지도 열기 →"
        resetButton.accessibilityLabel = "대화 초기화"
        resetButton.configuration?.preferredSymbolConfigurationForImage = .init(pointSize: 18, weight: .semibold)
        weatherEffects.accessibilityLabel = "오늘의 제주 날씨 효과"
        weatherEffects.accessibilityHint = "날씨 효과를 다시 보여 줍니다."
        updateChips()
        renderReplies()
    }

    // MARK: 흐름

    private func start() async {
        busy = true
        // 인사만 잠시 기다리고 위치·날씨 조회는 대화 중에도 계속한다.
        for _ in 0..<25 {
            if receivedWeather { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        await say([greeting()], lead: true)
        await askDates()
    }

    private func askDates() async {
        if trip == nil {
            let prompt: ChatLine = "제주에는 언제부터 언제까지 있을 거야?"
            await say([prompt])
            offer([Reply(title: "여행 기간 선택", action: .tripDates)], question: prompt)
        } else if OnboardingStore.completedAt != nil && !skipsSavedPreferences {
            let themes = OnboardingStore.themes
            await say([ChatLine {
                String(format: "지난번 취향\n%@\n오늘도 그대로 갈까?", themes.joined(separator: "\n"))
            }])
            offer([Reply(title: "그대로 지도 열기", action: .keepPreferences),
                   Reply(title: "다시 답하기", action: .restartQuestions)], question: "오늘도 그대로 갈까?")
        } else {
            await ask(.theme)
        }
        busy = false
    }

    private func ask(_ question: Question) async {
        busy = true
        switch question {
        case .theme:
            let prompt = ChatLine { [weak self] in
                guard let self else { return "" }
                if self.weather.isSample { return "오늘은 뭐 하고 싶어?" }
                switch self.weather.sky {
                case .cloud where self.weather.label == "흐림":
                    return "구름이 많아도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?"
                case .rain: return "비 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?"
                case .snow: return "눈 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?"
                default: return "오늘은 뭐 하고 싶어?"
                }
            }
            await say([prompt])
            let all = [Reply(title: "걷고 싶어", action: .theme("트레킹 · 액티비티")),
                       Reply(title: "맛있는 거", action: .theme("로컬 맛집")),
                       Reply(title: "쉬고 싶어", action: .theme("힐링 · 웰니스")),
                       Reply(title: "한라산 오르고 싶어", action: .theme("한라산 등반"))]
            offer(weather.isWet ? [all[2], all[1], all[0], all[3]] : all, question: "오늘은 뭐 하고 싶어?")
        case .transport:
            await say(["좋아, 기억해 둘게.", "차는 있어?"])
            offer([Reply(title: "있어", action: .transport("자동차")),
                   Reply(title: "자전거 탈 거야", action: .transport("자전거")),
                   Reply(title: "대중교통을 이용할 거야", action: .transport("대중교통")),
                   Reply(title: "없어, 뚜벅이야", action: .transport("도보"))], question: "차는 있어?")
        }
        busy = false
    }

    private func answer(_ reply: Reply) async {
        guard !busy, !finished else { return }
        if case .tripDates = reply.action {
            view.endEditing(true)
            TripDatesViewController.show(from: self) { [weak self] dates in
                guard let self else { return }
                self.trip = dates
                self.clearReplies()
                self.append(ChatLine { TripDateText.summary(dates, inBubble: true) }, mine: true)
                self.busy = true
                Task { await self.askDates() }
            }
            return
        }
        clearReplies()
        append(ChatLine(stringLiteral: reply.title), mine: true)
        switch reply.action {
        case .tripDates: return
        case .keepPreferences:
            finish()
        case .restartQuestions:
            await ask(.theme)
        case .theme(let value):
            answers.theme = value
            await ask(.transport)
        case .transport(let value):
            answers.transport = value
            busy = true
            await say(["다 기억해 둘게.", "이제 지도에서 가고 싶은 쪽을 골라 봐."])
            currentQuestion = nil
            completionActions.isHidden = false
            busy = false
            scrollToBottom()
        }
    }

    @IBAction private func cancelPreferences(_ sender: UIButton) {
        guard skipsSavedPreferences, !finished else { return }
        finished = true
        stopTracking()
        navigationController?.dismiss(animated: true)
    }

    @IBAction private func openMap(_ sender: UIButton) {
        guard !busy, !completionActions.isHidden else { return }
        finish()
    }

    @IBAction private func resetConversation(_ sender: UIButton) {
        guard !busy, !finished, !completionActions.isHidden else { return }
        busy = true
        completionActions.isHidden = true
        clearReplies()
        answers = (nil, nil)
        currentQuestion = nil
        view.endEditing(true)
        chatStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        displayedLines.removeAll()
        Task {
            await say([greeting()], lead: true)
            trip = OnboardingStore.trip
            await askDates()
        }
    }

    private func finish() {
        guard !finished, let trip else { return }
        OnboardingStore.trip = trip
        finished = true
        view.endEditing(true)
        stopTracking()
        OnboardingStore.complete(themes: answers.theme.map { [$0] }, transport: answers.transport, region: region.label)
        if let navigation = navigationController, navigation.presentingViewController != nil {
            (view.window?.rootViewController as? JourneyTabBarController)?.showHomeMap()
            navigation.dismiss(animated: true)
        } else if let window = view.window, let main = UIStoryboard(name: "Main", bundle: nil).instantiateInitialViewController() {
            UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve) { window.rootViewController = main }
        }
    }

    // MARK: 말풍선

    private func greeting() -> ChatLine {
        ChatLine { [weak self] in
            self?.greetingText() ?? ""
        }
    }

    private func greetingText() -> String {
        if isLocating { return "지금 있는 곳을 확인하고 있어.\n잠시만 기다려 줘." }
        let name = region.name
        let topic = name + (Self.hasFinalConsonant(name) ? "은" : "는")
        let area = topic
        let prefix = latestLocation == nil ? locationFallback.explanation + "\n" : ""
        if weather.isSample {
            let status = receivedWeather ? "오늘 %@ 날씨를 확인하지 못했어." : "오늘 %@ 날씨를 확인 중이야."
            return prefix + String(format: status, area)
        }
        let key: String
        switch weather.sky {
        case .rain: key = "오늘 %@ 비가 와.\n우산은 챙겼지?"
        case .snow: key = "오늘 %@ 눈이 와.\n길이 미끄러울 수 있어."
        case .fog: key = "오늘 %@ 안개가 끼었어.\n천천히 움직여 보자."
        case .cloud:
            key = weather.label == "구름 조금" ? "오늘 %@ 구름이 조금 있어.\n그래도 다니기엔 괜찮아." : "오늘 %@ 흐려.\n그래도 다니기엔 괜찮아."
        case .clear:
            key = weather.isWindy ? "오늘 %@ 맑아.\n바람이 꽤 불어." : "오늘 %@ 맑아.\n바람도 잔잔해."
        }
        return prefix + String(format: key, area)
    }

    private static func hasFinalConsonant(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.last, (0xAC00...0xD7A3).contains(scalar.value) else { return false }
        return (scalar.value - 0xAC00) % 28 > 0
    }

    private func say(_ lines: [ChatLine], lead: Bool = false) async {
        for (index, line) in lines.enumerated() {
            let typing = makeBubble(text: "···", mine: false, lead: false).row
            chatStack.addArrangedSubview(typing)
            scrollToBottom()
            try? await Task.sleep(nanoseconds: 520_000_000)
            typing.removeFromSuperview()
            append(line, mine: false, lead: lead && index == 0)
            try? await Task.sleep(nanoseconds: 140_000_000)
        }
    }

    private func append(_ line: ChatLine, mine: Bool, lead: Bool = false) {
        guard !finished else { return }
        let text = line.text()
        let (row, label) = makeBubble(text: text, mine: mine, lead: lead)
        displayedLines.append((label, line))
        chatStack.addArrangedSubview(row)
        UIAccessibility.post(notification: .announcement, argument: text)
        scrollToBottom()
    }

    private func chatFont(lead: Bool = false, mine: Bool = false) -> UIFont {
        UIFontMetrics(forTextStyle: lead ? .title3 : .body).scaledFont(
            for: .systemFont(ofSize: lead ? 20 : 16, weight: lead || mine ? .heavy : .regular))
    }

    private func makeBubble(text: String, mine: Bool, lead: Bool) -> (row: UIView, label: UILabel) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.tag = lead ? 1 : mine ? 2 : 0
        label.font = chatFont(lead: lead, mine: mine)
        label.adjustsFontForContentSizeCategory = true
        label.textAlignment = mine ? .right : .natural
        label.textColor = mine ? .white : Look.ink
        label.translatesAutoresizingMaskIntoConstraints = false
        let bubble = UIView()
        bubble.tag = mine ? 1 : 0
        bubble.backgroundColor = mine ? Look.blue : Look.cream
        bubble.layer.cornerRadius = 16
        bubble.layer.maskedCorners = mine ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner]
                                          : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        bubble.layer.borderWidth = 1
        bubble.layer.borderColor = (mine ? Look.blue : Look.line).resolvedColor(with: traitCollection).cgColor
        bubble.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 12), label.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -12),
            label.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 15), label.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -15),
        ])
        let spacer = UIView()
        let row = UIStackView(arrangedSubviews: mine ? [spacer, bubble] : [bubble, spacer])
        row.axis = .horizontal
        bubble.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor, multiplier: 0.82).isActive = true
        return (row, label)
    }

    /// CALayer의 테두리는 동적 색을 자동으로 다시 계산하지 않으므로 모드 변경 시 갱신한다.
    private func refreshBubbleBorders() {
        for case let row as UIStackView in chatStack.arrangedSubviews {
            for bubble in row.arrangedSubviews where bubble.layer.borderWidth > 0 {
                let mine = bubble.tag == 1
                bubble.layer.borderColor = (mine ? Look.blue : Look.line).resolvedColor(with: traitCollection).cgColor
            }
        }
    }

    private func offer(_ replies: [Reply], question: ChatLine) {
        pendingReplies = replies
        currentQuestion = question
        renderReplies()
        scrollToBottom()
    }

    private func renderReplies() {
        repliesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, reply) in pendingReplies.enumerated() {
            var config = index == 0 ? UIButton.Configuration.filled() : UIButton.Configuration.plain()
            config.cornerStyle = .capsule
            config.baseBackgroundColor = index == 0 ? Look.blue : Look.cream
            config.baseForegroundColor = index == 0 ? .white : Look.ink
            config.background.strokeColor = index == 0 ? Look.blue : Look.ink
            config.background.strokeWidth = 1
            config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 18, bottom: 12, trailing: 18)
            config.titleAlignment = .trailing
            config.titleLineBreakMode = .byWordWrapping
            var text = AttributedString(reply.title)
            text.font = chatFont(mine: true)
            config.attributedTitle = text
            let button = UIButton(configuration: config)
            button.addAction(UIAction { [weak self] _ in Task { await self?.answer(reply) } }, for: .touchUpInside)
            repliesStack.addArrangedSubview(button)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            button.widthAnchor.constraint(lessThanOrEqualTo: repliesStack.widthAnchor).isActive = true
        }
        repliesStack.isHidden = pendingReplies.isEmpty
    }

    private func clearReplies() {
        pendingReplies = []
        repliesStack.isHidden = true
        repliesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    private func scrollToBottom(animated: Bool = true) {
        view.layoutIfNeeded()
        let offset = max(0, chatScroll.contentSize.height - chatScroll.bounds.height + chatScroll.adjustedContentInset.bottom)
        chatScroll.setContentOffset(CGPoint(x: 0, y: offset), animated: animated && !UIAccessibility.isReduceMotionEnabled)
    }

    private func updateChips() {
        for (label, line) in displayedLines {
            let text = line.text()
            if label.text != text { label.text = text }
        }
        let label = latestLocation == nil ? ExampleLocationStore.current.displayLabel : region.label
        let locationText = NSAttributedString(string: "⌖ \(label)",
            attributes: [.font: UIFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: Look.ink])
        if isLocating {
            locationButton.setAttributedTitle(nil, for: .normal)
            locationButton.setTitle("위치 확인 중…", for: .normal)
        } else {
            locationButton.setAttributedTitle(locationText, for: .normal)
        }
        locationButton.accessibilityHint = "현재 위치를 다시 확인합니다."
        let skyLabel = weather.label
        let sample = weather.isSample ? " · 시연 값" : ""
        weatherLabel.text = "\(skyLabel) · \(weather.temperature)°C · \(weather.windText)\(sample)"
        weatherEffects.apply(weather.sky, windy: weather.isWindy, label: skyLabel)
    }

    // MARK: 위치와 날씨

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopTracking()
    }

    @objc private func startTracking() {
        guard !finished, !tracking, viewIfLoaded?.window != nil else { return }
        tracking = true
        if let shared = DeviceLocationStore.recent { useLocation(shared) }
        configureLocation()
        if weatherTask == nil { requestWeather() }
    }

    @objc private func sharedLocationChanged() {
        guard tracking else { return }
        if let shared = DeviceLocationStore.recent {
            useLocation(shared)
        } else if LocationAccess.state != .allowed {
            useLocation(nil, reason: .permission)
        }
    }

    @objc private func stopTracking() {
        tracking = false
        isLocating = false
        locator.stopUpdatingLocation()
        locationTimeoutTask?.cancel()
        locationTimeoutTask = nil
        weatherTask?.cancel()
        weatherTask = nil
    }

    @IBAction private func retryLocation(_ sender: UIButton) {
        guard !finished, !isLocating else { return }
        switch locator.authorizationStatus {
        case .denied:
            let alert = UIAlertController(title: "위치 권한 허용",
                message: "현재 위치를 찾으려면 설정에서 위치 접근을 허용해 주세요.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "취소", style: .cancel))
            alert.addAction(UIAlertAction(title: "설정 열기", style: .default) { _ in
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            })
            present(alert, animated: true)
        case .restricted:
            let alert = UIAlertController(title: "위치 사용 제한",
                message: "기기 설정에서 위치 사용이 제한되어 있어요. 제한을 해제한 뒤 다시 시도해 주세요.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "확인", style: .default))
            present(alert, animated: true)
        default:
            locator.stopUpdatingLocation()
            locationTimeoutTask?.cancel()
            locationTimeoutTask = nil
            configureLocation()
        }
    }

    private func configureLocation() {
        guard tracking else { return }
        switch locator.authorizationStatus {
        case .notDetermined:
            isLocating = true
            updateChips()
            locator.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            // 홈에서 이미 받은 GPS가 있으면 예시 위치로 초기화하지 않는다.
            isLocating = latestLocation == nil
            updateChips()
            locator.startUpdatingLocation()
            if locationTimeoutTask == nil {
                locationTimeoutTask = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(10)) } catch { return }
                    self?.handleLocationFailure()
                }
            }
        default:
            locator.stopUpdatingLocation()
            DeviceLocationStore.clear()
            useLocation(nil, reason: .permission)
        }
    }

    private func useLocation(_ location: CLLocation?, reason: LocationFallback = .unavailable) {
        guard tracking else { return }
        locationTimeoutTask?.cancel()
        locationTimeoutTask = nil
        isLocating = false
        let point = location.flatMap { fix in
            TravelRegion.isInJeju(fix.coordinate) ? fix : nil
        }
        if point == nil { locationFallback = location == nil ? reason : .outsideJeju }
        if let point, let latestLocation, point.distance(from: latestLocation) < 500 {
            self.latestLocation = point
            updateChips()
            return
        }
        if point == nil && latestLocation == nil {
            updateChips()
            return
        }
        latestLocation = point
        let previous = region.name
        region = point.flatMap { fix in
            Self.regions.min { distance($0, fix.coordinate) < distance($1, fix.coordinate) }
        } ?? fallbackRegion
        if previous != region.name {
            weather = Weather()
            receivedWeather = false
        }
        updateChips()
        requestWeather()
    }

    /// 권한 허용과 좌표 수신은 별개다. 일시 오류에는 최근의 유효한 GPS를 유지한다.
    private func handleLocationFailure() {
        guard tracking else { return }
        let authorized = locator.authorizationStatus == .authorizedWhenInUse || locator.authorizationStatus == .authorizedAlways
        if authorized, let latestLocation, abs(latestLocation.timestamp.timeIntervalSinceNow) < 120 {
            useLocation(latestLocation)
        } else {
            useLocation(nil, reason: authorized ? .unavailable : .permission)
        }
    }

    private func requestWeather() {
        guard tracking else { return }
        weatherTask?.cancel()
        let query = latestLocation?.coordinate ?? CLLocationCoordinate2D(latitude: region.latitude, longitude: region.longitude)
        weatherTask = Task { [weak self] in
            while !Task.isCancelled {
                let result = await Self.fetchWeather(query)
                guard !Task.isCancelled, self?.tracking == true else { return }
                self?.receivedWeather = true
                self?.weather = result ?? Weather()
                self?.updateChips()
                try? await Task.sleep(for: .seconds(result == nil ? 60 : 900))
            }
        }
    }

    private static func fetchWeather(_ query: CLLocationCoordinate2D) async -> Weather? {
        guard let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(query.latitude)&longitude=\(query.longitude)&timezone=Asia/Seoul&current=temperature_2m,weather_code,precipitation,wind_speed_10m&wind_speed_unit=ms") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 7
        guard let (data, response) = try? await URLSession.shared.data(for: request), !Task.isCancelled,
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any],
              let code = current["weather_code"] as? Int,
              let temperature = current["temperature_2m"] as? Double, temperature.isFinite else { return nil }
        guard let wind = current["wind_speed_10m"] as? Double, wind.isFinite else { return nil }
        let rain = (current["precipitation"] as? Double) ?? 0
        var next = Weather()
        next.isSample = false
        next.temperature = Int(temperature.rounded())
        next.isWindy = wind >= 8
        next.windText = wind >= 8 ? "바람 강함" : wind >= 4 ? "바람 약간" : "바람 잔잔"
        switch code {
        case 71, 73, 75, 77, 85, 86:
            next.sky = .snow
            next.label = "눈"
            next.isWet = true
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99:
            next.sky = .rain
            next.label = "비"
            next.isWet = true
        case _ where rain >= 0.1:
            next.sky = .rain
            next.label = "비"
            next.isWet = true
        case 45...48:
            next.sky = .fog
            next.label = "안개"
        case ...1:
            break
        default:
            next.sky = .cloud
            next.label = code == 2 ? "구름 조금" : "흐림"
        }
        return next
    }

    private func distance(_ region: Region, _ here: CLLocationCoordinate2D) -> Double {
        hypot((region.latitude - here.latitude) * 111, (region.longitude - here.longitude) * 93)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let fix = locations.last, CLLocationCoordinate2DIsValid(fix.coordinate), fix.horizontalAccuracy >= 0,
              abs(fix.timestamp.timeIntervalSinceNow) < 120 else { return }
        Task { @MainActor in
            guard self.locator.authorizationStatus == .authorizedWhenInUse ||
                  self.locator.authorizationStatus == .authorizedAlways else { return }
            if !DeviceLocationStore.update(fix) { self.useLocation(DeviceLocationStore.recent ?? fix) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            guard self.tracking else { return }
            if denied {
                DeviceLocationStore.clear()
                self.useLocation(nil, reason: .permission)
            } else if self.isLocating, self.latestLocation == nil, self.locationTimeoutTask != nil {
                // 최초 조회 중의 일시 오류는 10초 대기 안에서 계속 재시도한다.
                return
            } else {
                self.handleLocationFailure()
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.configureLocation() }
    }
}
