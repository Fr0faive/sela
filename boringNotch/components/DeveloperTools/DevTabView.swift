import Defaults
import SwiftUI

struct DevTabView: View {
    @Environment(\.openURL) private var openURL
    @Default(.quickSnippetsEnabled) private var quickSnippetsEnabled
    @Default(.focusTimerEnabled) private var focusTimerEnabled
    @State private var listeners: [DevListener] = []
    @State private var pendingTermination: DevListener?
    @State private var terminating = false
    @State private var loaded = false
    @State private var refreshError: String?
    @State private var actionMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DevStatusRows()

            HStack {
                Text("TCP Listeners")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if focusTimerEnabled {
                    FocusTimerControls()
                }
                if quickSnippetsEnabled {
                    Button {
                        SnippetPanel.shared.show()
                    } label: {
                        Label("Snippets", systemImage: "text.document")
                    }
                    .buttonStyle(.borderless)
                    .help("Open Quick Snippets")
                }
            }

            if let listener = pendingTermination {
                confirmation(for: listener)
            } else if listeners.isEmpty {
                if loaded || refreshError != nil {
                    Text(refreshError ?? String(localized: "No TCP listeners found."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(listeners) { listener in
                            row(for: listener)
                        }
                    }
                }
            }

            if let message = actionMessage ?? (listeners.isEmpty ? nil : refreshError) {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12)
        .task {
            while !Task.isCancelled {
                await refresh()
                do {
                    try await Task.sleep(for: .seconds(2))
                } catch {
                    break
                }
            }
        }
    }

    private func row(for listener: DevListener) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: String(listener.id.port))
                .font(.callout.monospacedDigit().weight(.semibold))
                .frame(width: 52, alignment: .leading)
                .accessibilityLabel("Port \(listener.id.port)")
            Text(listener.processName)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(listener.id.address)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text("PID \(listener.id.process.pid)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .trailing)

            if let url = listener.browserURL {
                Button {
                    openURL(url)
                } label: {
                    Image(systemName: "safari")
                }
                .help("Open in Browser")
                .accessibilityLabel("Open in Browser")
            }

            Button {
                actionMessage = nil
                pendingTermination = listener
            } label: {
                Image(systemName: "stop.circle")
                    .foregroundStyle(listener.canTerminate && !terminating ? Color.red : Color.secondary)
            }
            .disabled(!listener.canTerminate || terminating)
            .help("Terminate Process")
            .accessibilityLabel("Terminate Process")
        }
        .font(.callout)
        .buttonStyle(.borderless)
    }

    private func confirmation(for listener: DevListener) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Terminate \(listener.processName) (PID \(listener.id.process.pid))?")
                .font(.callout.weight(.medium))
                .lineLimit(2)
            Text("Boring Notch will send SIGTERM to the process listening on port \(listener.id.port).")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Cancel") { pendingTermination = nil }
                Button("Terminate", role: .destructive) {
                    pendingTermination = nil
                    terminating = true
                    Task { await terminate(listener.id) }
                }
            }
            .controlSize(.small)
        }
    }

    private func refresh() async {
        do {
            let updated = try await XPCHelperClient.shared.devListeners()
            guard !Task.isCancelled else { return }
            listeners = updated
            loaded = true
            refreshError = nil
        } catch {
            guard !Task.isCancelled else { return }
            listeners = []
            refreshError = String(localized: "Could not load TCP listeners.")
        }
    }

    private func terminate(_ id: DevListener.ID) async {
        defer { terminating = false }
        do {
            try await XPCHelperClient.shared.terminateDevListener(id)
            actionMessage = String(localized: "SIGTERM sent to PID \(id.process.pid).")
        } catch {
            actionMessage = error.localizedDescription
        }
    }
}
