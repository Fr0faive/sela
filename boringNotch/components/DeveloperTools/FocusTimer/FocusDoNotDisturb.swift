import AppKit

enum FocusDoNotDisturb {
    static let shortcutName = "Sela Focus Timer"

    static func shortcutURL(until deadline: Date) -> URL? {
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [
            URLQueryItem(name: "name", value: shortcutName),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: deadline.ISO8601Format())
        ]
        return components.url
    }

    @MainActor
    static func start(until deadline: Date) {
        guard deadline > .now, let url = shortcutURL(until: deadline) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration, completionHandler: nil)
    }
}
