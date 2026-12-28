import AppKit
import AVFoundation

@MainActor
final class PrayerReminderAudio {
    private let customFile: URL
    private lazy var glass = NSSound(named: "Glass")
    private var player: AVAudioPlayer?

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "boringNotch/PrayerSchedule")) {
        customFile = directory.appending(path: "ReminderAudio")
    }

    func installCustomSound(from source: URL) throws {
        try source.accessSecurityScopedResource { url in
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            guard try AVAudioPlayer(data: data).duration > 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            try FileManager.default.createDirectory(at: customFile.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try data.write(to: customFile, options: .atomic)
        }
        stop()
    }

    func removeCustomSound() throws {
        do {
            try FileManager.default.removeItem(at: customFile)
        } catch CocoaError.fileNoSuchFile {}
        stop()
    }

    func playCustomSound() -> Bool {
        guard let sound = try? AVAudioPlayer(contentsOf: customFile) else { return false }
        stop()
        guard sound.play() else { return false }
        player = sound
        return true
    }

    func playGlass() -> Bool {
        stop()
        return glass?.play() ?? false
    }

    func stop() {
        glass?.stop()
        player?.stop()
        player = nil
    }
}
