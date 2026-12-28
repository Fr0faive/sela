import Foundation

enum FocusNotchDisplayMode: String, CaseIterable, Codable, Sendable {
    case automatic
    case hideDuringMedia
    case fullFocus
}

struct NotchActivityRotation: Equatable {
    enum Activity: Hashable {
        case media, prayer, focus
    }

    let activities: [Activity]

    init(mediaAvailable: Bool, mediaPlaying: Bool, prayerAvailable: Bool,
         focusAvailable: Bool, mode: FocusNotchDisplayMode) {
        if focusAvailable && mode == .fullFocus {
            activities = [.focus] + (prayerAvailable ? [.prayer] : [])
            return
        }

        var result: [Activity] = []
        if mediaAvailable && mediaPlaying { result.append(.media) }
        if prayerAvailable { result.append(.prayer) }
        if focusAvailable && !(mode == .hideDuringMedia && mediaPlaying) {
            result.append(.focus)
        }
        if result.isEmpty && mediaAvailable { result.append(.media) }
        activities = result
    }

    func duration(for activity: Activity) -> Duration {
        activity == activities.first ? .seconds(30) : .seconds(3)
    }
}
