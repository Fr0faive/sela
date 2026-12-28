import Defaults
import SwiftUI

struct FocusTimerControls: View {
    @ObservedObject private var timer = FocusTimer.shared
    @Default(.focusMinutes) private var focusMinutes
    @Default(.restMinutes) private var restMinutes
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var readoutSession: FocusTimer.Session?
    @State private var isReadoutSplit = false

    var body: some View {
        let layout = isReadoutSplit ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 6))

        layout {
            ZStack {
                if let session = readoutSession {
                    countdown(for: session)
                } else {
                    durationControls
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity)

            actionButton
                .frame(minWidth: 0, maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: timer.session?.deadline, initial: true) { oldDeadline, newDeadline in
            updateReadout(animated: oldDeadline != newDeadline && !reduceMotion)
        }
    }

    private func updateReadout(animated: Bool) {
        let movement = animated ? Animation.easeInOut(duration: 0.45) : nil

        if let session = timer.session {
            withAnimation(movement) {
                readoutSession = session
                isReadoutSplit = true
            }
        } else {
            let endingDeadline = readoutSession?.deadline
            withAnimation(movement) {
                isReadoutSplit = false
            } completion: {
                guard timer.session == nil, readoutSession?.deadline == endingDeadline else { return }
                withAnimation(animated ? .easeInOut(duration: 0.15) : nil) {
                    readoutSession = nil
                }
            }
        }
    }

    private func countdown(for session: FocusTimer.Session) -> some View {
        VStack(spacing: 0) {
            Text(session.phase.label)
                .font(.headline)
                .foregroundStyle(session.phase == .focus ? Color.white : Color.orange)
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(verbatim: focusTimerTime(session.remainingSeconds()))
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var durationControls: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Stepper("Focus: \(focusMinutes) min", value: $focusMinutes, in: FocusTimer.focusMinuteRange)
            Stepper("Break: \(restMinutes) min", value: $restMinutes, in: FocusTimer.restMinuteRange)
        }
        .font(.headline)
        .monospacedDigit()
        .fixedSize()
    }

    private var actionButton: some View {
        let showsStop = readoutSession != nil

        return Button {
            if showsStop {
                timer.stop()
            } else {
                timer.startFromSettings()
            }
        } label: {
            Label {
                Text(showsStop ? LocalizedStringKey("Stop") : "Start Focus")
            } icon: {
                Image(systemName: showsStop ? "stop.circle" : "timer")
                    .foregroundStyle(showsStop ? Color.red : Color.green)
            }
        }
        .buttonStyle(.bordered)
        .disabled(showsStop && timer.session == nil)
        .accessibilityLabel(showsStop ? LocalizedStringKey("Stop focus timer") : "Start Focus")
    }
}

struct FocusTimerNotchView: View {
    let session: FocusTimer.Session
    let notchWidth: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            NotchLabelValueRow(
                notchWidth: notchWidth,
                label: Text(session.phase.label),
                value: Text(verbatim: focusTimerTime(session.remainingSeconds())),
                labelColor: session.phase == .focus ? .white : .orange
            )
        }
    }
}

private extension FocusTimer.Phase {
    var label: LocalizedStringKey {
        self == .focus ? "Focus" : "Break"
    }
}

private func focusTimerTime(_ seconds: Int) -> String {
    "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
}
