import Defaults
import SwiftUI

extension Defaults.Keys {
    static let agentNotificationsEnabled = Key<Bool>("agentNotificationsEnabled", default: true)
}

struct DeveloperSettings: View {
    @Default(.agentNotificationsEnabled) private var agentNotificationsEnabled
    @Default(.quickSnippetsEnabled) private var quickSnippetsEnabled

    var body: some View {
        Form {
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
