import UIKit

/// 하늘은 섬 뒤에, 강수와 바람은 섬과 정보 표시 사이에 그린다.
final class OnboardingWeatherView: UIControl {
    enum Sky {
        case clear, cloud, fog, rain, snow

        var colors: (UInt32, UInt32) {
            switch self {
            case .clear: (0xB8E2F2, 0x58A9C6)
            case .cloud: (0xBCCEDD, 0x728BA5)
            case .fog: (0xDDE5E9, 0x8BA5B2)
            case .rain: (0x708AAB, 0x314D6C)
            case .snow: (0xC7DBF2, 0x7898B9)
            }
        }
    }

    override class var layerClass: AnyClass { CAGradientLayer.self }

    @IBOutlet private weak var foreground: UIView!
    private let scenery = CALayer()
    private let particles = CALayer()
    private var sky: Sky = .clear
    private var windy = false
    private var drawnSize = CGSize.zero

    override func awakeFromNib() {
        super.awakeFromNib()
        layer.addSublayer(scenery)
        isAccessibilityElement = true
        accessibilityLabel = "오늘의 제주 날씨 효과"
        accessibilityHint = "두 번 탭하면 날씨 효과를 다시 보여 줍니다."
        accessibilityTraits = .button
        addTarget(self, action: #selector(replay), for: .touchUpInside)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }

    func apply(_ sky: Sky, windy: Bool, label: String) {
        accessibilityValue = label
        guard self.sky != sky || self.windy != windy else { return }
        self.sky = sky
        self.windy = windy
        refresh()
    }

    @objc private func refresh() {
        drawnSize = .zero
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != drawnSize, !bounds.isEmpty else { return }
        drawnSize = bounds.size
        let gradient = layer as! CAGradientLayer
        gradient.colors = [UIColor(hex: sky.colors.0).cgColor, UIColor(hex: sky.colors.1).cgColor]
        gradient.startPoint = CGPoint(x: 0.45, y: 0)
        gradient.endPoint = CGPoint(x: 0.55, y: 1)
        scenery.frame = bounds
        scenery.sublayers = nil

        if particles.superlayer == nil { foreground.layer.addSublayer(particles) }
        particles.frame = bounds
        particles.sublayers = nil

        switch sky {
        case .clear: drawSun()
        case .cloud: drawClouds(alpha: 0.8)
        case .fog: drawMist()
        case .rain, .snow:
            drawClouds(alpha: sky == .rain ? 0.36 : 0.64)
            drawPrecipitation(snow: sky == .snow)
        }
        if windy { drawLeaves() }
    }

    private func drawSun() {
        let center = CGPoint(x: bounds.width * 0.20, y: bounds.height * 0.36)
        let glow = CAGradientLayer()
        glow.type = .radial
        glow.frame = CGRect(x: center.x - 62, y: center.y - 62, width: 124, height: 124)
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.colors = [UIColor(hex: 0xFFF8CA, alpha: 0.95).cgColor, UIColor(hex: 0xFFE0A0, alpha: 0).cgColor]
        scenery.addSublayer(glow)
        drift(glow, key: "opacity", from: 0.60, to: 1, duration: 2.8)
        shape(UIBezierPath(ovalIn: CGRect(x: center.x - 24, y: center.y - 24, width: 48, height: 48)),
              fill: UIColor(hex: 0xFFF1AE))
    }

    private func drawClouds(alpha: CGFloat) {
        for (index, center) in [CGPoint(x: 0.16, y: 0.31), CGPoint(x: 0.82, y: 0.42), CGPoint(x: 0.55, y: 0.16)].enumerated() {
            let x = center.x * bounds.width
            let y = center.y * bounds.height
            let cloud = UIBezierPath(roundedRect: CGRect(x: x - 39, y: y, width: 78, height: 18), cornerRadius: 9)
            cloud.append(UIBezierPath(ovalIn: CGRect(x: x - 23, y: y - 16, width: 29, height: 28)))
            cloud.append(UIBezierPath(ovalIn: CGRect(x: x - 5, y: y - 12, width: 25, height: 25)))
            let layer = shape(cloud, fill: UIColor.white.withAlphaComponent(alpha * (index == 2 ? 0.6 : 1)))
            drift(layer, key: "transform.translation.x", from: -12, to: 15, duration: Double(4 + index))
        }
    }

    private func drawPrecipitation(snow: Bool) {
        let tilt: CGFloat = windy ? 0.38 : 0.12
        let shift = bounds.height * tilt
        for index in 0..<(snow ? 42 : 54) {
            let depth = CGFloat((index * 7) % 13) / 12
            let width = snow ? 2.5 + depth * 4 : 1.3 + depth * 1.5
            let height = snow ? width : 9 + depth * 13
            let drop = CAShapeLayer()
            drop.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            if snow {
                drop.path = UIBezierPath(ovalIn: drop.bounds).cgPath
            } else {
                let tail = UIBezierPath()
                tail.move(to: CGPoint(x: width / 2, y: 0))
                tail.addQuadCurve(to: CGPoint(x: width / 2, y: height), controlPoint: CGPoint(x: width * 1.55, y: height))
                tail.addQuadCurve(to: CGPoint(x: width / 2, y: 0), controlPoint: CGPoint(x: -width * 0.55, y: height))
                drop.path = tail.cgPath
                drop.setAffineTransform(CGAffineTransform(rotationAngle: -atan(tilt)))
            }
            drop.fillColor = (snow ? UIColor.white : UIColor(hex: 0xDAF5FF)).cgColor
            drop.opacity = Float(0.5 + depth * 0.48)
            let x = (bounds.width + shift) * CGFloat((index * 37 + 3) % 101) / 101 - shift
            let path = UIBezierPath()
            path.move(to: CGPoint(x: x, y: -height))
            let end = CGPoint(x: x + shift, y: bounds.height + height)
            if snow {
                path.addCurve(to: end, controlPoint1: CGPoint(x: x + shift * 0.3 + 48, y: bounds.height * 0.32),
                              controlPoint2: CGPoint(x: x + shift * 0.7 - 48, y: bounds.height * 0.68))
            } else {
                path.addLine(to: end)
            }
            let phase = CGFloat((index * 53 + 8) % 103) / 103
            drop.position = CGPoint(x: x + phase * shift, y: phase * bounds.height)
            animate(drop, along: path, duration: snow ? 6 - Double(depth) * 2.5 : 1.15 - Double(depth) * 0.55, phase: phase)
        }
    }

    private func drawLeaves() {
        let outline = UIBezierPath()
        outline.move(to: CGPoint(x: 0, y: 5))
        outline.addQuadCurve(to: CGPoint(x: 18, y: 3), controlPoint: CGPoint(x: 6, y: -5))
        outline.addQuadCurve(to: CGPoint(x: 0, y: 5), controlPoint: CGPoint(x: 12, y: 14))
        let vein = UIBezierPath()
        vein.move(to: CGPoint(x: 1, y: 5))
        vein.addQuadCurve(to: CGPoint(x: 14, y: 3), controlPoint: CGPoint(x: 7, y: 3))
        for (index, level) in [0.21, 0.52, 0.8, 0.34, 0.68, 0.44].enumerated() {
            let leaf = CAShapeLayer()
            leaf.bounds = CGRect(x: 0, y: 0, width: 18, height: 10)
            leaf.path = outline.cgPath
            leaf.fillColor = UIColor(hex: [0xC6E97B, 0xFFCF69, 0x8ACC63][index % 3]).cgColor
            let rib = CAShapeLayer()
            rib.path = vein.cgPath
            rib.strokeColor = UIColor(hex: 0x54722C, alpha: 0.72).cgColor
            rib.fillColor = nil
            leaf.addSublayer(rib)
            let phase = CGFloat((index * 37 + 11) % 100) / 100
            let y = bounds.height * level
            leaf.position = CGPoint(x: bounds.width * phase, y: y)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: -22, y: y))
            path.addCurve(to: CGPoint(x: bounds.width + 22, y: y - 16),
                          controlPoint1: CGPoint(x: bounds.width * 0.42, y: y - 90),
                          controlPoint2: CGPoint(x: bounds.width * 0.58, y: y + 78))
            animate(leaf, along: path, duration: 2.4 + Double(index) * 0.32, phase: phase)
            drift(leaf, key: "transform.rotation.z", from: -0.6, to: 0.65, duration: 0.45 + Double(index) * 0.09)
        }
    }

    private func animate(_ item: CALayer, along path: UIBezierPath, duration: Double, phase: CGFloat) {
        particles.addSublayer(item)
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let motion = CAKeyframeAnimation(keyPath: "position")
        motion.path = path.cgPath
        motion.calculationMode = .paced
        motion.duration = duration
        motion.timeOffset = Double(phase) * duration
        motion.repeatCount = .infinity
        item.add(motion, forKey: "travel")
    }

    private func drawMist() {
        for level in [0.38, 0.71] {
            let mist = CAGradientLayer()
            mist.frame = CGRect(x: -50, y: bounds.height * level - 52, width: bounds.width + 100, height: 104)
            let white = UIColor.white
            mist.colors = [white.withAlphaComponent(0).cgColor, white.withAlphaComponent(0.5).cgColor, white.withAlphaComponent(0).cgColor]
            particles.addSublayer(mist)
            drift(mist, key: "transform.translation.y", from: -12, to: 12, duration: 5)
        }
    }

    @discardableResult
    private func shape(_ path: UIBezierPath, fill: UIColor? = nil, stroke: UIColor? = nil, width: CGFloat = 1) -> CAShapeLayer {
        let shape = CAShapeLayer()
        shape.path = path.cgPath
        shape.fillColor = fill?.cgColor
        shape.strokeColor = stroke?.cgColor
        shape.lineWidth = width
        shape.lineCap = .round
        scenery.addSublayer(shape)
        return shape
    }

    private func drift(_ layer: CALayer, key: String, from: CGFloat, to: CGFloat, duration: TimeInterval,
                       bounces: Bool = true) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let movement = CABasicAnimation(keyPath: key)
        movement.fromValue = from
        movement.toValue = to
        movement.duration = duration
        movement.autoreverses = bounces
        movement.repeatCount = .infinity
        layer.add(movement, forKey: key)
    }

    @objc private func replay() {
        refresh()
        layoutIfNeeded()
        let flash = CABasicAnimation(keyPath: "opacity")
        flash.fromValue = 0.42
        flash.toValue = 1
        flash.duration = 0.45
        scenery.add(flash, forKey: "weatherReplay")
        particles.add(flash, forKey: "weatherReplay")
    }
}
