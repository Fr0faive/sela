import SwiftUI

struct FocusTimerControls: View {
    @ObservedObject private var timer = FocusTimer.shared

    var body: some View {
        if let session = timer.session {
            HStack(spacing: 20) {
                FocusTimerCountdown(session: session, expanded: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                Button {
                    timer.stop()
                } label: {
                    Label("Stop", systemImage: "stop.circle")
                        .padding(.horizontal, 14)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel("Stop focus timer")
            }
            .padding(.trailing, 12)
        } else {
            Button {
                timer.startFromSettings()
            } label: {
                Label("Start Focus", systemImage: "timer")
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }
}

struct FocusTimerCountdown: View {
    let session: FocusTimer.Session
    var expanded = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let seconds = session.remainingSeconds()
            let minutes = seconds / 60
            let remainder = seconds % 60
            let layout = expanded ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 5))
            layout {
                Text(session.phase == .focus ? LocalizedStringKey("Focus") : LocalizedStringKey("Break"))
                    .foregroundStyle(session.phase == .focus ? Color.secondary : Color.orange)
                Text(verbatim: "\(minutes):\(String(format: "%02d", remainder))")
                    .font(expanded ? .system(size: 34, weight: .semibold, design: .rounded) : .caption.weight(.semibold))
                    .monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }
}
