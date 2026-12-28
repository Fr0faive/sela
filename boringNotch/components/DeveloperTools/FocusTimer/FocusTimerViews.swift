import SwiftUI

struct FocusTimerControls: View {
    @ObservedObject private var timer = FocusTimer.shared

    var body: some View {
        if let session = timer.session {
            FocusTimerCountdown(session: session)
            Button {
                timer.stop()
            } label: {
                Image(systemName: "stop.circle")
            }
            .buttonStyle(.borderless)
            .help("Stop focus timer")
            .accessibilityLabel("Stop focus timer")
        } else {
            Button {
                timer.startFromSettings()
            } label: {
                Label("Start Focus", systemImage: "timer")
            }
            .buttonStyle(.borderless)
        }
    }
}

struct FocusTimerCountdown: View {
    let session: FocusTimer.Session

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = session.remainingSeconds()
            let minutes = seconds / 60
            let remainder = seconds % 60
            HStack(spacing: 5) {
                Text(session.phase == .focus ? LocalizedStringKey("Focus") : LocalizedStringKey("Break"))
                    .foregroundStyle(session.phase == .focus ? Color.secondary : Color.orange)
                Text(verbatim: "\(minutes):\(String(format: "%02d", remainder))")
                    .monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }
}
