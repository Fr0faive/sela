import Foundation

actor PrayerRepository {
    static let shared = PrayerRepository()
    static let refreshInterval: TimeInterval = 12 * 3600
    static let retryInterval: TimeInterval = 15 * 60

    struct MonthData: Codable, Sendable {
        let location: PrayerLocation
        let month: PrayerMonth
        let days: [PrayerDay]
        let fetchedAt: Date
    }

    struct Options: Codable, Sendable {
        let names: [String]
        let cached: Bool
    }

    private struct Envelope<Value: Decodable>: Decodable {
        let code: Int
        let data: Value
    }

    private struct ScheduleResponse: Decodable {
        let provinsi: String
        let kabkota: String
        let bulan: Int
        let tahun: Int
        let jadwal: [PrayerDay]
    }

    private enum Failure: Error {
        case invalidResponse, invalidSchedule
    }

    private let directory: URL?
    private let session: URLSession

    init(directory: URL? = nil, session: URLSession = .shared) {
        self.directory = directory
        self.session = session
    }

    func cached(_ month: PrayerMonth, location: PrayerLocation) -> MonthData? {
        guard let data: MonthData = read(cachePath(month, location: location)),
              data.location == location, data.month == month,
              valid(data.days, month: month, location: location) else { return nil }
        return data
    }

    func fetch(_ month: PrayerMonth, location: PrayerLocation) async throws -> MonthData {
        let payload: ScheduleResponse = try await get(path: "", query: [
            .init(name: "provinsi", value: location.province), .init(name: "kabkota", value: location.city),
            .init(name: "bulan", value: String(month.month)), .init(name: "tahun", value: String(month.year))
        ])
        guard payload.provinsi == location.province, payload.kabkota == location.city,
              payload.bulan == month.month, payload.tahun == month.year,
              valid(payload.jadwal, month: month, location: location) else { throw Failure.invalidSchedule }
        let data = MonthData(location: location, month: month, days: payload.jadwal, fetchedAt: .now)
        try Task.checkCancellation()
        try? write(data, to: cachePath(month, location: location))
        return data
    }

    func provinces() async throws -> Options {
        try await options(path: "/provinsi", query: [], cache: "provinces.json")
    }

    func cities(in province: String) async throws -> Options {
        try await options(path: "/kabkota", query: [.init(name: "provinsi", value: province)],
                          cache: "cities/" + pathComponent(province) + ".json")
    }

    private func options(path: String, query: [URLQueryItem], cache: String) async throws -> Options {
        do {
            let names: [String] = try await get(path: path, query: query)
            guard !names.isEmpty, names.allSatisfy({ !$0.isEmpty }) else { throw Failure.invalidResponse }
            try Task.checkCancellation()
            try? write(names, to: cache)
            return Options(names: names, cached: false)
        } catch {
            try Task.checkCancellation()
            if let names: [String] = read(cache) { return Options(names: names, cached: true) }
            throw error
        }
    }

    private func get<Value: Decodable>(path: String, query: [URLQueryItem]) async throws -> Value {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "equran.id"
        components.path = "/api/v2/shalat" + path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw Failure.invalidResponse }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpMethod = "GET"
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.invalidResponse }
        let envelope = try JSONDecoder().decode(Envelope<Value>.self, from: data)
        guard envelope.code == 200 else { throw Failure.invalidResponse }
        return envelope.data
    }

    private func valid(_ days: [PrayerDay], month: PrayerMonth, location: PrayerLocation) -> Bool {
        guard let calendar = location.zone?.calendar,
              let first = calendar.date(from: .init(year: month.year, month: month.month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: first), days.count == range.count,
              Set(days.map(\.date)).count == days.count else { return false }
        return days.allSatisfy { day in
            PrayerTime.allCases.allSatisfy { time in
                guard let event = day.occurrence(time, calendar: calendar) else { return false }
                return PrayerMonth(date: event.instant, calendar: calendar) == month
            }
        }
    }

    private func cachePath(_ month: PrayerMonth, location: PrayerLocation) -> String {
        "months/" + pathComponent(location.province) + "/" + pathComponent(location.city)
            + "/\(month.year)-\(month.month).json"
    }

    private func pathComponent(_ text: String) -> String {
        Data(text.utf8).base64EncodedString().replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
    }

    private func file(_ relativePath: String) throws -> URL {
        if let directory { return directory.appending(path: relativePath) }
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return root.appending(path: "boringNotch/PrayerSchedule/" + relativePath)
    }

    private func read<Value: Decodable>(_ path: String) -> Value? {
        guard let url = try? file(path), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write<Value: Encodable>(_ value: Value, to path: String) throws {
        let url = try file(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
