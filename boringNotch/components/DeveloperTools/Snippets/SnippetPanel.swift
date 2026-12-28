import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let quickSnippetsEnabled = Key<Bool>("quickSnippetsEnabled", default: true)
}

@MainActor
final class SnippetPanel: NSPanel {
    static let shared = SnippetPanel()

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    private init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 450, height: 340),
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = String(localized: "Quick Snippets")
        isFloatingPanel = true
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }

    func show() {
        guard Defaults[.quickSnippetsEnabled] else { return }
        if !isVisible {
            contentView = NSHostingView(rootView: SnippetPanelView(onClose: { [weak self] in self?.close() }))
            let cursor = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) ?? NSScreen.main {
                let visible = screen.visibleFrame
                setFrameOrigin(NSPoint(
                    x: visible.midX - frame.width / 2,
                    y: max(visible.minY, screen.frame.maxY - openNotchSize.height - frame.height - 8)
                ))
            } else {
                center()
            }
        }
        makeKeyAndOrderFront(nil)
    }
}
