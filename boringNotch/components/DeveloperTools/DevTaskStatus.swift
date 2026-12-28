import Combine
import Foundation

struct DevTaskStatus: Equatable {
    enum Kind: String, CaseIterable {
        case build
        case test
    }

    enum State: String {
        case running
        case succeeded
        case failed
    }

    let kind: Kind
    let state: State
    let label: String?

    init?(url: URL) {
        guard url.absoluteString.utf8.count <= 1024,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "boringnotch",
              parts.percentEncodedHost?.lowercased() == "status",
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              parts.rangeOfHost?.upperBound == parts.rangeOfPath?.lowerBound,
              let kind = Kind(rawValue: String(parts.percentEncodedPath.dropFirst())),
              parts.percentEncodedPath == "/" + kind.rawValue,
              let params = parts.queryItems,
              let stateValue = params.first(where: { $0.name == "state" })?.value,
              let state = State(rawValue: stateValue) else { return nil }

        let labelParam = params.first { $0.name == "label" }
        guard params.count == (labelParam == nil ? 1 : 2) else { return nil }
        if let labelParam {
            guard let text = labelParam.value,
                  text.utf8.count <= 240,
                  !text.unicodeScalars.contains(where: Self.disallowedLabelScalar) else { return nil }
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, trimmed.count <= 60 else { return nil }
            label = trimmed
        } else {
            label = nil
        }

        self.kind = kind
        self.state = state
    }

    private static func disallowedLabelScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control, .lineSeparator, .paragraphSeparator:
            return true
        default:
            // Directional formatting can visually reorder the separate status fields.
            return (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
        }
    }
}

@MainActor
final class DevStatusStore: ObservableObject {
    static let shared = DevStatusStore()

    @Published private(set) var statuses: [DevTaskStatus.Kind: DevTaskStatus] = [:]
    @Published private(set) var peek: DevTaskStatus?
    private var peekTask: Task<Void, Never>?

    func open(_ urls: [URL]) {
        var latest: DevTaskStatus?
        var updated = statuses
        for url in urls {
            guard let status = DevTaskStatus(url: url) else { continue }
            updated[status.kind] = status
            latest = status
        }
        guard let latest else { return }

        statuses = updated
        peek = latest
        peekTask?.cancel()
        let deadline = ContinuousClock.now + .seconds(5)
        peekTask = Task { [weak self] in
            do {
                try await Task.sleep(until: deadline, clock: .continuous)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.peek = nil
        }
    }
}
