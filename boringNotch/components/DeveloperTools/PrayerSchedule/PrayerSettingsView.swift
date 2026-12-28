import SwiftUI
import UserNotifications

struct PrayerSettingsView: View {
    @ObservedObject private var store = PrayerStatusStore.shared
    @State private var provinces: [String] = []
    @State private var cities: [String] = []
    @State private var provinceStatus: String?
    @State private var cityStatus: String?
    @State private var retry = 0

    private struct CityRequest: Equatable {
        let province: String
        let retry: Int
    }

    var body: some View {
        Form {
            Section {
                Toggle("Prayer Schedule", isOn: binding(\.enabled))
                Picker("Province", selection: Binding(get: { store.preferences.province }, set: { province in
                    guard province != store.preferences.province else { return }
                    cities = []
                    cityStatus = nil
                    store.update {
                        $0.province = province
                        $0.city = ""
                    }
                })) {
                    Text("Select Province").tag("")
                    ForEach(choices(provinces, selected: store.preferences.province), id: \.self) {
                        Text(verbatim: $0).tag($0)
                    }
                }
                Picker("City", selection: binding(\.city)) {
                    Text("Select a Regency or City").tag("")
                    ForEach(choices(cities, selected: store.preferences.city), id: \.self) {
                        Text(verbatim: $0).tag($0)
                    }
                }
                .disabled(store.preferences.province.isEmpty)
                if let zone = store.preferences.location?.zone {
                    LabeledContent("Time Zone", value: zone.rawValue)
                } else if store.preferences.location != nil {
                    Text("Time zone for this province is not available.")
                        .foregroundStyle(.secondary)
                }
                if let status = provinceStatus ?? cityStatus {
                    Text(verbatim: status).foregroundStyle(.secondary)
                    Button("Retry Location") { retry += 1 }
                }
            }

            Section("Reminders") {
                ForEach(PrayerTime.reminders, id: \.self) { time in
                    Toggle(isOn: Binding(get: { store.preferences.reminders.contains(time) }, set: { enabled in
                        store.update {
                            if enabled { $0.reminders.insert(time) } else { $0.reminders.remove(time) }
                        }
                        if enabled, store.notificationPermission == .notDetermined {
                            store.requestNotificationPermission()
                        }
                    })) {
                        Text(verbatim: time.title)
                    }
                }
                Stepper("Minutes before prayer: \(store.preferences.advanceMinutes)",
                        value: binding(\.advanceMinutes), in: 0...60)
                .disabled(store.preferences.reminders.isEmpty)
                Toggle("Pause music at prayer time", isOn: binding(\.pauseMusic))
                if store.notificationPermission == .denied {
                    Text("Allow Boring Notch notifications in System Settings to show macOS banners.")
                        .foregroundStyle(.secondary)
                } else if store.notificationPermission == .notDetermined && !store.preferences.reminders.isEmpty {
                    Button("Allow macOS Notifications") { store.requestNotificationPermission() }
                }
            }
            .disabled(!store.preferences.enabled)
        }
        .navigationTitle("Prayer Schedule")
        .task(id: retry) {
            do {
                let result = try await PrayerRepository.shared.provinces()
                guard !Task.isCancelled else { return }
                provinces = result.names
                provinceStatus = result.cached ? String(localized: "Showing the cached province list.") : nil
            } catch {
                guard !Task.isCancelled else { return }
                provinceStatus = String(localized: "The province list is unavailable.")
            }
        }
        .task(id: CityRequest(province: store.preferences.province, retry: retry)) {
            let province = store.preferences.province
            guard !province.isEmpty else { return }
            do {
                let result = try await PrayerRepository.shared.cities(in: province)
                guard !Task.isCancelled, province == store.preferences.province else { return }
                cities = result.names
                cityStatus = result.cached ? String(localized: "Showing the cached list of regencies and cities.") : nil
            } catch {
                guard !Task.isCancelled, province == store.preferences.province else { return }
                cityStatus = String(localized: "The list of regencies and cities is unavailable.")
            }
        }
    }

    private func binding<Value>(_ path: WritableKeyPath<PrayerPreferences, Value>) -> Binding<Value> {
        Binding(get: { store.preferences[keyPath: path] }, set: { value in
            store.update { $0[keyPath: path] = value }
        })
    }

    private func choices(_ values: [String], selected: String) -> [String] {
        selected.isEmpty || values.contains(selected) ? values : [selected] + values
    }
}
