import Defaults
import SwiftUI

private enum DevSection: String, CaseIterable {
    case activity, focus, snippets, docker

    var title: LocalizedStringKey {
        switch self {
        case .activity: "TCP & Status"
        case .focus: "Focus Timer"
        case .snippets: "Snippets"
        case .docker: "Docker"
        }
    }
}

struct DevTabView: View {
    @Default(.focusTimerEnabled) private var focusTimerEnabled
    @Default(.quickSnippetsEnabled) private var quickSnippetsEnabled
    @Default(.dockerControlsEnabled) private var dockerControlsEnabled
    @AppStorage("selectedDevSection") private var selected: DevSection = .activity

    private var available: [DevSection] {
        DevSection.allCases.filter { section in
            switch section {
            case .activity: true
            case .focus: focusTimerEnabled
            case .snippets: quickSnippetsEnabled
            case .docker: dockerControlsEnabled
            }
        }
    }

    var body: some View {
        let section = available.contains(selected) ? selected : .activity

        VStack(spacing: 8) {
            if available.count > 1 {
                Picker("Developer tools", selection: Binding(get: { section }, set: { selected = $0 })) {
                    ForEach(available, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.small)
            }

            switch section {
            case .activity:
                DevActivityView()
            case .focus:
                HStack(spacing: 10) {
                    FocusTimerControls()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .snippets:
                SnippetTabView()
            case .docker:
                DockerTabView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
    }
}
