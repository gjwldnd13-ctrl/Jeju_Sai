import UIKit

/// 첫 화면 히어로 카드 배경.
/// 시안(style.css `.hero-scene`)과 같이 파란 바탕, 중앙의 밝은 빛 번짐, 물결 무늬 동심원으로 구성한다.
final class HeroBackgroundView: UIView {
    private let sky = UIColor(red: 0x28 / 255, green: 0x3E / 255, blue: 0xC8 / 255, alpha: 1)
    private let skyLight = UIColor(red: 0x6A / 255, green: 0x83 / 255, blue: 0xFF / 255, alpha: 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        contentMode = .redraw // 크기가 바뀌면 다시 그린다.
        backgroundColor = sky
        isAccessibilityElement = false
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let space = CGColorSpaceCreateDeviceRGB()
        let size = bounds.size

        sky.setFill()
        context.fill(bounds)

        // 1) 중앙이 밝은 원형 그라데이션 (중심 51% / 38%)
        let glowCenter = CGPoint(x: size.width * 0.51, y: size.height * 0.38)
        let glowRadius = farthestCorner(from: glowCenter, in: size) * 0.76
        if let glow = CGGradient(colorsSpace: space,
                                 colors: [skyLight.cgColor, skyLight.withAlphaComponent(0).cgColor] as CFArray,
                                 locations: [0, 1]) {
            context.drawRadialGradient(glow, startCenter: glowCenter, startRadius: 0,
                                       endCenter: glowCenter, endRadius: glowRadius, options: [])
        }

        // 2) 물결 무늬 동심원 (중심 50% / 60%, 가장자리일수록 진하게)
        let ringCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.6)
        let maxRadius = farthestCorner(from: ringCenter, in: size)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setStrokeColor(UIColor.white.withAlphaComponent(0.13).cgColor)
        context.setLineWidth(1)
        var radius: CGFloat = 36.5
        while radius < maxRadius {
            context.strokeEllipse(in: CGRect(x: ringCenter.x - radius, y: ringCenter.y - radius,
                                             width: radius * 2, height: radius * 2))
            radius += 53
        }
        // 카드 중앙은 비우고 가장자리로 갈수록 보이게 마스크한다.
        let maskCenter = CGPoint(x: size.width / 2, y: size.height / 2)
        let maskRadius = farthestCorner(from: maskCenter, in: size)
        context.setBlendMode(.destinationIn)
        if let mask = CGGradient(colorsSpace: space,
                                 colors: [UIColor.clear.cgColor, UIColor.clear.cgColor,
                                          UIColor.black.cgColor, UIColor.black.cgColor] as CFArray,
                                 locations: [0, 0.24, 0.78, 1]) {
            context.drawRadialGradient(mask, startCenter: maskCenter, startRadius: 0,
                                       endCenter: maskCenter, endRadius: maskRadius,
                                       options: [.drawsAfterEndLocation])
        }
        context.endTransparencyLayer()
    }

    private func farthestCorner(from point: CGPoint, in size: CGSize) -> CGFloat {
        let dx = max(point.x, size.width - point.x)
        let dy = max(point.y, size.height - point.y)
        return hypot(dx, dy)
    }
}

/// 히어로 카드 위의 케이크 이미지. 시안처럼 살짝 기울이고 아래에 그림자를 준다.
final class HeroTokenImageView: UIImageView {
    override func awakeFromNib() {
        super.awakeFromNib()
        clipsToBounds = false // 그림자가 잘리지 않게 한다.
        layer.shadowColor = UIColor(red: 0x10 / 255, green: 0x13 / 255, blue: 0x41 / 255, alpha: 1).cgColor
        layer.shadowOpacity = 0.52
        layer.shadowOffset = CGSize(width: 0, height: 12)
        layer.shadowRadius = 8
        transform = CGAffineTransform(rotationAngle: -7 * .pi / 180)
        isAccessibilityElement = false
    }
}
