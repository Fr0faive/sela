import Defaults
import SwiftUI

extension Defaults.Keys {
    static let devTabEnabled = Key<Bool>("devTabEnabled", default: true)
    static let agentNotificationsEnabled = Key<Bool>("agentNotificationsEnabled", default: true)
}

struct DeveloperSettings: View {
    @Default(.agentNotificationsEnabled) private var agentNotificationsEnabled
    @Default(.quickSnippetsEnabled) private var quickSnippetsEnabled
    @Default(.dockerControlsEnabled) private var dockerControlsEnabled
    @Default(.cacheCleanerEnabled) private var cacheCleanerEnabled

    var body: some View {
        Form {
            Section {
                Defaults.Toggle("Enable Dev Tab", key: .devTabEnabled)
            }
            Section {
                Toggle("AI agent notifications", isOn: $agentNotificationsEnabled)
            } footer: {
                Text("Show when an AI agent finishes or asks for approval.")
            }
            Section {
                Toggle("Quick snippets", isOn: $quickSnippetsEnabled)
            } footer: {
                Text("Snippets are saved on this Mac. Keep passwords and tokens in a password manager.")
            }
            FocusTimerSettings()
            Section {
                Defaults.Toggle("Clipboard history", key: .clipboardHistoryEnabled)
            } footer: {
                Text("Keep copied text, links, and images until Sela quits.")
            }
            Section {
                Toggle("Container controls", isOn: $dockerControlsEnabled)
            } footer: {
                Text("List, start, and stop containers in the local Docker context or Podman connection.")
            }
            Section {
                Toggle("Cache cleaner", isOn: $cacheCleanerEnabled)
            }
        }
        .navigationTitle("Developer")
        .onChange(of: agentNotificationsEnabled) { _, enabled in
            if !enabled {
                DevStatusStore.shared.clearAgentNotification()
            }
        }
        .onChange(of: quickSnippetsEnabled) { _, enabled in
            if !enabled {
                SnippetPanel.shared.close()
            }
        }
    }
}
