import Foundation

struct PrayerLocation: Codable, Hashable, Sendable {
    let province: String
    let city: String

    var zone: PrayerZone? { PrayerZone(province: province) }
}

enum PrayerZone: String, Sendable {
    case wib = "WIB"
    case wita = "WITA"
    case wit = "WIT"

    init?(province: String) {
        switch province {
        case "Aceh", "Banten", "Bengkulu", "D.I. Yogyakarta", "DKI Jakarta", "Jambi",
             "Jawa Barat", "Jawa Tengah", "Jawa Timur", "Kalimantan Barat", "Kalimantan Tengah",
             "Kepulauan Bangka Belitung", "Kepulauan Riau", "Lampung", "Riau",
             "Sumatera Barat", "Sumatera Selatan", "Sumatera Utara":
            self = .wib
        case "Bali", "Gorontalo", "Kalimantan Selatan", "Kalimantan Timur", "Kalimantan Utara",
             "Nusa Tenggara Barat", "Nusa Tenggara Timur", "Sulawesi Barat", "Sulawesi Selatan",
             "Sulawesi Tengah", "Sulawesi Tenggara", "Sulawesi Utara":
            self = .wita
        case "Maluku", "Maluku Utara", "Papua", "Papua Barat", "Papua Barat Daya",
             "Papua Pegunungan", "Papua Selatan", "Papua Tengah":
            self = .wit
        default:
            return nil
        }
    }

    var calendar: Calendar {
        let identifier: String
        switch self {
        case .wib: identifier = "Asia/Jakarta"
        case .wita: identifier = "Asia/Makassar"
        case .wit: identifier = "Asia/Jayapura"
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? TimeZone(secondsFromGMT: 3600 * offset)!
        return calendar
    }

    private var offset: Int {
        switch self {
        case .wib: 7
        case .wita: 8
        case .wit: 9
        }
    }
}

struct PrayerMonth: Codable, Hashable, Sendable {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(date: Date, calendar: Calendar) {
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
    }

    var next: PrayerMonth {
        month == 12 ? PrayerMonth(year: year + 1, month: 1) : PrayerMonth(year: year, month: month + 1)
    }
}

enum PrayerTime: String, CaseIterable, Codable, Sendable {
    case imsak, subuh, terbit, dhuha, dzuhur, ashar, maghrib, isya

    static let reminders: [Self] = [.subuh, .dzuhur, .ashar, .maghrib, .isya]

    var title: String {
        switch self {
        case .imsak: "Imsak"
        case .subuh: "Fajr"
        case .terbit: "Sunrise"
        case .dhuha: "Duha"
        case .dzuhur: "Dhuhr"
        case .ashar: "Asr"
        case .maghrib: "Maghrib"
        case .isya: "Isha"
        }
    }
}

struct PrayerDay: Codable, Sendable {
    let date: String
    let imsak: String
    let subuh: String
    let terbit: String
    let dhuha: String
    let dzuhur: String
    let ashar: String
    let maghrib: String
    let isya: String

    enum CodingKeys: String, CodingKey {
        case date = "tanggal_lengkap"
        case imsak, subuh, terbit, dhuha, dzuhur, ashar, maghrib, isya
    }

    subscript(time: PrayerTime) -> String {
        switch time {
        case .imsak: imsak
        case .subuh: subuh
        case .terbit: terbit
        case .dhuha: dhuha
        case .dzuhur: dzuhur
        case .ashar: ashar
        case .maghrib: maghrib
        case .isya: isya
        }
    }

    func occurrence(_ time: PrayerTime, calendar: Calendar) -> PrayerOccurrence? {
        let day = date.split(separator: "-", omittingEmptySubsequences: false)
        let clock = self[time].split(separator: ":", omittingEmptySubsequences: false)
        guard day.count == 3, day[0].count == 4, day[1].count == 2, day[2].count == 2,
              clock.count == 2, clock.allSatisfy({ $0.count == 2 }),
              let year = Int(day[0]), let month = Int(day[1]), let dayOfMonth = Int(day[2]),
              let hour = Int(clock[0]), let minute = Int(clock[1]),
              (0...23).contains(hour), (0...59).contains(minute),
              let instant = calendar.date(from: .init(year: year, month: month, day: dayOfMonth,
                                                      hour: hour, minute: minute)),
              PrayerSchedule.dayKey(for: instant, calendar: calendar) == date else { return nil }
        return .init(time: time, instant: instant, localDate: date, localTime: self[time])
    }
}

struct PrayerOccurrence: Equatable, Sendable {
    let time: PrayerTime
    let instant: Date
    let localDate: String
    let localTime: String
}

struct PrayerPreferences: Codable, Equatable, Sendable {
    var enabled = true
    var province = ""
    var city = ""
    var reminders: Set<PrayerTime> = []
    var advanceMinutes = 0
    var pauseMusic = false
    var reminderSound: Bool?
    var customReminderSoundName: String?
    var notchActivityDuringMusic: Bool?
    var fullScreenBreak: Bool?
    var breakMinutes: Int?

    var showsFullScreenBreak: Bool {
        get { fullScreenBreak ?? false }
        set { fullScreenBreak = newValue }
    }

    var prayerBreakMinutes: Int {
        get { breakMinutes ?? PrayerBreakSession.defaultMinutes }
        set { breakMinutes = newValue }
    }

    var playsReminderSound: Bool {
        get { reminderSound ?? true }
        set { reminderSound = newValue }
    }

    var showsNotchActivityDuringMusic: Bool {
        get { notchActivityDuringMusic ?? true }
        set { notchActivityDuringMusic = newValue }
    }

    func showsNotchActivity(isMusicPlaying: Bool) -> Bool {
        enabled && (!isMusicPlaying || showsNotchActivityDuringMusic)
    }

    var location: PrayerLocation? {
        guard !province.isEmpty, !city.isEmpty else { return nil }
        return PrayerLocation(province: province, city: city)
    }
}

struct PrayerReminder: Equatable, Sendable {
    enum Phase: String, Sendable { case advance, onTime }

    let id: String
    let occurrence: PrayerOccurrence
    let phase: Phase
    let fireAt: Date
    let showsAlert: Bool
}

enum PrayerSchedule {
    static let grace: TimeInterval = 60

    static func dayKey(for date: Date, calendar: Calendar) -> String {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }

    static func next(in days: [String: PrayerDay], after now: Date, calendar: Calendar) -> PrayerOccurrence? {
        let today = dayKey(for: now, calendar: calendar)
        guard let todaySchedule = days[today] else { return nil }
        if let next = PrayerTime.reminders.compactMap({ todaySchedule.occurrence($0, calendar: calendar) })
            .filter({ $0.instant > now }).min(by: { $0.instant < $1.instant }) {
            return next
        }
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
        return days[dayKey(for: tomorrow, calendar: calendar)]?.occurrence(.subuh, calendar: calendar)
    }

    static func reminders(in days: [String: PrayerDay], location: PrayerLocation,
                          preferences: PrayerPreferences, near now: Date, calendar: Calendar) -> [PrayerReminder] {
        guard preferences.enabled else { return [] }
        let advance = TimeInterval(min(max(preferences.advanceMinutes, 0), 60) * 60)
        return (-1...1).compactMap { calendar.date(byAdding: .day, value: $0, to: now) }.flatMap { day -> [PrayerReminder] in
            guard let schedule = days[dayKey(for: day, calendar: calendar)] else { return [] }
            return PrayerTime.reminders.flatMap { time -> [PrayerReminder] in
                let showsAlert = preferences.reminders.contains(time)
                guard showsAlert || preferences.pauseMusic || preferences.showsFullScreenBreak,
                      let occurrence = schedule.occurrence(time, calendar: calendar) else { return [] }
                let prefix = [location.province, location.city, occurrence.localDate, time.rawValue].joined(separator: "|")
                let onTime = PrayerReminder(id: prefix + "|onTime", occurrence: occurrence, phase: .onTime,
                                            fireAt: occurrence.instant, showsAlert: showsAlert)
                guard showsAlert, advance > 0 else { return [onTime] }
                return [PrayerReminder(id: prefix + "|advance", occurrence: occurrence, phase: .advance,
                                       fireAt: occurrence.instant.addingTimeInterval(-advance), showsAlert: true), onTime]
            }
        }
    }
}

struct PrayerReminderLedger {
    private(set) var delivered: [String: Date]

    mutating func claim(_ events: [PrayerReminder], at now: Date) -> [PrayerReminder] {
        delivered = delivered.filter { now.timeIntervalSince($0.value) < 45 * 86_400 }
        return events.sorted { $0.fireAt < $1.fireAt }.filter { event in
            let lateness = now.timeIntervalSince(event.fireAt)
            guard lateness >= 0, lateness <= PrayerSchedule.grace, delivered[event.id] == nil,
                  event.phase == .onTime || now < event.occurrence.instant else { return false }
            delivered[event.id] = now
            return true
        }
    }
}
