import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let cacheCleanerEnabled = Key<Bool>("cacheCleanerEnabled", default: true)
}

struct CacheCleanerView: View {
    private struct ScanRequest: Equatable {
        let bookmark: Data
        let revision: Int
    }

    @AppStorage("cacheCleanerFolder") private var bookmark = Data()
    @State private var revision = 0
    @State private var scan: CacheCleanerService.Scan?
    @State private var confirming: CacheCandidate?
    @State private var choosingFolder = false
    @State private var scanning = false
    @State private var moving = false
    @State private var scanError: String?
    @State private var moveMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let confirming {
                confirmation(confirming)
            } else {
                HStack(spacing: 8) {
                    Button("Choose Folder…", action: chooseFolder)
                        .disabled(choosingFolder || moving)
                    if let scan {
                        Text(verbatim: scan.root.lastPathComponent)
                            .lineLimit(1)
                            .help(scan.root.path)
                    }
                    Spacer()
                    if !bookmark.isEmpty {
                        Button {
                            revision += 1
                            moveMessage = nil
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help("Scan again")
                        .accessibilityLabel("Scan again")
                        .disabled(scanning || moving)
                    }
                }
                .controlSize(.small)

                if moving || scanning {
                    ProgressView().controlSize(.small)
                } else if let scanError {
                    Text(verbatim: scanError).font(.caption)
                } else if let scan {
                    if scan.candidates.isEmpty {
                        Text("No DerivedData or node_modules older than 30 days found.")
                            .font(.caption)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 4) {
                                ForEach(scan.candidates) { candidate in
                                    row(candidate)
                                }
                            }
                        }
                    }
                    if scan.incomplete {
                        Text("Some folders could not be read.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Choose a folder to find DerivedData and node_modules last modified at least 30 days ago.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let moveMessage {
                    Text(verbatim: moveMessage)
                        .font(.caption)
                        .lineLimit(2)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: ScanRequest(bookmark: bookmark, revision: revision)) {
            await scanFolder(bookmark)
        }
    }

    private func row(_ candidate: CacheCandidate) -> some View {
        HStack {
            Text(verbatim: candidate.relativePath)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(candidate.url.path)
            Spacer()
            Text(ByteCountFormatter.string(fromByteCount: candidate.size, countStyle: .file))
                .foregroundStyle(.secondary)
                .fixedSize()
            Button {
                confirming = candidate
                moveMessage = nil
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Move to Trash")
            .accessibilityLabel("Move to Trash")
        }
        .font(.callout)
    }

    private func confirmation(_ candidate: CacheCandidate) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Move this folder to Trash?")
                .font(.callout.weight(.medium))
            Text(verbatim: candidate.url.path)
                .font(.caption)
                .lineLimit(2)
                .truncationMode(.middle)
                .help(candidate.url.path)
            HStack {
                Button("Cancel") { confirming = nil }
                Button("Move to Trash", role: .destructive) {
                    confirming = nil
                    moveToTrash(candidate)
                }
            }
            .controlSize(.small)
        }
    }

    private func chooseFolder() {
        choosingFolder = true
        SharingStateManager.shared.beginInteraction()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Choose Folder")
        panel.directoryURL = scan?.root

        Task { @MainActor in
            defer {
                choosingFolder = false
                SharingStateManager.shared.endInteraction()
            }
            guard await panel.begin() == .OK, let url = panel.url, Defaults[.cacheCleanerEnabled] else { return }
            do {
                bookmark = try Bookmark(url: url).data
                moveMessage = nil
            } catch {
                moveMessage = error.localizedDescription
            }
        }
    }

    private func scanFolder(_ data: Data) async {
        scan = nil
        scanError = nil
        scanning = !data.isEmpty
        guard !data.isEmpty else { return }

        let worker = Task.detached(priority: .utility) {
            guard let folder = Bookmark(data: data).resolveURL() else { throw CacheCleanerService.Failure.folderUnavailable }
            return try CacheCleanerService.scan(folder)
        }

        do {
            let updated = try await withTaskCancellationHandler {
                try await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled else { return }
            scan = updated
            scanning = false
        } catch {
            guard !Task.isCancelled else { return }
            scanError = error.localizedDescription
            scanning = false
        }
    }

    private func moveToTrash(_ candidate: CacheCandidate) {
        guard Defaults[.cacheCleanerEnabled], !moving else { return }
        let data = bookmark
        let isRoot = scan?.root.path == candidate.url.path
        moving = true
        Task {
            defer { moving = false }
            do {
                try await Task.detached(priority: .utility) {
                    guard let folder = Bookmark(data: data).resolveURL() else { throw CacheCleanerService.Failure.folderUnavailable }
                    try CacheCleanerService.trash(candidate, in: folder)
                }.value
                if isRoot {
                    bookmark = Data()
                }
                moveMessage = String(localized: "Moved to Trash.")
                revision += 1
            } catch {
                moveMessage = error.localizedDescription
                revision += 1
            }
        }
    }
}
