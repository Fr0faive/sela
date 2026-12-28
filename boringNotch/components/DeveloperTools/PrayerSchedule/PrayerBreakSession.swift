struct PrayerBreakSession: Equatable {
    enum Kind: Equatable {
        case preview
        case prayer(PrayerTime)
    }

    static let minutesRange = 1...60
    static let defaultMinutes = 15

    let kind: Kind
    let deadline: ContinuousClock.Instant
    private(set) var isConfirmingSkip = false

    init(kind: Kind, minutes: Int, now: ContinuousClock.Instant) {
        self.kind = kind
        let boundedMinutes = min(max(minutes, Self.minutesRange.lowerBound), Self.minutesRange.upperBound)
        deadline = now.advanced(by: .seconds(kind == .preview ? 10 : boundedMinutes * 60))
    }

    mutating func toggleSkipConfirmation() {
        isConfirmingSkip.toggle()
    }

    func remainingSeconds(at now: ContinuousClock.Instant) -> Int {
        guard now < deadline else { return 0 }
        let time = now.duration(to: deadline).components
        return Int(time.seconds) + (time.attoseconds > 0 ? 1 : 0)
    }
}
