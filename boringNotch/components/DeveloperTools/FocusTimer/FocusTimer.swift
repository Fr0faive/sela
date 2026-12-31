import Combine
import Foundation

@MainActor
final class FocusTimer: ObservableObject {
    enum Phase {
        case focus
        case rest
    }

    struct Session {
        let phase: Phase
        let deadline: ContinuousClock.Instant

        func remainingSeconds(at now: ContinuousClock.Instant = .now) -> Int {
            guard now < deadline else { return 0 }
            let remaining = (deadline - now).components
            return Int(remaining.seconds) + (remaining.attoseconds > 0 ? 1 : 0)
        }
    }

    @Published private(set) var session: Session?

    private let isEnabled: () -> Bool
    private let pauseMusic: () -> Void
    private let focusDidStart: (Date) -> Void
    private var task: Task<Void, Never>?

    init(isEnabled: @escaping () -> Bool, pauseMusic: @escaping () -> Void,
         focusDidStart: @escaping (Date) -> Void = { _ in }) {
        self.isEnabled = isEnabled
        self.pauseMusic = pauseMusic
        self.focusDidStart = focusDidStart
    }

    func start(focus: Duration, rest: Duration) {
        guard isEnabled(), session == nil, focus > .zero, rest > .zero else { return }
        let focusEndsAt = ContinuousClock.now + focus
        let restEndsAt = focusEndsAt + rest
        session = Session(phase: .focus, deadline: focusEndsAt)

        task = Task { [weak self] in
            guard await Self.wait(until: focusEndsAt), self?.beginRest(until: restEndsAt) == true else { return }
            guard await Self.wait(until: restEndsAt) else { return }
            self?.stop()
        }
        let focusRemaining = ContinuousClock.now.duration(to: focusEndsAt).components
        let interval = Double(focusRemaining.seconds) + Double(focusRemaining.attoseconds) / 1e18
        focusDidStart(Date.now.addingTimeInterval(interval))
    }

    func stop() {
        task?.cancel()
        task = nil
        session = nil
    }

    private func beginRest(until deadline: ContinuousClock.Instant) -> Bool {
        guard isEnabled(), ContinuousClock.now < deadline else {
            stop()
            return false
        }
        session = Session(phase: .rest, deadline: deadline)
        pauseMusic()
        return true
    }

    private static func wait(until deadline: ContinuousClock.Instant) async -> Bool {
        do {
            try await Task.sleep(until: deadline, clock: .continuous)
            return !Task.isCancelled
        } catch {
            return false
        }
    }
}
