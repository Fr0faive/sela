import SwiftUI

struct ClipboardTabView: View {
    @ObservedObject private var store = ClipboardStore.shared
    @State private var query = ""
    @State private var feedback: LocalizedStringKey?

    private var filtered: [ClipboardStore.Entry] {
        guard !query.isEmpty else { return store.entries }
        return store.entries.filter {
            if case .text(let text) = $0.content {
                return text.localizedCaseInsensitiveContains(query)
            }
            return false
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                TextField("Search clipboard text", text: $query)
                    .textFieldStyle(.roundedBorder)
                if let feedback {
                    Text(feedback).font(.caption)
                }
                Button("Clear History") {
                    store.clear()
                    feedback = nil
                }
                .disabled(store.entries.isEmpty)
            }
            if filtered.isEmpty {
                Text(store.entries.isEmpty ? "Copy text, links, or images to see them here." : "No matching clipboard entries.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { entry in
                            HStack(spacing: 8) {
                                Button {
                                    feedback = store.copy(entry) ? "Copied" : "Copy failed"
                                } label: {
                                    entryLabel(entry)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help("Copy to clipboard")
                                Button {
                                    store.remove(entry)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Delete clipboard entry")
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func entryLabel(_ entry: ClipboardStore.Entry) -> some View {
        switch entry.content {
        case .text(let text):
            Text(verbatim: text)
                .font(.callout)
                .lineLimit(2)
        case .image(let data):
            if let image = NSImage(data: data) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 36)
                    .accessibilityLabel("Copied image")
            }
        }
    }
}
