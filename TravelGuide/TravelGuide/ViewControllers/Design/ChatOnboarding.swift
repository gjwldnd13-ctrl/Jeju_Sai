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

    @IBOutlet private weak var languageButton: UIButton!
    @IBOutlet private weak var speakerLabel: UILabel!
    @IBOutlet private weak var brandLabel: UILabel!
    @IBOutlet private weak var illustration: UIImageView!
    @IBOutlet private weak var mapButton: UIButton!
    @IBOutlet private weak var resetButton: UIButton!
    @IBOutlet private weak var weatherEffects: OnboardingWeatherView!
    @IBOutlet private weak var locationLabel: UILabel!
    @IBOutlet private weak var weatherLabel: UILabel!
    @IBOutlet private weak var chatScroll: UIScrollView!
    @IBOutlet private weak var chatStack: UIStackView!
    @IBOutlet private weak var repliesStack: UIStackView!
    @IBOutlet private weak var completionActions: UIStackView!
    @IBOutlet private weak var inputField: UITextField!
    @IBOutlet private weak var sendButton: UIButton!
    @IBOutlet private weak var inputBottom: NSLayoutConstraint!

    // MARK: 색

    private enum Look {
        static let paper = UIColor(hex: 0xF8F2E8)
        static let cream = UIColor(hex: 0xFFFAF0)
        static let line = UIColor(hex: 0xD9CFC1)
        static let ink = UIColor(hex: 0x20202A)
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
        let text: (OnboardingLanguage) -> String

        init(stringLiteral key: String) {
            text = { $0.text(key) }
        }

        init(text: @escaping (OnboardingLanguage) -> String) {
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

    private var region = ChatOnboardingViewController.regions[0]
    private var weather = Weather()
    private var hasCurrentLocation = false
    private var answers: (theme: String?, transport: String?) = (nil, nil)
    private var language = OnboardingLanguage.selected
    private var displayedLines: [(label: UILabel, line: ChatLine)] = []
    private var pendingReplies: [Reply] = []
    private var currentQuestion: ChatLine?
    private var busy = false
    private var finished = false

    private let locator = CLLocationManager()
    private var tracking = false
    private var latestLocation: CLLocation?
    private var weatherTask: Task<Void, Never>?
    private var receivedWeather = false

    // MARK: 생명 주기

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .light
        view.backgroundColor = Look.paper
        locator.delegate = self
        locator.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locator.distanceFilter = 500
        NotificationCenter.default.addObserver(self, selector: #selector(startTracking),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stopTracking),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        sendButton.addAction(UIAction { [weak self] _ in self?.submitText() }, for: .touchUpInside)
        inputField.addAction(UIAction { [weak self] _ in self?.submitText() }, for: .primaryActionTriggered)
        chatStack.accessibilityTraits = .updatesFrequently
        updateLanguage()
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
                                               name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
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

    @objc private func keyboardChanged(_ note: Notification) {
        guard let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
        let overlap = max(0, view.bounds.height - view.convert(frame, from: nil).minY - view.safeAreaInsets.bottom)
        inputBottom.constant = 10 + overlap
        UIView.animate(withDuration: 0.25) { self.view.layoutIfNeeded() }
        scrollToBottom()
    }

    private func selectLanguage(_ selection: OnboardingLanguage) {
        guard language != selection else { return }
        let isAtLatestMessage = chatScroll.contentSize.height - chatScroll.bounds.height - chatScroll.contentOffset.y < 20
        language = selection
        OnboardingLanguage.selected = selection
        updateLanguage()
        if isAtLatestMessage { scrollToBottom() }
    }

    private func updateLanguage() {
        var config = languageButton.configuration ?? .filled()
        config.cornerStyle = .capsule
        config.title = language.displayName
        config.image = UIImage(systemName: "globe")
        config.imagePadding = 6
        config.indicator = .popup
        config.baseForegroundColor = Look.ink
        config.baseBackgroundColor = Look.cream
        config.background.strokeColor = Look.line
        config.background.strokeWidth = 1
        languageButton.configuration = config
        languageButton.accessibilityLabel = language.text("언어")
        languageButton.accessibilityValue = language.displayName
        languageButton.showsMenuAsPrimaryAction = true
        let options = OnboardingLanguage.allCases.map { option in
            UIAction(title: option.displayName, state: option == language ? .on : .off) { [weak self] _ in
                self?.selectLanguage(option)
            }
        }
        languageButton.menu = UIMenu(title: language.text("언어"), options: .singleSelection, children: options)
        brandLabel.text = language.text("제주사이")
        speakerLabel.text = language.text("제주 사는 친구 · 방금")
        illustration.accessibilityLabel = language.text("귤이 올라간 제주 미니어처 일러스트")
        inputField.placeholder = language.text("자세한 여행 취향을 작성해 보세요.")
        inputField.accessibilityLabel = language.text("직접 말하기")
        sendButton.accessibilityLabel = language.text("보내기")
        mapButton.configuration?.title = language.text("지도 열기 →")
        resetButton.accessibilityLabel = language.text("대화 초기화")
        weatherEffects.accessibilityLabel = language.text("오늘의 제주 날씨 효과")
        weatherEffects.accessibilityHint = language.text("날씨 효과를 다시 보여 줍니다.")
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
            await say([ChatLine { language in
                language.format("지난번 취향\n%@\n오늘도 그대로 갈까?", themes.map(language.text).joined(separator: "\n"))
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
            let prompt = ChatLine { [weak self] language in
                guard let self else { return "" }
                if self.weather.isSample { return language.text("오늘은 뭐 하고 싶어?") }
                switch self.weather.sky {
                case .cloud where self.weather.label == "흐림":
                    return language.text("구름이 많아도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?")
                case .rain: return language.text("비 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?")
                case .snow: return language.text("눈 오는 날에도 갈 곳은 많아.\n오늘은 뭐 하고 싶어?")
                default: return language.text("오늘은 뭐 하고 싶어?")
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
                self.append(ChatLine { $0.tripSummary(dates) }, mine: true)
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

    private func submitText() {
        guard !busy, !finished, let question = currentQuestion, !pendingReplies.isEmpty,
              let text = inputField.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
        busy = true
        inputField.text = ""
        inputField.resignFirstResponder()
        let pending = pendingReplies
        clearReplies()
        append(ChatLine { _ in text }, mine: true)
        Task {
            await say(["알려줘서 고마워! 참고할게.", question])
            offer(pending, question: question)
            busy = false
        }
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
        inputField.text = ""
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
        ChatLine { [weak self] language in
            self?.greetingText(language) ?? ""
        }
    }

    private func greetingText(_ language: OnboardingLanguage) -> String {
        let name = region.name
        let topic = name + (Self.hasFinalConsonant(name) ? "은" : "는")
        let area = language == .korean ? topic : language.text(name)
        if weather.isSample {
            let status = receivedWeather ? "오늘 %@ 날씨를 확인하지 못했어." : "오늘 %@ 날씨를 확인 중이야."
            return language.format(status, area)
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
        return language.format(key, area)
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
        let text = line.text(language)
        let (row, label) = makeBubble(text: text, mine: mine, lead: lead)
        displayedLines.append((label, line))
        chatStack.addArrangedSubview(row)
        UIAccessibility.post(notification: .announcement, argument: text)
        scrollToBottom()
    }

    private func makeBubble(text: String, mine: Bool, lead: Bool) -> (row: UIView, label: UILabel) {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .systemFont(ofSize: lead ? 18 : 14, weight: lead || mine ? .heavy : .regular)
        label.textAlignment = mine ? .right : .natural
        label.textColor = mine ? .white : Look.ink
        label.translatesAutoresizingMaskIntoConstraints = false
        let bubble = UIView()
        bubble.backgroundColor = mine ? Look.blue : Look.cream
        bubble.layer.cornerRadius = 16
        bubble.layer.maskedCorners = mine ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner]
                                          : [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        bubble.layer.borderWidth = 1
        bubble.layer.borderColor = (mine ? Look.blue : Look.line).cgColor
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
            var text = AttributedString(language.text(reply.title))
            text.font = .systemFont(ofSize: 14, weight: .heavy)
            config.attributedTitle = text
            let button = UIButton(configuration: config)
            button.addAction(UIAction { [weak self] _ in Task { await self?.answer(reply) } }, for: .touchUpInside)
            repliesStack.addArrangedSubview(button)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        }
        repliesStack.isHidden = pendingReplies.isEmpty
    }

    private func clearReplies() {
        pendingReplies = []
        repliesStack.isHidden = true
        repliesStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    private func scrollToBottom() {
        view.layoutIfNeeded()
        let offset = max(0, chatScroll.contentSize.height - chatScroll.bounds.height + chatScroll.contentInset.bottom)
        chatScroll.setContentOffset(CGPoint(x: 0, y: offset), animated: true)
    }

    private func updateChips() {
        for (label, line) in displayedLines {
            let text = line.text(language)
            if label.text != text { label.text = text }
        }
        let locationPrefix = hasCurrentLocation ? "● \(language.text("현재 위치")) · " : ""
        let locationText = NSMutableAttributedString(string: "⌖ \(locationPrefix)\(language.text(region.label))")
        if hasCurrentLocation {
            let dot = (locationText.string as NSString).range(of: "●")
            locationText.addAttribute(.foregroundColor, value: UIColor.systemGreen, range: dot)
        }
        locationLabel.attributedText = locationText
        let skyLabel = language.text(weather.label)
        let sample = weather.isSample ? " · \(language.text("시연 값"))" : ""
        weatherLabel.text = "\(skyLabel) · \(weather.temperature)°C · \(language.text(weather.windText))\(sample)"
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
        configureLocation()
        if weatherTask == nil { requestWeather() }
    }

    @objc private func stopTracking() {
        tracking = false
        locator.stopUpdatingLocation()
        weatherTask?.cancel()
        weatherTask = nil
    }

    private func configureLocation() {
        guard tracking else { return }
        switch locator.authorizationStatus {
        case .notDetermined:
            locator.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            locator.startUpdatingLocation()
        default:
            locator.stopUpdatingLocation()
            useLocation(nil)
        }
    }

    private func useLocation(_ location: CLLocation?) {
        guard tracking else { return }
        let point = location.flatMap { fix in
            Self.regions.contains { distance($0, fix.coordinate) <= 40 } ? fix : nil
        }
        if let point, let latestLocation, point.distance(from: latestLocation) < 500 { return }
        if point == nil && latestLocation == nil { return }
        latestLocation = point
        hasCurrentLocation = point != nil
        let previous = region.name
        region = point.flatMap { fix in
            Self.regions.min { distance($0, fix.coordinate) < distance($1, fix.coordinate) }
        } ?? Self.regions[0]
        if previous != region.name {
            weather = Weather()
            receivedWeather = false
        }
        updateChips()
        requestWeather()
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
        guard let fix = locations.last, fix.horizontalAccuracy >= 0,
              abs(fix.timestamp.timeIntervalSinceNow) < 120 else { return }
        Task { @MainActor in
            guard self.locator.authorizationStatus == .authorizedWhenInUse ||
                  self.locator.authorizationStatus == .authorizedAlways else { return }
            self.useLocation(fix)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.useLocation(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.configureLocation() }
    }
}
