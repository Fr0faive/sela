import AppKit
import SwiftUI

@MainActor
final class PrayerBreakOverlay: ObservableObject {
    static let shared = PrayerBreakOverlay()

    @Published private(set) var session: PrayerBreakSession?

    private var panels: [NSNumber: PrayerBreakPanel] = [:]
    private var expiryTask: Task<Void, Never>?
    private var previousApp: NSRunningApplication?
    private var sleeping = false
    private var locked = false

    private init() {}

    func preview() {
        guard session == nil else { return }
        start(.init(kind: .preview, minutes: PrayerBreakSession.defaultMinutes, now: .now))
    }

    func begin(prayer: PrayerTime, minutes: Int) {
        if case .prayer = session?.kind { return }
        start(.init(kind: .prayer(prayer), minutes: minutes, now: .now))
    }

    func endScheduledBreak() {
        if case .prayer = session?.kind { end() }
    }

    func setSleeping(_ sleeping: Bool) {
        self.sleeping = sleeping
        updateVisibility()
    }

    func setLocked(_ locked: Bool) {
        self.locked = locked
        updateVisibility()
    }

    func updateVisibility() {
        guard let session else { return }
        guard session.deadline > .now else {
            end()
            return
        }
        if sleeping || locked {
            closePanels()
        } else {
            showPanels()
        }
    }

    fileprivate func toggleSkipConfirmation() {
        session?.toggleSkipConfirmation()
    }

    fileprivate func confirmSkip() {
        guard session?.isConfirmingSkip == true else { return }
        end()
    }

    private func start(_ session: PrayerBreakSession) {
        self.session = session
        expiryTask?.cancel()
        expiryTask = Task { [weak self] in
            do {
                try await ContinuousClock().sleep(until: session.deadline)
                try Task.checkCancellation()
                self?.end()
            } catch {}
        }
        updateVisibility()
    }

    private func end() {
        expiryTask?.cancel()
        expiryTask = nil
        session = nil
        closePanels()
        if NSApp.isActive, !sleeping, !locked, let previousApp, !previousApp.isTerminated {
            previousApp.activate()
        }
        previousApp = nil
    }

    private func closePanels() {
        for panel in panels.values { panel.close() }
        panels.removeAll()
    }

    private func showPanels() {
        var disconnectedPanels = panels
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            if let panel = panels[id] {
                disconnectedPanels.removeValue(forKey: id)
                panel.setFrame(screen.frame, display: true)
            } else {
                let panel = PrayerBreakPanel(frame: screen.frame)
                panel.contentView = NSHostingView(rootView: PrayerBreakView(overlay: self))
                panel.setFrame(screen.frame, display: true)
                panels[id] = panel
                panel.orderFrontRegardless()
            }
        }
        for (id, panel) in disconnectedPanels {
            panel.close()
            panels.removeValue(forKey: id)
        }

        guard !panels.values.contains(where: \.isKeyWindow),
              let panel = panels.values.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? panels.values.first else { return }
        if let foreground = NSWorkspace.shared.frontmostApplication,
           foreground != NSRunningApplication.current {
            previousApp = foreground
        }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }
}

private final class PrayerBreakPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        isMovable = false
        hasShadow = false
        backgroundColor = .black
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .stationary, .ignoresCycle]
        title = String(localized: "Prayer Break")
    }
}

private struct PrayerBreakView: View {
    @ObservedObject var overlay: PrayerBreakOverlay
    @AccessibilityFocusState private var confirmationFocused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session = overlay.session {
                VStack(spacing: 20) {
                    switch session.kind {
                    case .preview:
                        Text("Preview").foregroundStyle(.secondary)
                    case .prayer(let time):
                        Text(verbatim: time.title).foregroundStyle(.secondary)
                    }
                    Text("Prayer Break")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                        let seconds = session.remainingSeconds(at: .now)
                        Text(verbatim: String(format: "%02d:%02d", seconds / 60, seconds % 60))
                            .font(.system(size: 76, weight: .light, design: .rounded).monospacedDigit())
                            .accessibilityLabel(Text("Time remaining"))
                            .accessibilityValue(Text(verbatim: Duration.seconds(seconds)
                                .formatted(.units(allowed: [.minutes, .seconds], width: .wide))))
                    }
                    if session.isConfirmingSkip {
                        Text("Have you prayed?")
                            .font(.title2)
                            .accessibilityFocused($confirmationFocused)
                            .onAppear { confirmationFocused = true }
                        HStack(spacing: 16) {
                            Button("Keep Break", action: overlay.toggleSkipConfirmation)
                                .keyboardShortcut(.defaultAction)
                            Button("End Break", action: overlay.confirmSkip)
                        }
                    } else {
                        Button("Skip Break", action: overlay.toggleSkipConfirmation)
                    }
                }
                .padding(32)
                .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(.dark)
        .onExitCommand(perform: overlay.toggleSkipConfirmation)
    }
}
