import Defaults
import SwiftUI

extension Defaults.Keys {
    static let focusTimerEnabled = Key<Bool>("focusTimerEnabled", default: true)
    static let focusMinutes = Key<Int>("focusTimerFocusMinutes", default: 25)
    static let restMinutes = Key<Int>("focusTimerRestMinutes", default: 5)
}

extension FocusTimer {
    static let shared = FocusTimer(
        isEnabled: { Defaults[.focusTimerEnabled] },
        pauseMusic: {
            let music = MusicManager.shared
            if music.isPlaying {
                music.pause()
            }
        }
    )

    func startFromSettings() {
        start(focus: .seconds(60 * min(max(Defaults[.focusMinutes], 1), 120)),
              rest: .seconds(60 * min(max(Defaults[.restMinutes], 1), 60)))
    }
}

struct FocusTimerSettings: View {
    @Default(.focusTimerEnabled) private var enabled
    @Default(.focusMinutes) private var focusMinutes
    @Default(.restMinutes) private var restMinutes

    var body: some View {
        Section {
            Toggle("Focus timer", isOn: $enabled)
            Stepper("Focus: \(focusMinutes) min", value: $focusMinutes, in: 1...120)
                .disabled(!enabled)
            Stepper("Break: \(restMinutes) min", value: $restMinutes, in: 1...60)
                .disabled(!enabled)
        } footer: {
            Text("Music pauses when the break starts. Resume playback from your player when you’re ready.")
        }
        .onChange(of: enabled) { _, enabled in
            if !enabled {
                FocusTimer.shared.stop()
            }
        }
    }
}
