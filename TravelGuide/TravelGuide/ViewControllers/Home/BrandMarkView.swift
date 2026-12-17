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

        // 반원: 가운데에서 조금 아래, 살짝 기울임.
        let dome = CGRect(x: -w * 0.28, y: -h * 0.14, width: w * 0.56, height: h * 0.28)
        let domePath = UIBezierPath(roundedRect: dome, byRoundingCorners: [.topLeft, .topRight],
                                    cornerRadii: CGSize(width: dome.width / 2, height: dome.height))
        domePath.apply(CGAffineTransform(rotationAngle: -12 * .pi / 180))
        domePath.apply(CGAffineTransform(translationX: box.midX, y: box.midY + h * 0.08))
        Self.ink.setFill()
        domePath.fill()

        let dot = w * 0.13
        UIBezierPath(ovalIn: CGRect(x: box.maxX - w * 0.22 - dot, y: box.minY + h * 0.22, width: dot, height: dot)).fill()
    }
}
