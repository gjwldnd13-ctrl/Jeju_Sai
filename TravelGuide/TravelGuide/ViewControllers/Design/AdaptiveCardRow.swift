import UIKit

/// 카드 두 장을 한 묶음으로 유지해 회전하거나 창 크기가 바뀌어도 검색과 이미지 상태를 보존한다.
final class AdaptiveCardRow: UIStackView {
    static func rows(_ cards: [UIView]) -> [UIView] {
        if cards.count <= 1 { return cards }
        return stride(from: 0, to: cards.count, by: 2).map { index in
            let row = AdaptiveCardRow()
            row.spacing = 16
            row.axis = .vertical
            row.addArrangedSubview(cards[index])
            row.addArrangedSubview(index + 1 < cards.count ? cards[index + 1] : UIView())
            row.hasSpacer = index + 1 == cards.count
            if row.hasSpacer { row.arrangedSubviews.last?.isHidden = true }
            return row
        }
    }

    private var hasSpacer = false

    override func layoutSubviews() {
        let wide = bounds.width >= 690
        if wide != (axis == .horizontal) {
            axis = wide ? .horizontal : .vertical
            distribution = wide ? .fillEqually : .fill
            if hasSpacer { arrangedSubviews.last?.isHidden = !wide }
        }
        super.layoutSubviews()
    }
}
