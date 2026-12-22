import UIKit

// MARK: - 권역 데이터

/// 홈 화면의 권역. `overview`는 제주 전역(케이크 화면)이다.
/// case 순서가 권역 버튼 순서다(화면설계서 SC-02: 제주전역·서부·북부·동부·남부·한라산).
/// 좌표와 외곽선은 시안(jeju-region-map.html)의 값을 그대로 옮겼다. 모두 지도 이미지 기준 비율(0...1)이다.
enum JejuRegion: Int, CaseIterable {
    case overview, west, north, east, south, hallasan

    var chipTitle: String {
        switch self {
        case .overview: "제주전역"
        case .west: "서부"
        case .north: "북부"
        case .east: "동부"
        case .south: "남부"
        case .hallasan: "한라산"
        }
    }

    var areaTitle: String {
        switch self {
        case .overview: "제주 전역"
        case .west: "서부 · 애월/한림"
        case .north: "북부 · 제주시/공항"
        case .east: "동부 · 성산/구좌"
        case .south: "남부 · 서귀포/중문"
        case .hallasan: "한라산"
        }
    }

    var courseButtonTitle: String {
        self == .overview ? "제주 여행 코스 만들기" : "\(chipTitle) 여행 코스 만들기"
    }

    /// 날씨 API 연동 전까지 쓰는 샘플 기온(°C).
    var sampleTemperature: Double {
        switch self {
        case .overview: 10.4
        case .east: 11.2
        case .north: 9.3
        case .west: 10.1
        case .south: 10.8
        case .hallasan: 2.0
        }
    }

    /// 날씨 API 연동 전까지 쓰는 샘플 구름·바람 정보.
    var sampleWeather: SampleWeather {
        switch self {
        case .overview: SampleWeather(cloudCover: 45, windFrom: 320, windSpeed: 5.2, gustSpeed: 9.8)
        case .east: SampleWeather(cloudCover: 30, windFrom: 290, windSpeed: 4.6, gustSpeed: 8.1)
        case .north: SampleWeather(cloudCover: 65, windFrom: 340, windSpeed: 6.3, gustSpeed: 11.4)
        case .west: SampleWeather(cloudCover: 20, windFrom: 310, windSpeed: 7.0, gustSpeed: 12.6)
        case .south: SampleWeather(cloudCover: 80, windFrom: 10, windSpeed: 3.8, gustSpeed: 7.2)
        case .hallasan: SampleWeather(cloudCover: 74, windFrom: 300, windSpeed: 6.8, gustSpeed: 10.0)
        }
    }

    /// 지도 위에서 권역을 대표하는 지점.
    var anchor: CGPoint? {
        switch self {
        case .overview: nil
        case .east: CGPoint(x: 0.77, y: 0.42)
        case .west: CGPoint(x: 0.24, y: 0.60)
        case .south: CGPoint(x: 0.52, y: 0.69)
        case .north: CGPoint(x: 0.60, y: 0.22)
        case .hallasan: CGPoint(x: 0.50, y: 0.43)
        }
    }

    /// 카메라가 맞추는 지점. 날씨 카드가 지도 아래쪽을 가리므로 북부권은 지도를 위로 올려 남부권 핀이 카드 위에 보이게 한다.
    var cameraAnchor: CGPoint? {
        switch self {
        case .north: CGPoint(x: 0.60, y: 0.38)
        default: anchor
        }
    }

    /// 권역 외곽선(다각형).
    var outline: [CGPoint] {
        let text: String
        switch self {
        case .overview: return []
        case .east:
            text = "61 43, 66 39, 69 31, 72 24, 84 19, 89 8, 100 5, 100 65, 92 65, 84 68, 81 63, 76 61, 70 58, 65 54, 62 49"
        case .west:
            text = "0 31, 19 31, 24 33, 26 39, 29 42, 32 47, 33 52, 31 57, 30 61, 26 68, 21 71, 15 75, 11 76, 8 81, 5 85, 0 86"
        case .south:
            text = "5 85, 10 79, 14 75, 23 74, 28 71, 32 64, 36 60, 42 63, 48 59, 54 60, 60 61, 65 59, 70 57, 74 59, 78 63, 84 67, 85 68, 82 74, 76 78.5, 70 81.5, 65 83.8, 60 85.8, 55 87.2, 49 89.5, 42 92, 32 94, 20 96, 10 98, 4 96"
        case .north:
            text = "20 34, 25 24, 38 12, 47 7, 59 4, 91 4, 89 8, 84 19, 72 24, 69 31, 66 39, 61 43, 56 39, 51 38, 47 42, 43 46, 37 50, 33 52, 32 47, 29 42, 26 39, 24 33"
        case .hallasan:
            text = "33 52, 37 50, 43 46, 47 42, 51 38, 56 39, 61 43, 62 49, 65 54, 70 58, 65 59, 60 61, 54 60, 48 59, 42 63, 36 60, 32 64, 31 57"
        }
        return text.components(separatedBy: ",").compactMap { pair in
            let numbers = pair.split(separator: " ").compactMap { Double($0) }
            return numbers.count == 2 ? CGPoint(x: numbers[0] / 100, y: numbers[1] / 100) : nil
        }
    }
}

// MARK: - 하늘 배경과 해

/// 홈 화면 하늘 배경. 파란 바탕, 중앙의 밝은 빛 번짐, 가장자리로 갈수록 진한 타원 물결 무늬로 구성한다.
final class SkyBackgroundView: UIView {
    private let base = UIColor(light: UIColor(red: 0.49, green: 0.70, blue: 0.81, alpha: 1), dark: UIColor(hex: 0x14253A))
    private let glow = UIColor(light: UIColor(red: 0.71, green: 0.87, blue: 0.91, alpha: 1), dark: UIColor(hex: 0x29546A))
    /// 날씨에 따라 하늘 위에 덮는 색. 흐리거나 비가 오면 어둡게, 눈이 오면 밝게 한다.
    var weatherTone: UIColor = .clear {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        contentMode = .redraw
        backgroundColor = base
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (sky: SkyBackgroundView, _) in
            sky.setNeedsDisplay()
        }
        isAccessibilityElement = false
        isUserInteractionEnabled = false
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
        let space = CGColorSpaceCreateDeviceRGB()
        let width = bounds.width, height = bounds.height

        base.setFill()
        context.fill(bounds)

        let glowCenter = CGPoint(x: width * 0.5, y: height * 0.55)
        if let gradient = CGGradient(colorsSpace: space,
                                     colors: [glow.cgColor, glow.withAlphaComponent(0).cgColor] as CFArray,
                                     locations: [0, 1]) {
            context.drawRadialGradient(gradient, startCenter: glowCenter, startRadius: 0,
                                       endCenter: glowCenter, endRadius: hypot(width, height) * 0.5, options: [])
        }

        // 화면 중심에서 퍼지는 원형 물결 무늬
        let ratio: CGFloat = 1
        let ringCenter = CGPoint(x: width * 0.5, y: height * 0.6)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.22).cgColor)
        context.setLineWidth(1)
        var radius: CGFloat = 36.5
        while radius < hypot(width, height) {
            context.strokeEllipse(in: CGRect(x: ringCenter.x - radius, y: ringCenter.y - radius * ratio,
                                             width: radius * 2, height: radius * 2 * ratio))
            radius += 53
        }
        // 가운데는 비우고 가장자리로 갈수록 보이게 한다.
        context.setBlendMode(.destinationIn)
        context.saveGState()
        context.translateBy(x: width / 2, y: height / 2)
        context.scaleBy(x: 1, y: ratio)
        if let mask = CGGradient(colorsSpace: space,
                                 colors: [UIColor.clear.cgColor, UIColor.clear.cgColor,
                                          UIColor.black.cgColor, UIColor.black.cgColor] as CFArray,
                                 locations: [0, 0.24, 0.78, 1]) {
            context.drawRadialGradient(mask, startCenter: .zero, startRadius: 0, endCenter: .zero,
                                       endRadius: hypot(width, height) * 0.5, options: [.drawsAfterEndLocation])
        }
        context.restoreGState()
        context.endTransparencyLayer()

        weatherTone.setFill()
        context.fill(bounds)
    }
}

/// 맑은 날씨를 나타내는 해.
final class SunView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        layer.shadowColor = UIColor(red: 1, green: 0.89, blue: 0.54, alpha: 1).cgColor
        layer.shadowOpacity = 0.9
        layer.shadowRadius = 18
        layer.shadowOffset = .zero
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.addEllipse(in: bounds)
        context.clip()
        let colors = [UIColor(red: 1, green: 0.97, blue: 0.74, alpha: 1).cgColor,
                      UIColor(red: 1, green: 0.83, blue: 0.38, alpha: 1).cgColor,
                      UIColor(red: 1, green: 0.64, blue: 0.25, alpha: 1).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                        locations: [0.22, 0.67, 1]) else { return }
        let center = CGPoint(x: bounds.width * 0.36, y: bounds.height * 0.32)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                   endRadius: bounds.width * 0.8, options: [.drawsAfterEndLocation])
    }
}

// MARK: - 권역 지도

/// 선택한 권역을 위로 띄워 보여 주는 조각. 옆면(어둡게)과 윗면을 같은 지도 이미지에서 권역 모양으로 잘라 만든다.
private final class ReliefView: UIView {
    private let side = UIImageView()
    private let sideDim = UIImageView() // 옆면을 어둡게 만드는 검은 실루엣(이미지의 투명한 부분은 칠하지 않는다)
    private let face = UIImageView()
    private let outline: [CGPoint]

    init(image: UIImage?, outline: [CGPoint]) {
        self.outline = outline
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        side.image = image
        face.image = image
        sideDim.image = image?.withRenderingMode(.alwaysTemplate)
        sideDim.tintColor = .black
        sideDim.alpha = 0.5
        side.addSubview(sideDim)
        addSubview(side)
        addSubview(face)
        // 그림자는 잘라 낸 모양을 따라가도록 마스크가 없는 바깥 레이어에 준다.
        layer.shadowColor = UIColor(red: 0.07, green: 0.21, blue: 0.18, alpha: 1).cgColor
        layer.shadowOpacity = 0 // 떠오른 동안에만 보인다.
        layer.shadowOffset = CGSize(width: 0, height: 7)
        layer.shadowRadius = 3
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private var lifted = false
    private var liftHeight: CGFloat = 0
    private var liftDepth: CGFloat = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        for imageView in [side, face] {
            imageView.transform = .identity
            imageView.frame = bounds
            let mask = CAShapeLayer()
            mask.path = polygonPath(in: imageView.bounds).cgPath
            imageView.layer.mask = mask
        }
        sideDim.frame = side.bounds
        applyLift()
    }

    func polygonPath(in rect: CGRect) -> UIBezierPath {
        let path = UIBezierPath()
        for (index, point) in outline.enumerated() {
            let converted = CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
            index == 0 ? path.move(to: converted) : path.addLine(to: converted)
        }
        path.close()
        return path
    }

    func setLifted(_ lifted: Bool, height: CGFloat, depth: CGFloat, shadowDuration: CFTimeInterval? = nil) {
        // 그림자도 조각이 오르내리는 만큼 서서히 나타나고 사라지게 한다.
        let target: Float = lifted ? 0.5 : 0
        if let shadowDuration {
            let fade = CABasicAnimation(keyPath: "shadowOpacity")
            fade.fromValue = layer.presentation()?.shadowOpacity ?? layer.shadowOpacity
            fade.toValue = target
            fade.duration = shadowDuration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(fade, forKey: "shadowOpacity")
        }
        layer.shadowOpacity = target
        self.lifted = lifted
        liftHeight = height
        liftDepth = depth
        applyLift()
    }

    private func applyLift() {
        face.transform = lifted ? CGAffineTransform(translationX: 0, y: -liftHeight) : .identity
        side.transform = lifted ? CGAffineTransform(translationX: 0, y: -liftHeight + liftDepth) : .identity
    }
}

/// 지도 위의 권역 이름표. 보이는 크기보다 넓게 터치를 받는다.
private final class RegionPinButton: UIButton {
    let region: JejuRegion

    init(region: JejuRegion) {
        self.region = region
        super.init(frame: .zero)
        configurationUpdateHandler = { [weak self] button in
            guard let self else { return }
            var config = UIButton.Configuration.filled()
            let highlighted = button.isSelected
            config.baseBackgroundColor = highlighted
                ? UIColor(red: 0.91, green: 0.79, blue: 0.53, alpha: 1)
                : UIColor(red: 0.93, green: 0.91, blue: 0.74, alpha: 0.82)
            config.baseForegroundColor = UIColor(red: 0.17, green: 0.17, blue: 0.14, alpha: 1)
            config.cornerStyle = .capsule
            config.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
            config.attributedTitle = AttributedString(self.region.pinTitle, attributes: AttributeContainer([
                .font: UIFont.systemFont(ofSize: 13, weight: .bold)
            ]))
            button.configuration = config
        }
        accessibilityLabel = region.pinTitle
        sizeToFit()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -8, dy: -10).contains(point)
    }
}

/// 제주 지도 일러스트. 권역을 고르면 해당 권역으로 카메라가 이동하고 그 권역이 위로 떠오른다.
final class IslandMapView: UIView {
    var onSelectRegion: ((JejuRegion) -> Void)?
    /// 지도를 좌우로 밀었을 때. 왼쪽으로 밀면 1(다음 권역), 오른쪽으로 밀면 -1(이전 권역).
    var onSwipeRegion: ((Int) -> Void)?
    private(set) var selectedRegion: JejuRegion?

    private let content = UIView()
    private let base = UIImageView()
    private var reliefs: [JejuRegion: ReliefView] = [:]
    private var pins: [JejuRegion: RegionPinButton] = [:]
    // 손으로 움직인 카메라(끌기, 핀치). 권역을 바꾸면 처음 위치로 돌아간다.
    private var userPan = CGPoint.zero
    private var userZoom: CGFloat = 1
    private var baseOffset = CGPoint.zero
    private let maxUserZoom: CGFloat = 3
    private let panGesture = UIPanGestureRecognizer()
    /// 손가락으로 벌려 확대한 상태면 한 손가락으로 지도를 움직이고, 아니면 좌우로 밀어 권역을 바꾼다.
    private var isZoomedIn: Bool { userZoom > 1.01 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private var mapSize: CGSize { CGSize(width: bounds.width, height: bounds.width * 2 / 3) }
    private var zoom: CGFloat { bounds.width <= 600 ? 1.37 : 1.24 }
    private var reliefHeight: CGFloat { min(max(bounds.width * 0.055, 20), 38) }
    private var reliefDepth: CGFloat { min(max(bounds.width * 0.03, 10), 20) }

    private func setUp() {
        clipsToBounds = true
        isAccessibilityElement = false
        // 시안(jeju-sai-ceramic-island.html)의 클레이 아트 지도. 크기와 구도는 예전 평면 지도와 같다.
        let image = UIImage(named: "JejuIslandMap")
        base.image = image
        content.addSubview(base)
        content.alpha = 0
        addSubview(content)

        for region in JejuRegion.allCases where region != .overview {
            let relief = ReliefView(image: image, outline: region.outline)
            relief.isHidden = true
            content.addSubview(relief)
            reliefs[region] = relief

            let pin = RegionPinButton(region: region)
            pin.alpha = 0
            pin.isUserInteractionEnabled = false
            pin.addAction(UIAction { [weak self] _ in self?.onSelectRegion?(region) }, for: .touchUpInside)
            addSubview(pin)
            pins[region] = pin
        }
        // 시안처럼 이름표뿐 아니라 지도의 권역 모양을 직접 눌러도 그 권역으로 이동한다.
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(mapTapped(_:))))
        panGesture.addTarget(self, action: #selector(mapPanned(_:)))
        panGesture.maximumNumberOfTouches = 2
        panGesture.delegate = self
        addGestureRecognizer(panGesture)
        // 화면설계서 SC-02: 지도를 좌우로 밀어도 권역이 바뀐다.
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(mapSwiped(_:)))
            swipe.direction = direction
            swipe.delegate = self
            addGestureRecognizer(swipe)
        }
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(mapPinched(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)
    }

    @objc private func mapPanned(_ gesture: UIPanGestureRecognizer) {
        guard selectedRegion != nil else { return }
        let translation = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        userPan.x += translation.x
        userPan.y += translation.y
        applyCamera(for: selectedRegion)
    }

    /// 확대하지 않았을 때 한 손가락 끌기는 권역 넘기기로 쓰고, 지도 이동은 두 손가락으로 한다.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGesture { return isZoomedIn || panGesture.numberOfTouches >= 2 }
        if gestureRecognizer is UISwipeGestureRecognizer { return !isZoomedIn }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    @objc private func mapSwiped(_ gesture: UISwipeGestureRecognizer) {
        onSwipeRegion?(gesture.direction == .left ? 1 : -1)
    }

    @objc private func mapPinched(_ gesture: UIPinchGestureRecognizer) {
        guard selectedRegion != nil else { return }
        let next = min(max(userZoom * gesture.scale, 1), maxUserZoom)
        let factor = next / userZoom
        gesture.scale = 1
        // 손가락 사이 지점이 제자리에 머물도록 이동량을 보정한다.
        let location = gesture.location(in: self)
        let focus = CGPoint(x: location.x - bounds.midX, y: location.y - bounds.midY)
        let current = CGPoint(x: baseOffset.x * userZoom + userPan.x, y: baseOffset.y * userZoom + userPan.y)
        userPan.x = focus.x + (current.x - focus.x) * factor - baseOffset.x * next
        userPan.y = focus.y + (current.y - focus.y) * factor - baseOffset.y * next
        userZoom = next
        applyCamera(for: selectedRegion)
    }

    @objc private func mapTapped(_ gesture: UITapGestureRecognizer) {
        guard selectedRegion != nil, mapSize.width > 0 else { return }
        let point = content.convert(gesture.location(in: self), from: self)
        let size = mapSize
        // 한라산은 다른 권역 안쪽에 있으므로 먼저 검사한다.
        let order = [JejuRegion.hallasan] + JejuRegion.allCases.filter { $0 != .hallasan && $0 != .overview }
        for region in order {
            // 떠 있는 권역은 위로 올라가 있으므로 그만큼 아래 지점을 기준으로 검사한다.
            var test = point
            if region == selectedRegion { test.y += reliefHeight }
            let path = reliefs[region]?.polygonPath(in: CGRect(origin: .zero, size: size))
            if path?.contains(test) == true {
                if region != selectedRegion { onSelectRegion?(region) }
                return
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = mapSize
        content.transform = .identity
        content.bounds = CGRect(origin: .zero, size: size)
        content.center = CGPoint(x: bounds.midX, y: bounds.midY)
        base.frame = content.bounds
        for relief in reliefs.values { relief.frame = content.bounds }
        updateBaseMask()
        applyCamera(for: selectedRegion)
    }

    /// 선택한 권역이 있으면 그 부분을 도려내 위로 뜬 조각과 겹치지 않게 한다.
    private func updateBaseMask() {
        guard let region = selectedRegion else {
            base.layer.mask = nil
            return
        }
        let path = UIBezierPath(rect: base.bounds)
        if let relief = reliefs[region] { path.append(relief.polygonPath(in: base.bounds)) }
        let mask = CAShapeLayer()
        mask.path = path.cgPath
        mask.fillRule = .evenOdd
        base.layer.mask = mask
    }

    /// 권역의 대표 지점이 화면 중앙에 오도록 카메라를 옮긴다.
    private func applyCamera(for region: JejuRegion?) {
        let size = mapSize
        guard let anchor = region?.cameraAnchor else {
            content.transform = .identity
            userPan = .zero
            userZoom = 1
            placePins(zoom: 1, offset: .zero, size: size, selected: nil)
            return
        }
        baseOffset = CGPoint(x: (0.5 - anchor.x) * size.width * zoom, y: (0.5 - anchor.y) * size.height * zoom)
        // 지도 밖으로 너무 벗어나지 않도록 이동 범위를 제한한다.
        let total = zoom * userZoom
        userPan.x = min(max(userPan.x, -size.width * total / 2), size.width * total / 2)
        userPan.y = min(max(userPan.y, -size.height * total / 2), size.height * total / 2)
        let offset = CGPoint(x: baseOffset.x * userZoom + userPan.x, y: baseOffset.y * userZoom + userPan.y)
        content.transform = CGAffineTransform(translationX: offset.x, y: offset.y).scaledBy(x: total, y: total)
        placePins(zoom: total, offset: offset, size: size, selected: region)
    }

    private func placePins(zoom: CGFloat, offset: CGPoint, size: CGSize, selected: JejuRegion?) {
        for (region, pin) in pins {
            guard let anchor = region.anchor else { continue }
            var center = CGPoint(x: bounds.midX + (anchor.x - 0.5) * size.width * zoom + offset.x,
                                 y: bounds.midY + (anchor.y - 0.5) * size.height * zoom + offset.y)
            if region == selected { center.y -= reliefHeight }
            pin.center = center
            pin.isSelected = region == selected
        }
    }

    /// `nil`이면 지도를 숨긴다(제주 전역).
    func setRegion(_ region: JejuRegion?, animated: Bool) {
        let previous = selectedRegion
        guard previous != region else { return }
        selectedRegion = region
        userPan = .zero
        userZoom = 1
        updateBaseMask()

        if previous == nil, let region {
            // 처음 나타날 때는 카메라를 먼저 맞춰 두고 올라오는 모습만 보여 준다.
            applyCamera(for: region)
            reliefs[region]?.setLifted(false, height: reliefHeight, depth: reliefDepth)
        }
        if let region, let relief = reliefs[region] {
            relief.isHidden = false
            content.bringSubviewToFront(relief) // 새로 떠오르는 권역이 이웃 권역에 가려지지 않게 맨 위로 올린다.
        }

        let height = reliefHeight, depth = reliefDepth
        let fade: CFTimeInterval? = (animated && !UIAccessibility.isReduceMotionEnabled) ? 0.5 : nil
        let changes = { [self] in
            if previous != nil { applyCamera(for: region) }
            if let region { reliefs[region]?.setLifted(true, height: height, depth: depth, shadowDuration: fade) }
            if let previous, previous != region { reliefs[previous]?.setLifted(false, height: height, depth: depth, shadowDuration: fade) }
            content.alpha = region == nil ? 0 : 1
            for pin in pins.values { pin.alpha = region == nil ? 0 : 1 }
        }
        let finish = { [self] in
            for (key, relief) in reliefs where key != selectedRegion { relief.isHidden = true }
            for pin in pins.values { pin.isUserInteractionEnabled = selectedRegion != nil }
        }

        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction], animations: changes) { _ in finish() }
        } else {
            changes()
            finish()
        }
    }
}

extension IslandMapView: UIGestureRecognizerDelegate {
    /// 끌기와 핀치를 함께 쓸 수 있게 한다.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}

// MARK: - 권역 칩

final class RegionChipCell: UICollectionViewCell {
    @IBOutlet private weak var titleLabel: UILabel!

    override var isSelected: Bool { didSet { updateAppearance() } }
    override var isHighlighted: Bool { didSet { updateAppearance() } }

    func configure(title: String) {
        titleLabel.text = title
        updateAppearance()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        updateAppearance()
    }

    private func updateAppearance() {
        let content = contentView
        content.layer.cornerRadius = 22
        content.layer.borderWidth = 1.5
        if isSelected {
            content.backgroundColor = UIColor(red: 0.78, green: 0.38, blue: 0.17, alpha: 1)
            content.layer.borderColor = UIColor(red: 0.55, green: 0.24, blue: 0.10, alpha: 1).cgColor
        } else {
            content.backgroundColor = UIColor(light: UIColor(red: 0.93, green: 0.95, blue: 0.94, alpha: 0.92), dark: UIColor(hex: 0x273C4B))
            content.layer.borderColor = UIColor(red: 0.74, green: 0.82, blue: 0.80, alpha: 1).cgColor
        }
        content.alpha = isHighlighted ? 0.7 : 1
        titleLabel?.textColor = isSelected ? .white : PagePalette.adaptive.ink
        titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        accessibilityTraits = isSelected ? [.button, .selected] : .button
    }
}


/// 구름과 바람 값. 예시 값과 날씨 API에서 받은 값 모두 이 모양으로 카드에 넘긴다. windFrom은 바람이 불어오는 방위(도, 북쪽 0°, 시계 방향).
struct SampleWeather {
    let cloudCover: Int
    let windFrom: Int
    let windSpeed: Double
    let gustSpeed: Double

    var cloudDescription: String {
        switch cloudCover {
        case ..<20: "맑음"
        case ..<50: "구름 조금"
        case ..<80: "구름 많음"
        default: "흐림"
        }
    }

    var windDirectionName: String {
        let names = ["북", "북동", "동", "남동", "남", "남서", "서", "북서"]
        return names[Int((Double(windFrom) / 45).rounded()) % 8] + "풍"
    }

    /// 바람이 불어가는 쪽을 가리키는 화살표.
    var blowArrow: String {
        let arrows = ["↓", "↙", "←", "↖", "↑", "↗", "→", "↘"]
        return arrows[Int((Double(windFrom) / 45).rounded()) % 8]
    }

    var gustLevel: String {
        switch gustSpeed {
        case ..<5: "약함"
        case ..<9: "보통"
        case ..<14: "강함"
        default: "매우 강함"
        }
    }
}
