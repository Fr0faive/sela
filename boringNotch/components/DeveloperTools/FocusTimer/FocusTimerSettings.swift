import Defaults
import SwiftUI

extension FocusNotchDisplayMode: Defaults.Serializable {
    var title: LocalizedStringKey {
        switch self {
        case .automatic: "Automatic"
        case .hideDuringMedia: "Hide during media playback"
        case .fullFocus: "Full Focus"
        }
    }
}

extension Defaults.Keys {
    static let focusTimerEnabled = Key<Bool>("focusTimerEnabled", default: true)
    static let focusMinutes = Key<Int>("focusTimerFocusMinutes", default: 25)
    static let restMinutes = Key<Int>("focusTimerRestMinutes", default: 5)
    static let focusNotchDisplayMode = Key<FocusNotchDisplayMode>("focusNotchDisplayMode", default: .automatic)
}

extension FocusTimer {
    static let focusMinuteRange = 1...120
    static let restMinuteRange = 1...60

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
        let focus = min(max(Defaults[.focusMinutes], Self.focusMinuteRange.lowerBound), Self.focusMinuteRange.upperBound)
        let rest = min(max(Defaults[.restMinutes], Self.restMinuteRange.lowerBound), Self.restMinuteRange.upperBound)
        start(focus: .seconds(60 * focus), rest: .seconds(60 * rest))
    }
}

struct FocusTimerSettings: View {
    @Default(.focusTimerEnabled) private var enabled
    @Default(.focusMinutes) private var focusMinutes
    @Default(.restMinutes) private var restMinutes
    @Default(.focusNotchDisplayMode) private var notchDisplayMode

    var body: some View {
        Section {
            Toggle("Focus timer", isOn: $enabled)
            Stepper("Focus: \(focusMinutes) min", value: $focusMinutes, in: FocusTimer.focusMinuteRange)
                .disabled(!enabled)
            Stepper("Break: \(restMinutes) min", value: $restMinutes, in: FocusTimer.restMinuteRange)
                .disabled(!enabled)
            Picker("Notch display", selection: $notchDisplayMode) {
                ForEach(FocusNotchDisplayMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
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
