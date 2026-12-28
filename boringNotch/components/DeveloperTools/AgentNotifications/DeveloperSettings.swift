import Defaults
import SwiftUI

extension Defaults.Keys {
    static let agentNotificationsEnabled = Key<Bool>("agentNotificationsEnabled", default: true)
}

struct DeveloperSettings: View {
    @Default(.agentNotificationsEnabled) private var agentNotificationsEnabled

    var body: some View {
        Form {
            Section {
                Toggle("AI agent notifications", isOn: $agentNotificationsEnabled)
            } footer: {
                Text("Show when an AI agent finishes or asks for approval.")
            }
        }
        .navigationTitle("Developer")
        .onChange(of: agentNotificationsEnabled) { _, enabled in
            if !enabled {
                DevStatusStore.shared.clearAgentNotification()
            }
        }
    }
}
