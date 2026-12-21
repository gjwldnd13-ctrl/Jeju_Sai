import UIKit

/// 제주사이 로고 그림(화면설계서의 주황 타일). 스토리보드에서 뷰의 클래스로 지정해 쓴다. (담당: B)
final class BrandMarkView: UIView {
    private static let orange = UIColor(red: 1.0, green: 0.671, blue: 0.431, alpha: 1)
    private static let ink = UIColor(red: 0.110, green: 0.102, blue: 0.141, alpha: 1)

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
        isOpaque = false
        contentMode = .redraw
        isAccessibilityElement = false
        transform = CGAffineTransform(rotationAngle: -8 * .pi / 180)
    }

    override func draw(_ rect: CGRect) {
        let box = bounds.insetBy(dx: 0.5, dy: 0.5)
        let w = box.width, h = box.height
        let big = w * 0.38, small = w * 0.16
        let tile = UIBezierPath()
        tile.move(to: CGPoint(x: box.minX + big, y: box.minY))
        tile.addLine(to: CGPoint(x: box.maxX - big, y: box.minY))
        tile.addQuadCurve(to: CGPoint(x: box.maxX, y: box.minY + big), controlPoint: CGPoint(x: box.maxX, y: box.minY))
        tile.addLine(to: CGPoint(x: box.maxX, y: box.maxY - small))
        tile.addQuadCurve(to: CGPoint(x: box.maxX - small, y: box.maxY), controlPoint: CGPoint(x: box.maxX, y: box.maxY))
        tile.addLine(to: CGPoint(x: box.minX + big, y: box.maxY))
        tile.addQuadCurve(to: CGPoint(x: box.minX, y: box.maxY - big), controlPoint: CGPoint(x: box.minX, y: box.maxY))
        tile.addLine(to: CGPoint(x: box.minX, y: box.minY + big))
        tile.addQuadCurve(to: CGPoint(x: box.minX + big, y: box.minY), controlPoint: CGPoint(x: box.minX, y: box.minY))
        tile.close()
        Self.orange.setFill()
        tile.fill()
        Self.ink.setStroke()
        tile.lineWidth = 1
        tile.stroke()

        // 기존 크기와 기울기는 유지하고, 완만한 능선과 얕은 분화구만 표현한다.
        let dome = CGRect(x: -w * 0.28, y: -h * 0.14, width: w * 0.56, height: h * 0.28)
        let domePath = UIBezierPath()
        domePath.move(to: CGPoint(x: 0.01, y: 0.92))
        domePath.addCurve(to: CGPoint(x: 0.28, y: 0.34),
                          controlPoint1: CGPoint(x: 0.04, y: 0.77), controlPoint2: CGPoint(x: 0.18, y: 0.67))
        domePath.addCurve(to: CGPoint(x: 0.40, y: 0.08),
                          controlPoint1: CGPoint(x: 0.34, y: 0.18), controlPoint2: CGPoint(x: 0.35, y: 0.03))
        domePath.addCurve(to: CGPoint(x: 0.50, y: 0.14),
                          controlPoint1: CGPoint(x: 0.44, y: 0.09), controlPoint2: CGPoint(x: 0.45, y: 0.14))
        domePath.addCurve(to: CGPoint(x: 0.60, y: 0.08),
                          controlPoint1: CGPoint(x: 0.55, y: 0.14), controlPoint2: CGPoint(x: 0.57, y: 0.07))
        domePath.addCurve(to: CGPoint(x: 0.73, y: 0.34),
                          controlPoint1: CGPoint(x: 0.66, y: 0.06), controlPoint2: CGPoint(x: 0.69, y: 0.20))
        domePath.addCurve(to: CGPoint(x: 0.99, y: 0.92),
                          controlPoint1: CGPoint(x: 0.83, y: 0.67), controlPoint2: CGPoint(x: 0.96, y: 0.77))
        domePath.addQuadCurve(to: CGPoint(x: 0.97, y: 0.97), controlPoint: CGPoint(x: 1, y: 0.97))
        domePath.addCurve(to: CGPoint(x: 0.03, y: 0.97),
                          controlPoint1: CGPoint(x: 0.75, y: 1.01), controlPoint2: CGPoint(x: 0.25, y: 1.01))
        domePath.addQuadCurve(to: CGPoint(x: 0.01, y: 0.92), controlPoint: CGPoint(x: 0, y: 0.97))
        domePath.close()
        domePath.apply(CGAffineTransform(scaleX: dome.width, y: dome.height))
        domePath.apply(CGAffineTransform(translationX: dome.minX, y: dome.minY))
        domePath.apply(CGAffineTransform(rotationAngle: -12 * .pi / 180))
        domePath.apply(CGAffineTransform(translationX: box.midX, y: box.midY + h * 0.08))
        Self.ink.setFill()
        domePath.fill()

        let dot = w * 0.13
        UIBezierPath(ovalIn: CGRect(x: box.maxX - w * 0.22 - dot, y: box.minY + h * 0.22, width: dot, height: dot)).fill()
    }
}
