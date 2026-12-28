import Defaults
import SwiftUI

extension Defaults.Keys {
    static let dockerControlsEnabled = Key<Bool>("dockerControlsEnabled", default: true)
}

struct DockerTabView: View {
    private struct PendingStop {
        let container: DockerContainer
        let endpoint: String
        let engine: ContainerEngine
    }

    @State private var snapshot: DockerSnapshot?
    @State private var pendingStop: PendingStop?
    @State private var performing = false
    @State private var generation = 0
    @State private var refreshError: String?
    @State private var actionError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let snapshot {
                Text(verbatim: snapshot.engine.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if let pendingStop {
                HStack {
                    Text("Stop \(pendingStop.container.name)?")
                        .lineLimit(1)
                    Spacer()
                    Button("Cancel") { self.pendingStop = nil }
                    Button("Stop", role: .destructive) {
                        self.pendingStop = nil
                        perform(.stop, id: pendingStop.container.id, endpoint: pendingStop.endpoint, engine: pendingStop.engine)
                    }
                }
                .controlSize(.small)
            } else if let snapshot, !snapshot.containers.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(snapshot.containers) { container in
                            row(container, snapshot: snapshot)
                        }
                    }
                }
            } else if let refreshError {
                Text(verbatim: refreshError)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            } else if snapshot != nil {
                Text("No containers.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }

            if performing {
                ProgressView().controlSize(.small)
            }
            if let actionError {
                Text(verbatim: actionError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            while !Task.isCancelled {
                await refresh()
                do {
                    try await Task.sleep(for: .seconds(3))
                } catch {
                    break
                }
            }
        }
    }

    private func row(_ container: DockerContainer, snapshot: DockerSnapshot) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: container.name)
                    .font(.callout.weight(.medium))
                Text(verbatim: container.image)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer()
            Text(verbatim: container.status)
                .lineLimit(1)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let action = container.action {
                Button(action == .start ? "Start" : "Stop") {
                    if action == .start {
                        perform(.start, id: container.id, endpoint: snapshot.endpoint, engine: snapshot.engine)
                    } else {
                        pendingStop = PendingStop(container: container, endpoint: snapshot.endpoint, engine: snapshot.engine)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(performing)
            }
        }
    }

    private func refresh() async {
        guard !performing else { return }
        let requestedGeneration = generation
        do {
            let updated = try await XPCHelperClient.shared.dockerSnapshot()
            guard !Task.isCancelled, requestedGeneration == generation else { return }
            snapshot = updated
            refreshError = nil
        } catch {
            guard !Task.isCancelled, requestedGeneration == generation else { return }
            snapshot = nil
            refreshError = error.localizedDescription
        }
    }

    private func perform(_ action: DockerAction, id: String, endpoint: String, engine: ContainerEngine) {
        guard !performing, Defaults[.dockerControlsEnabled] else { return }
        performing = true
        generation += 1
        actionError = nil
        Task {
            defer {
                snapshot = nil
                refreshError = nil
                performing = false
            }
            do {
                try await XPCHelperClient.shared.performDockerAction(.init(id: id, endpoint: endpoint, action: action, engine: engine))
            } catch {
                actionError = error.localizedDescription
            }
        }
    }
}
