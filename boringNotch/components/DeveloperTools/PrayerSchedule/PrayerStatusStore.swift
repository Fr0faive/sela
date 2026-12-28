import AppKit
import Combine
import UserNotifications

@MainActor
final class PrayerStatusStore: ObservableObject {
    enum Source {
        case loading, online, cached, unavailable
        case incomplete(usingCache: Bool)
    }

    static let shared = PrayerStatusStore()

    @Published private(set) var preferences: PrayerPreferences
    @Published private(set) var today: PrayerDay?
    @Published private(set) var next: PrayerOccurrence?
    @Published private(set) var alert: PrayerOccurrence?
    @Published private(set) var source: Source = .unavailable
    @Published private(set) var notificationPermission: UNAuthorizationStatus = .notDetermined

    private let repository = PrayerRepository.shared
    private let preferencesKey = "prayerSchedule.preferences"
    private let ledgerKey = "prayerSchedule.reminders"
    private let presenter = PrayerNotificationPresenter()
    private let reminderAudio = PrayerReminderAudio()
    private var ledger: PrayerReminderLedger
    private var subscriptions: Set<AnyCancellable> = []
    private var days: [String: PrayerDay] = [:]
    private var loadedLocation: PrayerLocation?
    private var loadedMonth: PrayerMonth?
    private var refreshAfter = Date.distantFuture
    private var refreshTask: Task<Void, Never>?
    private var alarmTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?
    private var sleeping = false

    private init() {
        let defaults = UserDefaults.standard
        preferences = defaults.data(forKey: preferencesKey).flatMap {
            try? JSONDecoder().decode(PrayerPreferences.self, from: $0)
        } ?? PrayerPreferences()
        ledger = PrayerReminderLedger(delivered: defaults.dictionary(forKey: ledgerKey) as? [String: Date] ?? [:])
    }

    func start() {
        guard subscriptions.isEmpty else { return }
        UNUserNotificationCenter.current().delegate = presenter
        let center = NSWorkspace.shared.notificationCenter
        center.publisher(for: NSWorkspace.willSleepNotification).sink { [weak self] _ in
            Task { @MainActor in
                self?.sleeping = true
                PrayerBreakOverlay.shared.setSleeping(true)
                self?.alarmTask?.cancel()
                self?.dismissAlert()
            }
        }.store(in: &subscriptions)
        center.publisher(for: NSWorkspace.didWakeNotification).sink { [weak self] _ in
            Task { @MainActor in
                self?.sleeping = false
                PrayerBreakOverlay.shared.setSleeping(false)
                self?.synchronize()
            }
        }.store(in: &subscriptions)
        for event in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange,
                      NSApplication.didBecomeActiveNotification] {
            NotificationCenter.default.publisher(for: event).sink { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    if event == NSApplication.didBecomeActiveNotification {
                        await self.updateNotificationPermission()
                    } else if !self.sleeping {
                        self.synchronize()
                    }
                }
            }.store(in: &subscriptions)
        }
        Task { await updateNotificationPermission() }
        synchronize()
    }

    func update(_ edit: (inout PrayerPreferences) -> Void) {
        var updated = preferences
        edit(&updated)
        guard updated != preferences else { return }
        let locationChanged = updated.location != preferences.location
        let enabledChanged = updated.enabled != preferences.enabled
        if locationChanged || !updated.enabled || !updated.showsFullScreenBreak {
            PrayerBreakOverlay.shared.endScheduledBreak()
        }
        if !updated.playsReminderSound && preferences.playsReminderSound {
            reminderAudio.stop()
        }
        preferences = updated
        if let encoded = try? JSONEncoder().encode(updated) {
            UserDefaults.standard.set(encoded, forKey: preferencesKey)
        }
        if locationChanged || enabledChanged {
            dismissAlert()
            if !updated.enabled, BoringViewCoordinator.shared.currentView == .prayer {
                BoringViewCoordinator.shared.currentView = .home
            }
            synchronize()
        } else {
            if let alert, !updated.reminders.contains(alert.time) { dismissAlert() }
            reconcile()
        }
    }

    func requestNotificationPermission() {
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await updateNotificationPermission()
        }
    }

    func importReminderSound(from source: URL) throws {
        try reminderAudio.installCustomSound(from: source)
        update { $0.customReminderSoundName = source.lastPathComponent }
    }

    func resetReminderSound() throws {
        try reminderAudio.removeCustomSound()
        update { $0.customReminderSoundName = nil }
    }

    func playSelectedReminderSound() -> Bool {
        if preferences.customReminderSoundName != nil {
            return reminderAudio.playCustomSound()
        }
        return reminderAudio.playGlass()
    }

    func stopReminderSound() {
        reminderAudio.stop()
    }

    func synchronize(force: Bool = false) {
        guard !sleeping else { return }
        refreshTask?.cancel()
        alarmTask?.cancel()
        refreshAfter = .distantFuture

        guard preferences.enabled, let location = preferences.location, let zone = location.zone else {
            days = [:]
            loadedLocation = nil
            loadedMonth = nil
            today = nil
            next = nil
            source = .unavailable
            return
        }

        let month = PrayerMonth(date: .now, calendar: zone.calendar)
        if loadedLocation != location {
            days = [:]
            loadedLocation = location
        }
        loadedMonth = month
        source = .loading
        reconcile()

        refreshTask = Task {
            let cachedCurrent = await repository.cached(month, location: location)
            let cachedNext = await repository.cached(month.next, location: location)
            guard !Task.isCancelled else { return }
            for month in [cachedCurrent, cachedNext].compactMap({ $0 }) {
                for day in month.days where days[day.date] == nil { days[day.date] = day }
            }
            reconcile()

            async let current = load(month, location: location, cached: cachedCurrent, force: force)
            async let upcoming = load(month.next, location: location, cached: cachedNext, force: force)
            let (currentResult, nextResult) = await (current, upcoming)
            guard !Task.isCancelled else { return }
            merge([currentResult.data, nextResult.data])

            if currentResult.data == nil {
                source = .unavailable
            } else if nextResult.data == nil {
                source = .incomplete(usingCache: !currentResult.online)
            } else {
                source = currentResult.online ? .online : .cached
            }
            let failed = currentResult.failed || nextResult.failed
            refreshAfter = .now.addingTimeInterval(failed ? PrayerRepository.retryInterval : PrayerRepository.refreshInterval)
            reconcile()
        }
    }

    private func load(_ month: PrayerMonth, location: PrayerLocation, cached: PrayerRepository.MonthData?,
                      force: Bool) async -> (data: PrayerRepository.MonthData?, online: Bool, failed: Bool) {
        if let cached, !force,
           (0..<PrayerRepository.refreshInterval).contains(Date.now.timeIntervalSince(cached.fetchedAt)) {
            return (cached, false, false)
        }
        do {
            return (try await repository.fetch(month, location: location), true, false)
        } catch {
            return (cached, false, true)
        }
    }

    private func merge(_ months: [PrayerRepository.MonthData?]) {
        for month in months.compactMap({ $0 }) {
            for day in month.days { days[day.date] = day }
        }
    }

    private func reconcile() {
        alarmTask?.cancel()
        guard !sleeping, preferences.enabled, let location = preferences.location,
              let calendar = location.zone?.calendar, loadedLocation == location else { return }
        let now = Date.now
        guard loadedMonth == PrayerMonth(date: now, calendar: calendar), now < refreshAfter else {
            synchronize()
            return
        }

        today = days[PrayerSchedule.dayKey(for: now, calendar: calendar)]
        next = PrayerSchedule.next(in: days, after: now, calendar: calendar)
        let events = PrayerSchedule.reminders(in: days, location: location, preferences: preferences,
                                              near: now, calendar: calendar)
        let due = ledger.claim(events, at: now)
        if !due.isEmpty {
            UserDefaults.standard.set(ledger.delivered, forKey: ledgerKey)
            for event in due { deliver(event, location: location) }
        }

        let midnight = calendar.dateInterval(of: .day, for: now)?.end
        let nextReminder = events.filter { $0.fireAt > now }.map(\.fireAt).min()
        guard let wake = [midnight, nextReminder, next?.instant, refreshAfter].compactMap({ $0 }).min() else { return }
        alarmTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, wake.timeIntervalSinceNow)))
                guard !Task.isCancelled else { return }
                self?.reconcile()
            } catch {}
        }
    }

    private func deliver(_ event: PrayerReminder, location: PrayerLocation) {
        if event.phase == .onTime {
            if (preferences.pauseMusic || preferences.showsFullScreenBreak), MusicManager.shared.isPlaying {
                MusicManager.shared.pause()
            }
            if preferences.showsFullScreenBreak {
                PrayerBreakOverlay.shared.begin(prayer: event.occurrence.time, minutes: preferences.prayerBreakMinutes)
            }
            if event.showsAlert {
                alert = event.occurrence
                if preferences.playsReminderSound, !playSelectedReminderSound(), preferences.customReminderSoundName != nil {
                    _ = reminderAudio.playGlass()
                }
                alertTask?.cancel()
                alertTask = Task { [weak self] in
                    do {
                        try await Task.sleep(for: .seconds(8))
                        guard !Task.isCancelled else { return }
                        self?.alert = nil
                    } catch {}
                }
            }
        }

        guard event.showsAlert else { return }
        Task {
            guard preferences.enabled, preferences.location == location,
                  preferences.reminders.contains(event.occurrence.time), !sleeping,
                  (0...PrayerSchedule.grace).contains(Date.now.timeIntervalSince(event.fireAt)),
                  event.phase == .onTime || Date.now < event.occurrence.instant else { return }
            let content = UNMutableNotificationContent()
            let name = event.occurrence.time.title
            content.title = event.phase == .onTime
                ? String(localized: "It’s time for \(name) prayer.")
                : String(localized: "Upcoming prayer: \(name)")
            content.body = "\(location.city) · \(event.occurrence.localTime) \(location.zone?.rawValue ?? "")"
            if event.phase == .advance, preferences.playsReminderSound {
                if preferences.customReminderSoundName == nil || !reminderAudio.playCustomSound() {
                    content.sound = .default
                }
            }
            let request = UNNotificationRequest(identifier: "prayer." + event.id, content: content, trigger: nil)
            do {
                try await UNUserNotificationCenter.current().add(request)
            } catch {
                await updateNotificationPermission()
            }
        }
    }

    func dismissAlert() {
        alertTask?.cancel()
        alert = nil
        stopReminderSound()
    }

    private func updateNotificationPermission() async {
        notificationPermission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}

private final class PrayerNotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
