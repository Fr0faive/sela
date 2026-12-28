import AppKit
import SwiftUI

struct ExpandedNotchBackground: View {
    let expanded: Bool
    let headerHeight: CGFloat
    let shape: NotchShape
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geometry in
            if expanded {
                let height = max(geometry.size.height, 1)
                let headerEnd = min(headerHeight / height, 1)
                let fadeEnd = min((headerHeight + 80) / height, 1)

                material
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: headerEnd),
                                .init(color: .black.opacity(0.2), location: fadeEnd),
                                .init(color: .black.opacity(0.12), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
            } else {
                Color.black
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var material: some View {
        if reduceTransparency {
            Color(white: 0.12)
        } else if #available(macOS 26.0, *) {
            Color.clear
                .glassEffect(.regular, in: Rectangle())
        } else {
            BackdropBlur()
                .overlay(Color.black.opacity(0.18))
        }
    }
}

private struct BackdropBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
