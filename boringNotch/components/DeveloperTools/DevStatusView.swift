import SwiftUI

struct DevStatusRows: View {
    @ObservedObject private var store = DevStatusStore.shared

    var body: some View {
        ForEach(DevTaskStatus.Kind.allCases, id: \.self) { kind in
            if let status = store.statuses[kind] {
                HStack(spacing: 6) {
                    Label {
                        Text(kind.title)
                    } icon: {
                        Image(systemName: status.state.icon)
                            .foregroundStyle(status.state.color)
                    }
                    .fixedSize()
                    if let label = status.label {
                        Text(verbatim: label)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                            .help(label)
                    }
                    Spacer(minLength: 4)
                    Text(status.state.title)
                        .foregroundStyle(status.state.color)
                        .fixedSize()
                }
                .font(.caption)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct DevStatusPeek: View {
    static let sideWidth: CGFloat = 96
    let status: DevTaskStatus
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Label {
                Text(status.kind.title)
            } icon: {
                Image(systemName: status.state.icon)
                    .foregroundStyle(status.state.color)
            }
            .frame(width: Self.sideWidth)

            Color.clear.frame(width: notchWidth)

            Text(status.state.title)
                .foregroundStyle(status.state.color)
                .frame(width: Self.sideWidth)
        }
        .font(.caption.weight(.medium))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private extension DevTaskStatus.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .build: "Build"
        case .test: "Test"
        }
    }
}

private extension DevTaskStatus.State {
    var title: LocalizedStringKey {
        switch self {
        case .running: "Running"
        case .succeeded: "Succeeded"
        case .failed: "Failed"
        }
    }

    var icon: String {
        switch self {
        case .running: "hourglass"
        case .succeeded: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .running: .orange
        case .succeeded: .green
        case .failed: .red
        }
    }
}
