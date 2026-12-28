import SwiftUI

struct NotchLabelValueRow: View {
    static let sideWidth: CGFloat = 76

    let notchWidth: CGFloat
    let label: Text
    let value: Text
    var labelColor: Color = .white

    var body: some View {
        HStack(spacing: 0) {
            label
                .foregroundStyle(labelColor)
                .frame(width: Self.sideWidth)

            Color.clear.frame(width: notchWidth)
                .accessibilityHidden(true)

            value
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: Self.sideWidth)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
