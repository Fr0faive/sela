import Defaults
import SwiftUI

private enum DevSection: String, CaseIterable {
    case activity, focus, snippets, clipboard, docker, cache

    var title: LocalizedStringKey {
        switch self {
        case .activity: "TCP & Status"
        case .focus: "Focus Timer"
        case .snippets: "Snippets"
        case .clipboard: "Clipboard"
        case .docker: "Containers"
        case .cache: "Cache"
        }
    }
}

struct DevTabView: View {
    @Default(.focusTimerEnabled) private var focusTimerEnabled
    @Default(.quickSnippetsEnabled) private var quickSnippetsEnabled
    @Default(.clipboardHistoryEnabled) private var clipboardHistoryEnabled
    @Default(.dockerControlsEnabled) private var dockerControlsEnabled
    @Default(.cacheCleanerEnabled) private var cacheCleanerEnabled
    @AppStorage("selectedDevSection") private var selected: DevSection = .activity
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var available: [DevSection] {
        DevSection.allCases.filter { section in
            switch section {
            case .activity: true
            case .focus: focusTimerEnabled
            case .snippets: quickSnippetsEnabled
            case .clipboard: clipboardHistoryEnabled
            case .docker: dockerControlsEnabled
            case .cache: cacheCleanerEnabled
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

            ZStack(alignment: .top) {
                Group {
                    switch section {
                    case .activity:
                        DevActivityView()
                    case .focus:
                        FocusTimerControls()
                    case .snippets:
                        SnippetTabView()
                    case .clipboard:
                        ClipboardTabView()
                    case .docker:
                        DockerTabView()
                    case .cache:
                        CacheCleanerView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .id(section)
                .transition(reduceMotion ? .opacity : .scale(scale: 0.8, anchor: .top).combined(with: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.smooth(duration: reduceMotion ? 0.15 : 0.35), value: section)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 12)
    }
}
