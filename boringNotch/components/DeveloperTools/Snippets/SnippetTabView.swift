import AppKit
import SwiftUI

extension Notification.Name {
    static let snippetsDidChange = Notification.Name("theboringteam.boringnotch.snippetsDidChange")
}

extension Snippet {
    @MainActor
    func copyToPasteboard() -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

struct SnippetTabView: View {
    private enum CopyFeedback {
        case copied, failed
    }

    @State private var snippets: [Snippet] = []
    @State private var libraryChanged = 0
    @State private var loaded = false
    @State private var failedToLoad = false
    @State private var copyFeedback: CopyFeedback?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button {
                    SnippetPanel.shared.show()
                } label: {
                    Label("Search or Manage Snippets", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderless)
                Spacer()
                if let copyFeedback {
                    Text(copyFeedback == .copied ? LocalizedStringKey("Copied") : LocalizedStringKey("Could not copy this snippet."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if failedToLoad {
                Text("Could not read saved snippets.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if !loaded {
                ProgressView().controlSize(.small)
            } else if snippets.isEmpty {
                Text("No snippets yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(snippets) { snippet in
                            Button {
                                copyFeedback = snippet.copyToPasteboard() ? .copied : .failed
                            } label: {
                                HStack {
                                    Image(systemName: "doc.on.doc")
                                    Text(verbatim: snippet.title)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Copy snippet")
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onReceive(NotificationCenter.default.publisher(for: .snippetsDidChange)) { _ in
            libraryChanged += 1
        }
        .task(id: libraryChanged) {
            do {
                let saved = try await SnippetLibrary.shared.load()
                guard !Task.isCancelled else { return }
                snippets = saved
                loaded = true
                failedToLoad = false
            } catch {
                guard !Task.isCancelled else { return }
                failedToLoad = true
            }
        }
    }
}
