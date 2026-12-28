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
                        .help("Muat ulang jadwal")
                        .accessibilityLabel("Muat ulang jadwal")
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
                    Text("Pilih provinsi dan kabupaten atau kota di Settings → Jadwal Sholat.")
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
        guard store.preferences.location?.zone != nil else { return "Zona waktu wilayah ini belum tersedia." }
        return switch store.source {
        case .loading: "Memuat jadwal…"
        case .online: store.today == nil ? "Jadwal hari ini belum tersedia." : nil
        case .cached: store.today == nil ? "Jadwal hari ini belum tersedia." : "Menampilkan jadwal dari cache."
        case .incomplete(let usingCache):
            usingCache ? "Jadwal dari cache. Bulan berikutnya belum tersedia." : "Jadwal bulan berikutnya belum tersedia."
        case .unavailable: "Jadwal belum tersedia. Coba muat ulang saat online."
        }
    }
}

struct PrayerCountdown: View {
    let occurrence: PrayerOccurrence

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = Int(max(0, occurrence.instant.timeIntervalSince(context.date)).rounded(.up))
            let countdown = String(format: "%02d:%02d:%02d", remaining / 3600, remaining / 60 % 60, remaining % 60)
            HStack(spacing: 5) {
                Text(verbatim: occurrence.time.title)
                Text(verbatim: countdown)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .accessibilityElement(children: .combine)
        }
    }
}

struct PrayerAlertView: View {
    let occurrence: PrayerOccurrence

    var body: some View {
        Label("Waktu \(occurrence.time.title)", systemImage: "bell.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.mint)
            .lineLimit(1)
    }
}
