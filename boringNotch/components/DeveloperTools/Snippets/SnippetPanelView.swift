import AppKit
import SwiftUI

struct SnippetPanelView: View {
    private enum Focus: Hashable {
        case search, title
    }

    let onClose: () -> Void

    @State private var snippets: [Snippet] = []
    @State private var query = ""
    @State private var draftID: Snippet.ID?
    @State private var title = ""
    @State private var text = ""
    @State private var pendingDelete: Snippet?
    @State private var loaded = false
    @State private var saving = false
    @State private var errorMessage: String?
    @FocusState private var focus: Focus?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if draftID != nil {
                editor
            } else {
                browser
            }
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
            Text("Keep passwords and tokens in a password manager.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await load() }
        .onExitCommand {
            if draftID != nil {
                cancelEdit()
            } else {
                onClose()
            }
        }
        .alert("Delete this snippet?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), presenting: pendingDelete) { snippet in
            Button("Delete", role: .destructive) { delete(snippet) }
            Button("Cancel", role: .cancel) {}
        } message: { snippet in
            Text(verbatim: snippet.title)
        }
    }

    private var browser: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search snippets", text: $query)
                    .focused($focus, equals: .search)
                Button {
                    edit()
                } label: {
                    Label("New Snippet", systemImage: "plus")
                }
                .disabled(!loaded || saving)
            }

            let matches = snippets.filter { $0.matches(query) }
            if matches.isEmpty {
                VStack {
                    Spacer()
                    if loaded {
                        Text(snippets.isEmpty ? "No snippets yet." : "No matching snippets.")
                            .foregroundStyle(.secondary)
                    } else if errorMessage == nil {
                        ProgressView().controlSize(.small)
                    } else {
                        Button("Retry") { Task { await load() } }
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(matches) { snippet in
                    row(for: snippet)
                }
                .listStyle(.plain)
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Title", text: $title)
                .focused($focus, equals: .title)
                .onAppear { focus = .title }
            TextEditor(text: $text)
                .font(.body.monospaced())
                .accessibilityLabel("Snippet text")
                .border(.secondary.opacity(0.2))
            HStack {
                Spacer()
                Button("Cancel", action: cancelEdit)
                    .disabled(saving)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(saving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func row(for snippet: Snippet) -> some View {
        HStack {
            Button {
                if snippet.copyToPasteboard() {
                    onClose()
                } else {
                    errorMessage = String(localized: "Could not copy this snippet.")
                }
            } label: {
                HStack {
                    Image(systemName: "document.on.document")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: snippet.title)
                            .fontWeight(.medium)
                            .lineLimit(1)
                        Text(verbatim: snippet.text)
                            .foregroundStyle(.secondary)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Copy snippet")
            .accessibilityHint("Copies the snippet to the clipboard")

            Menu {
                Button("Edit") { edit(snippet) }
                Button("Delete", role: .destructive) { pendingDelete = snippet }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Snippet actions")
            .disabled(saving)
        }
    }

    private func load() async {
        errorMessage = nil
        do {
            snippets = try await SnippetLibrary.shared.load()
            loaded = true
            focus = .search
        } catch {
            errorMessage = String(localized: "Could not read saved snippets.")
        }
    }

    private func edit(_ snippet: Snippet? = nil) {
        title = snippet?.title ?? ""
        text = snippet?.text ?? ""
        draftID = snippet?.id ?? UUID()
        errorMessage = nil
    }

    private func cancelEdit() {
        guard !saving else { return }
        draftID = nil
        errorMessage = nil
        focus = .search
    }

    private func save() {
        guard let draftID else { return }
        let snippet = Snippet(id: draftID, title: title, text: text)
        saving = true
        Task {
            defer { saving = false }
            do {
                snippets = try await SnippetLibrary.shared.save(snippet)
                NotificationCenter.default.post(name: .snippetsDidChange, object: nil)
                self.draftID = nil
                errorMessage = nil
                focus = .search
            } catch {
                errorMessage = String(localized: "Could not save this snippet.")
            }
        }
    }

    private func delete(_ snippet: Snippet) {
        saving = true
        Task {
            defer { saving = false }
            do {
                snippets = try await SnippetLibrary.shared.delete(snippet.id)
                NotificationCenter.default.post(name: .snippetsDidChange, object: nil)
                errorMessage = nil
            } catch {
                errorMessage = String(localized: "Could not delete this snippet.")
            }
        }
    }
}
