import SwiftUI

struct PrayerScheduleView: View {
    @ObservedObject private var store = PrayerStatusStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if let location = store.preferences.location {
                    HStack(spacing: 8) {
                        Text(verbatim: location.city + " · " + (location.zone?.rawValue ?? ""))
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        if let next = store.next {
                            PrayerCountdown(occurrence: next)
                        }
                        Button {
                            store.synchronize(force: true)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .help("Refresh prayer schedule")
                        .accessibilityLabel("Refresh prayer schedule")
                    }
                    if let day = store.today {
                        Text(verbatim: day.date)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 4) {
                            ForEach(PrayerTime.allCases, id: \.self) { time in
                                let isNext = store.next?.localDate == day.date && store.next?.time == time
                                VStack(spacing: 2) {
                                    Text(verbatim: time.title)
                                        .foregroundStyle(.secondary)
                                    Text(verbatim: day[time])
                                        .monospacedDigit()
                                }
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                                .background(isNext ? Color.accentColor.opacity(0.24) : .clear, in: RoundedRectangle(cornerRadius: 6))
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    if let status = statusMessage {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Choose a province and a regency or city in Settings → Prayer Schedule.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusMessage: LocalizedStringKey? {
        guard store.preferences.location?.zone != nil else { return "The time zone for this location is unavailable." }
        return switch store.source {
        case .loading: "Loading prayer schedule…"
        case .online: store.today == nil ? "Today's prayer schedule is unavailable." : nil
        case .cached: store.today == nil ? "Today's prayer schedule is unavailable." : "Showing the cached prayer schedule."
        case .incomplete(let usingCache):
            usingCache ? "Showing the cached schedule. Next month's schedule is unavailable." : "Next month's schedule is unavailable."
        case .unavailable: "The prayer schedule is unavailable. Refresh when you're online."
        }
    }
}

struct PrayerCountdown: View {
    let occurrence: PrayerOccurrence

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 5) {
                Text(verbatim: occurrence.time.title)
                Text(verbatim: occurrence.countdown(at: context.date))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }
}

struct PrayerArrivalView: View {
    let occurrence: PrayerOccurrence
    let location: PrayerLocation
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "moon.stars")
                .font(.title2)
                .foregroundStyle(.mint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("It’s time for \(occurrence.time.title) prayer.")
                    .font(.headline)
                Text(verbatim: "\(location.city) · \(occurrence.localTime) \(location.zone?.rawValue ?? "")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(6)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Dismiss prayer reminder")
            .help("Dismiss prayer reminder")
        }
        .padding(.horizontal, 16)
    }
}

struct PrayerNotchView: View {
    let occurrence: PrayerOccurrence
    let notchWidth: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            NotchLabelValueRow(
                notchWidth: notchWidth,
                label: Text(verbatim: occurrence.time.title),
                value: Text(verbatim: occurrence.countdown(at: context.date))
            )
        }
    }
}

private extension PrayerOccurrence {
    func countdown(at date: Date) -> String {
        let remaining = Int(max(0, instant.timeIntervalSince(date)).rounded(.up))
        return String(format: "%02d:%02d:%02d", remaining / 3600, remaining / 60 % 60, remaining % 60)
    }
}
