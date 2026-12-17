import UIKit

final class CourseStopRow: UIControl {}

/// 드래그 중에는 행의 이동만 보여 주고, 손을 놓으면 코스 순서를 확정한다.
final class CourseStopReorder: NSObject {
    private struct Drag {
        let rows: [CourseStopRow]
        let frames: [CGRect]
        let origin: Int
        let snapshot: UIView
        let fingerOffset: CGFloat
        var destination: Int
        var finger: CGPoint
    }

    private unowned let sheet: FlowSheetView
    private let onMove: (Int, Int) -> Void
    private var drag: Drag?
    var isDragging: Bool { drag != nil }
    private var displayLink: CADisplayLink?

    init(sheet: FlowSheetView, onMove: @escaping (Int, Int) -> Void) {
        self.sheet = sheet
        self.onMove = onMove
    }

    private static let grip = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 16)).image { context in
        for y in [0, 6, 12] {
            for x in [0, 6] {
                context.cgContext.fillEllipse(in: CGRect(x: x, y: y, width: 4, height: 4))
            }
        }
    }.withRenderingMode(.alwaysTemplate)

    func makeHandle(title: String, index: Int, tint: UIColor) -> UIImageView {
        let handle = UIImageView(image: Self.grip)
        handle.contentMode = .center
        handle.tintColor = tint
        handle.isUserInteractionEnabled = true
        handle.isAccessibilityElement = true
        handle.accessibilityLabel = "\(title) 순서 변경"
        handle.tag = index
        handle.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            handle.widthAnchor.constraint(equalToConstant: 44),
            handle.heightAnchor.constraint(equalToConstant: 44),
        ])

        let gesture = UILongPressGestureRecognizer(target: self, action: #selector(handleDrag(_:)))
        gesture.minimumPressDuration = 0
        handle.addGestureRecognizer(gesture)
        sheet.scrollView.panGestureRecognizer.require(toFail: gesture)
        return handle
    }

    @objc private func handleDrag(_ gesture: UILongPressGestureRecognizer) {
        let finger = gesture.location(in: sheet)
        switch gesture.state {
        case .began:
            if let index = gesture.view?.tag { begin(at: index, finger: finger) }
        case .changed:
            update(finger: finger)
        case .ended:
            update(finger: finger)
            finish()
        case .cancelled, .failed:
            cancel()
        default:
            break
        }
    }

    func begin(at index: Int, finger: CGPoint) {
        guard drag == nil else { return }
        let content = sheet.content!
        let rows = content.arrangedSubviews.compactMap { $0 as? CourseStopRow }
        guard rows.indices.contains(index), let snapshot = rows[index].snapshotView(afterScreenUpdates: false) else { return }
        let frames = rows.map(\.frame)
        snapshot.frame = frames[index]
        snapshot.isUserInteractionEnabled = false
        snapshot.accessibilityElementsHidden = true
        content.addSubview(snapshot)
        rows[index].alpha = 0
        let offset = content.convert(finger, from: sheet).y - frames[index].midY
        drag = Drag(rows: rows, frames: frames, origin: index, snapshot: snapshot,
                    fingerOffset: offset, destination: index, finger: finger)

        let link = CADisplayLink(target: self, selector: #selector(scrollIfNeeded(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func update(finger: CGPoint) {
        guard var current = drag else { return }
        current.finger = finger
        let y = sheet.content.convert(finger, from: sheet).y - current.fingerOffset
        current.snapshot.center.y = y
        let origin = current.origin
        let frames = current.frames
        let destination: Int
        if y < frames[origin].midY {
            destination = frames[..<origin].firstIndex(where: { y < $0.midY }) ?? origin
        } else {
            destination = frames[(origin + 1)...].lastIndex(where: { y > $0.midY }) ?? origin
        }
        let previous = current.destination
        current.destination = destination
        drag = current
        guard previous != destination else { return }

        let shift = frames[origin].height + sheet.content.spacing
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18, delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction]) {
            for (index, row) in current.rows.enumerated() {
                let offset: CGFloat
                if index > origin, index <= destination {
                    offset = -shift
                } else if index < origin, index >= destination {
                    offset = shift
                } else {
                    offset = 0
                }
                row.transform = CGAffineTransform(translationX: 0, y: offset)
            }
        }
    }

    @objc private func scrollIfNeeded(_ link: CADisplayLink) {
        guard let finger = drag?.finger else { return }
        let scroll = sheet.scrollView!
        let visible = scroll.bounds
        let y = scroll.convert(finger, from: sheet).y
        let edge: CGFloat = min(54, visible.height / 4)
        let upper = max(0, visible.minY + edge - y)
        let lower = max(0, y - (visible.maxY - edge))
        let speed = min(1, lower / max(edge, 1)) - min(1, upper / max(edge, 1))
        let minimum = -scroll.adjustedContentInset.top
        let maximum = max(minimum, scroll.contentSize.height - visible.height + scroll.adjustedContentInset.bottom)
        let offset = min(maximum, max(minimum, visible.minY + speed * 360 * link.duration))
        guard offset != visible.minY else { return }
        scroll.contentOffset.y = offset
        update(finger: finger)
    }

    func finish() {
        guard let current = drag else { return }
        cancel()
        if current.origin != current.destination { onMove(current.origin, current.destination) }
    }

    func cancel() {
        displayLink?.invalidate()
        displayLink = nil
        guard let current = drag else { return }
        drag = nil
        current.snapshot.removeFromSuperview()
        UIView.performWithoutAnimation {
            for row in current.rows {
                row.layer.removeAllAnimations()
                row.transform = .identity
                row.alpha = 1
            }
        }
    }
}
