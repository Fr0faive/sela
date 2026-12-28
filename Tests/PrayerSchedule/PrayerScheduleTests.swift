import Foundation

private final class FixtureProtocol: URLProtocol {
    static var response: ((URLRequest) throws -> Data)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let data = try Self.response!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

@main
enum PrayerScheduleTests {
    private static let jakarta = PrayerLocation(province: "DKI Jakarta", city: "Kota Jakarta")
    private static let december = PrayerMonth(year: 2026, month: 12)
    private static let january = PrayerMonth(year: 2027, month: 1)

    static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        testNextPrayer()
        testReminderLedger()
        try testReminderPreferences()
        testPrayerBreak()
        try await testCache(directory: directory)
        print("Passed prayer chronology, WIB/WITA/WIT, year rollover, deduplication, wake grace, reminder preferences, prayer breaks, GET and offline cache.")

        if CommandLine.arguments.contains("--live") {
            let repository = PrayerRepository(directory: directory.appending(path: "live"))
            let provinces = try await repository.provinces()
            let cities = try await repository.cities(in: jakarta.province)
            let current = try await repository.fetch(december, location: jakarta)
            let next = try await repository.fetch(january, location: jakarta)
            check(provinces.names.contains(jakarta.province) && cities.names.contains(jakarta.city), "live locations")
            check(current.days.count == 31 && next.days.count == 31, "live month rollover")
            print("Passed live eQuran GET requests for location and December–January schedules.")
        }
    }

    private static func row(_ date: String, subuh: String = "04:19") -> PrayerDay {
        PrayerDay(date: date, imsak: "04:09", subuh: subuh, terbit: "05:38", dhuha: "06:07",
                  dzuhur: "11:59", ashar: "15:25", maghrib: "18:13", isya: "19:29")
    }

    private static func utc(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func check(_ condition: Bool, _ description: String) {
        precondition(condition, description)
    }

    private static func testNextPrayer() {
        let calendar = jakarta.zone!.calendar
        let days = ["2026-12-31": row("2026-12-31"), "2027-01-01": row("2027-01-01")]
        check(december.next == january, "December rolls over to January")
        NSTimeZone.default = TimeZone(identifier: "America/Los_Angeles")!
        let justAfterIsya = utc("2026-12-31T12:30:00Z")
        let upcoming = PrayerSchedule.next(in: days, after: justAfterIsya, calendar: calendar)
        check(upcoming?.time == .subuh && upcoming?.localDate == "2027-01-01"
              && upcoming?.instant == utc("2026-12-31T21:19:00Z"), "Isya to next-year Subuh in WIB")
        let exactIsya = utc("2026-12-31T12:29:00Z")
        check(PrayerSchedule.next(in: days, after: exactIsya, calendar: calendar)?.time == .subuh,
              "prayer at the current instant has started")
        let afterImsak = utc("2026-12-30T21:10:00Z")
        check(PrayerSchedule.next(in: days, after: afterImsak, calendar: calendar)?.time == .subuh,
              "display-only times are skipped")
        check(PrayerSchedule.next(in: ["2026-12-31": days["2026-12-31"]!],
                                  after: justAfterIsya, calendar: calendar) == nil, "missing tomorrow stays missing")
        let event = row("2027-01-01")
        check(event.occurrence(.subuh, calendar: PrayerZone(province: "Bali")!.calendar)?.instant
              == utc("2026-12-31T20:19:00Z"), "Bali uses WITA")
        check(event.occurrence(.subuh, calendar: PrayerZone(province: "Papua")!.calendar)?.instant
              == utc("2026-12-31T19:19:00Z"), "Papua uses WIT")
        check(PrayerZone(province: "Unknown") == nil, "unknown province never assumes a zone")
        check(row("2027-02-30").occurrence(.subuh, calendar: calendar) == nil, "impossible date is rejected")
        check(row("2027-01-01", subuh: "24:01").occurrence(.subuh, calendar: calendar) == nil, "impossible time is rejected")
    }

    private static func testReminderLedger() {
        let calendar = jakarta.zone!.calendar
        let days = ["2027-01-01": row("2027-01-01")]
        var config = PrayerPreferences(reminders: [.imsak, .subuh], advanceMinutes: 10)
        let now = utc("2026-12-31T21:09:00Z")
        let reminders = PrayerSchedule.reminders(in: days, location: jakarta, preferences: config,
                                                 near: now, calendar: calendar)
        check(reminders.count == 2 && reminders.allSatisfy { $0.occurrence.time == .subuh },
              "only obligatory prayers can trigger reminders")
        var ledger = PrayerReminderLedger(delivered: [:])
        check(ledger.claim(reminders, at: now).map(\.phase) == [.advance], "advance reminder is due")
        let restored = ledger.delivered
        ledger = PrayerReminderLedger(delivered: restored)
        check(ledger.claim(reminders, at: now.addingTimeInterval(20)).isEmpty, "persisted ID prevents duplicate")
        let onTime = utc("2026-12-31T21:19:00Z")
        check(ledger.claim(reminders, at: onTime).map(\.phase) == [.onTime], "arrival is a separate event")
        check(ledger.claim(reminders, at: onTime.addingTimeInterval(-1)).isEmpty, "clock moved backward")
        var afterSleep = PrayerReminderLedger(delivered: [:])
        check(afterSleep.claim(reminders, at: onTime.addingTimeInterval(61)).isEmpty, "expired events stay quiet")
        check(afterSleep.claim(reminders, at: onTime.addingTimeInterval(30)).map(\.phase) == [.onTime],
              "a recent arrival may be announced, advance reminder is skipped")
        config.reminders = []
        config.pauseMusic = true
        let pauseOnly = PrayerSchedule.reminders(in: days, location: jakarta, preferences: config,
                                                 near: now, calendar: calendar)
        check(pauseOnly.count == 5 && pauseOnly.allSatisfy { !$0.showsAlert && $0.phase == .onTime }, "pause only mode")
    }

    private static func testReminderPreferences() throws {
        let saved = Data("""
            {"enabled":true,"province":"DKI Jakarta","city":"Kota Jakarta","reminders":["subuh"],
             "advanceMinutes":10,"pauseMusic":true}
            """.utf8)
        let decoder = JSONDecoder()
        var preferences = try decoder.decode(PrayerPreferences.self, from: saved)
        check(preferences.playsReminderSound, "sound is enabled for existing preferences")
        check(preferences.customReminderSoundName == nil, "existing preferences use the default sound")
        check(!preferences.showsFullScreenBreak && preferences.prayerBreakMinutes == 15,
              "old preferences default to a 15-minute break that's off")
        check(preferences.showsNotchActivity(isMusicPlaying: true), "existing preferences allow prayer activity during music")
        check(preferences.reminders == [.subuh] && preferences.advanceMinutes == 10 && preferences.pauseMusic,
              "existing reminder settings survive decoding")

        preferences.playsReminderSound = false
        preferences.customReminderSoundName = "Reminder.mp3"
        preferences.showsNotchActivityDuringMusic = false
        preferences.showsFullScreenBreak = true
        preferences.prayerBreakMinutes = 23
        let encoded = try JSONEncoder().encode(preferences)
        let restored = try decoder.decode(PrayerPreferences.self, from: encoded)
        check(restored == preferences && !restored.playsReminderSound, "muted reminders stay muted after reload")
        check(restored.customReminderSoundName == "Reminder.mp3", "the custom sound stays selected while muted")
        check(!restored.showsNotchActivity(isMusicPlaying: true), "prayer activity can be hidden during playback")
        check(restored.showsNotchActivity(isMusicPlaying: false), "prayer activity returns when playback stops")
        check(restored.showsFullScreenBreak && restored.prayerBreakMinutes == 23, "break settings persist")
    }

    private static func testPrayerBreak() {
        let now = ContinuousClock.now
        var preview = PrayerBreakSession(kind: .preview, minutes: 60, now: now)
        check(preview.remainingSeconds(at: now) == 10, "preview always lasts 10 seconds")
        check(preview.remainingSeconds(at: now.advanced(by: .milliseconds(9_900))) == 1, "display rounds up")
        preview.toggleSkipConfirmation()
        check(preview.isConfirmingSkip, "skip opens confirmation")
        preview.toggleSkipConfirmation()
        check(!preview.isConfirmingSkip && preview.remainingSeconds(at: now) == 10,
              "keep break dismisses confirmation without restarting timer")
        check(preview.remainingSeconds(at: now.advanced(by: .seconds(10))) == 0,
              "preview expires at its deadline")

        let prayer = PrayerBreakSession(kind: .prayer(.maghrib), minutes: 15, now: now)
        check(prayer.remainingSeconds(at: now.advanced(by: .seconds(901))) == 0,
              "elapsed time past the deadline ends the break")
        check(PrayerBreakSession(kind: .prayer(.maghrib), minutes: 0, now: now)
            .remainingSeconds(at: now) == 60, "minimum duration is one minute")
        check(PrayerBreakSession(kind: .prayer(.maghrib), minutes: 99, now: now)
            .remainingSeconds(at: now) == 3_600, "maximum duration is one hour")

        var settings = PrayerPreferences(advanceMinutes: 10)
        settings.showsFullScreenBreak = true
        let onTime = utc("2026-12-31T21:19:00Z")
        let schedule = ["2027-01-01": row("2027-01-01")]
        let calendar = jakarta.zone!.calendar
        func events() -> [PrayerReminder] {
            PrayerSchedule.reminders(in: schedule, location: jakarta, preferences: settings,
                                     near: onTime, calendar: calendar)
        }
        let breakEvents = events()
        check(breakEvents.count == 5 && breakEvents.allSatisfy { $0.phase == .onTime && !$0.showsAlert },
              "break alone schedules only the five on-time events, with no banners")
        var ledger = PrayerReminderLedger(delivered: [:])
        check(ledger.claim(breakEvents, at: onTime.addingTimeInterval(-60)).isEmpty,
              "no breaks before prayer time")
        check(ledger.claim(breakEvents, at: onTime).map(\.occurrence.time) == [.subuh],
              "break can begin with no banners enabled")
        check(ledger.claim(breakEvents, at: onTime.addingTimeInterval(15)).isEmpty, "no duplicate breaks")
        var afterSleep = PrayerReminderLedger(delivered: [:])
        check(afterSleep.claim(breakEvents, at: onTime.addingTimeInterval(61)).isEmpty,
              "waking after grace does not start a break")
        settings.enabled = false
        check(events().isEmpty, "disabling prayer schedule suppresses breaks")
    }

    private static func testCache(directory: URL) async throws {
        struct Response: Encodable {
            let code = 200
            let data: Payload
        }
        struct Payload: Encodable {
            let provinsi: String
            let kabkota: String
            let bulan: Int
            let tahun: Int
            let jadwal: [PrayerDay]
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureProtocol.self]
        let repository = PrayerRepository(directory: directory, session: URLSession(configuration: config))
        FixtureProtocol.response = { request in
            check(request.httpMethod == "GET", "only GET is used")
            let parts = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
            let query = Dictionary(uniqueKeysWithValues: (parts.queryItems ?? []).map { ($0.name, $0.value) })
            check(parts.host == "equran.id", "known API host")
            if parts.path.hasSuffix("/provinsi") {
                return Data(#"{"code":200,"data":["DKI Jakarta"]}"#.utf8)
            }
            if parts.path.hasSuffix("/kabkota") {
                check(query["provinsi"] == jakarta.province, "city query includes province")
                return Data(#"{"code":200,"data":["Kota Jakarta"]}"#.utf8)
            }
            check(query["provinsi"] == jakarta.province && query["kabkota"] == jakarta.city
                  && query["bulan"] == "12" && query["tahun"] == "2026", "schedule GET query")
            let payload = Payload(provinsi: jakarta.province, kabkota: jakarta.city, bulan: 12, tahun: 2026,
                                  jadwal: (1...31).map { row(String(format: "2026-12-%02d", $0)) })
            return try JSONEncoder().encode(Response(data: payload))
        }

        let provinces = try await repository.provinces()
        let cities = try await repository.cities(in: jakarta.province)
        let month = try await repository.fetch(december, location: jakarta)
        check(provinces.names == [jakarta.province] && cities.names == [jakarta.city], "live lookup contents")
        check(month.days.count == 31, "complete API month decoded")
        FixtureProtocol.response = { _ in throw URLError(.notConnectedToInternet) }
        let offline = try await repository.cities(in: jakarta.province)
        check(offline.cached && offline.names == [jakarta.city], "offline location lookup")
        do {
            _ = try await repository.fetch(december, location: jakarta)
            preconditionFailure("Expected offline error")
        } catch is URLError {}
        let cached = await repository.cached(december, location: jakarta)
        let missing = await repository.cached(january, location: jakarta)
        check(cached?.days.count == 31 && missing == nil, "cache isolates months")
        let other = PrayerLocation(province: "Bali", city: "Kota Denpasar")
        let otherCache = await repository.cached(december, location: other)
        check(otherCache == nil, "cache isolates cities")
    }
}
