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
    static let focusTimerDoNotDisturb = Key<Bool>("focusTimerDoNotDisturb", default: false)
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
        },
        focusDidStart: { deadline in
            guard Defaults[.focusTimerDoNotDisturb] else { return }
            FocusDoNotDisturb.start(until: deadline)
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
    @Default(.focusTimerDoNotDisturb) private var doNotDisturb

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
            Toggle("Enable Do Not Disturb During Focus", isOn: $doNotDisturb)
                .disabled(!enabled)
            if doNotDisturb {
                DisclosureGroup("Set Up the Shortcuts Integration") {
                    Text("Create a shortcut named \(FocusDoNotDisturb.shortcutName). Use Get Current Focus and stop the shortcut if a Focus is already active.")
                    Text("Use Get Dates from Input to read the session end time from Shortcut Input. If the date is in the future, use Set Focus to turn on Do Not Disturb until that date.")
                    Button("Open Shortcuts") {
                        if let url = URL(string: "shortcuts://") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Music pauses when the break starts. Resume playback from your player when you’re ready.")
                if doNotDisturb {
                    Text("If you stop early, Do Not Disturb ends at the original time or when you turn it off in Control Center.")
                }
            }
        }
        .onChange(of: enabled) { _, enabled in
            if !enabled {
                FocusTimer.shared.stop()
            }
        }
    }
}
