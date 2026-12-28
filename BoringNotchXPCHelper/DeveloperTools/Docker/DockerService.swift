import Foundation

struct DockerService {
    static let shared = DockerService()
    static let queue = DispatchQueue(label: "theboringteam.boringnotch.docker", qos: .utility)

    private let executablePaths: [String]

    init(executablePaths: [String]? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        self.executablePaths = executablePaths ?? [
            "/Applications/Docker.app/Contents/Resources/bin/docker",
            "/opt/homebrew/bin/docker",
            "/usr/local/bin/docker",
            home + "/.docker/bin/docker"
        ]
    }

    func snapshot() throws -> DockerSnapshot {
        let executable = try dockerExecutable()
        let endpoint = try localEndpoint(executable: executable)
        return DockerSnapshot(endpoint: endpoint, containers: try containers(executable: executable, endpoint: endpoint))
    }

    func perform(_ request: DockerRequest) throws {
        guard DockerContainer.isValidID(request.id) else { throw Failure.containerChanged }

        let executable = try dockerExecutable()
        let endpoint = try localEndpoint(executable: executable)
        guard endpoint == request.endpoint else { throw Failure.contextChanged }
        let current = try containers(executable: executable, endpoint: endpoint)
        guard current.contains(where: { $0.id == request.id && $0.action == request.action }) else {
            throw Failure.containerChanged
        }

        _ = try run(executable, ["--host", endpoint, "container", request.action.rawValue, "--", request.id], timeout: 45)
    }

    private func dockerExecutable() throws -> String {
        guard let path = executablePaths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            throw Failure.notInstalled
        }
        return path
    }

    private func localEndpoint(executable: String) throws -> String {
        let endpoint = try run(executable, ["context", "inspect", "--format", "{{.Endpoints.docker.Host}}"])
            .trimmingCharacters(in: .newlines)
        guard endpoint.hasPrefix("unix:///"), endpoint.count > "unix:///".count,
              endpoint.rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.remoteContext }
        return endpoint
    }

    private func containers(executable: String, endpoint: String) throws -> [DockerContainer] {
        let format = #"{"ID":{{json .ID}},"Names":{{json .Names}},"Image":{{json .Image}},"State":{{json .State}},"Status":{{json .Status}}}"#
        let output = try run(executable, ["--host", endpoint, "container", "ls", "--all", "--no-trunc", "--format", format])
        let decoder = JSONDecoder()
        return try output.split(whereSeparator: \.isNewline).map { line in
            try decoder.decode(DockerContainer.self, from: Data(line.utf8))
        }
    }

    private func run(_ executable: String, _ arguments: [String], timeout: Double = 6) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let stdout = folder.appendingPathComponent("output")
        let stderr = folder.appendingPathComponent("error")
        try Data().write(to: stdout)
        try Data().write(to: stderr)
        let output = try FileHandle(forWritingTo: stdout)
        let errors = try FileHandle(forWritingTo: stderr)
        defer {
            try? output.close()
            try? errors.close()
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errors
        process.environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "LC_ALL": "C"
        ]
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()
        guard exited.wait(timeout: .now() + timeout) == .success else {
            if process.isRunning { process.terminate() }
            throw Failure.timedOut
        }

        guard process.terminationStatus == 0 else {
            let error = (try? String(contentsOf: stderr, encoding: .utf8)) ?? ""
            let detail = error.trimmingCharacters(in: .whitespacesAndNewlines)
            let diagnostic = detail.lowercased()
            if diagnostic.contains("cannot connect") || diagnostic.contains("failed to connect")
                || diagnostic.contains("connection refused")
                || diagnostic.contains("no such file or directory") && diagnostic.contains("dial unix") {
                throw Failure.engineUnavailable
            }
            throw Failure.commandFailed(String(detail.prefix(240)))
        }
        return try String(contentsOf: stdout, encoding: .utf8)
    }

    enum Failure: LocalizedError {
        case notInstalled, engineUnavailable, remoteContext, contextChanged, containerChanged, timedOut
        case commandFailed(String)

        var errorDescription: String? {
            switch self {
            case .notInstalled: String(localized: "Docker CLI is not installed.")
            case .engineUnavailable: String(localized: "Docker is not running or its socket is unavailable.")
            case .remoteContext: String(localized: "Select a local Docker context in Terminal.")
            case .contextChanged: String(localized: "The Docker context changed. Choose the container again.")
            case .containerChanged: String(localized: "The container state changed. Choose the container again.")
            case .timedOut: String(localized: "Docker did not respond in time. Check the container state before retrying.")
            case .commandFailed(let detail):
                detail.isEmpty ? String(localized: "The Docker command failed.") : detail
            }
        }
    }
}
