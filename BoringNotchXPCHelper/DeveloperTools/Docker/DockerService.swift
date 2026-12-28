import Foundation

struct DockerService {
    static let shared = DockerService()
    static let queue = DispatchQueue(label: "theboringteam.boringnotch.docker", qos: .utility)

    private struct Connection {
        let key: String
        let arguments: [String]
    }

    private struct PodmanConnection: Decodable {
        let name: String
        let uri: String
        let identity: String?
        let isDefault: Bool
        let isMachine: Bool?

        enum CodingKeys: String, CodingKey {
            case name = "Name"
            case uri = "URI"
            case identity = "Identity"
            case isDefault = "Default"
            case isMachine = "IsMachine"
        }
    }

    private let executablePaths: [ContainerEngine: [String]]

    init(executablePaths: [ContainerEngine: [String]]? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        self.executablePaths = executablePaths ?? [
            .docker: [
                "/Applications/Docker.app/Contents/Resources/bin/docker", "/opt/homebrew/bin/docker",
                "/usr/local/bin/docker", home + "/.docker/bin/docker"
            ],
            .podman: [
                "/opt/homebrew/bin/podman", "/usr/local/bin/podman",
                "/opt/podman/bin/podman", home + "/.local/bin/podman"
            ]
        ]
    }

    func snapshot() throws -> DockerSnapshot {
        var lastError: Error = Failure.notInstalled
        for engine in ContainerEngine.allCases {
            guard let executable = executable(for: engine) else { continue }
            do {
                let connection = try localConnection(engine: engine, executable: executable)
                let items = try containers(executable: executable, connection: connection, engine: engine)
                return DockerSnapshot(engine: engine, endpoint: connection.key, containers: items)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func perform(_ request: DockerRequest) throws {
        guard DockerContainer.isValidID(request.id) else { throw Failure.containerChanged }
        guard let executable = executable(for: request.engine) else { throw Failure.notInstalled }
        let connection = try localConnection(engine: request.engine, executable: executable)
        guard connection.key == request.endpoint else { throw Failure.contextChanged }
        let current = try containers(executable: executable, connection: connection, engine: request.engine)
        guard current.contains(where: { $0.id == request.id && $0.action == request.action }) else {
            throw Failure.containerChanged
        }

        _ = try run(executable, connection.arguments + ["container", request.action.rawValue, "--", request.id], timeout: 45)
    }

    private func executable(for engine: ContainerEngine) -> String? {
        executablePaths[engine]?.first(where: FileManager.default.isExecutableFile(atPath:))
    }

    private func localConnection(engine: ContainerEngine, executable: String) throws -> Connection {
        switch engine {
        case .docker:
            let endpoint = try run(executable, ["context", "inspect", "--format", "{{.Endpoints.docker.Host}}"])
                .trimmingCharacters(in: .newlines)
            guard isUnixSocket(endpoint) else { throw Failure.remoteContext }
            return Connection(key: endpoint, arguments: ["--host", endpoint])
        case .podman:
            let output = try run(executable, ["system", "connection", "list", "--format", "json"])
            let connections = try JSONDecoder().decode([PodmanConnection].self, from: Data(output.utf8))
            guard let selected = connections.first(where: \.isDefault) else { throw Failure.engineUnavailable }
            let uri = URLComponents(string: selected.uri)
            let isLocalMachine = selected.isMachine == true && uri?.scheme == "ssh"
                && ["127.0.0.1", "::1", "[::1]", "localhost"].contains(uri?.host ?? "")
            guard isUnixSocket(selected.uri) || isLocalMachine else { throw Failure.remoteContext }
            let arguments = ["--url=" + selected.uri]
            if isLocalMachine {
                guard let identity = selected.identity, identity.hasPrefix("/") else { throw Failure.engineUnavailable }
                return Connection(key: selected.name + "\n" + selected.uri + "\n" + identity,
                                  arguments: arguments + ["--identity=" + identity])
            }
            return Connection(key: selected.uri, arguments: arguments)
        }
    }

    private func isUnixSocket(_ endpoint: String) -> Bool {
        endpoint.hasPrefix("unix:///") && endpoint.count > "unix:///".count
            && endpoint.rangeOfCharacter(from: .controlCharacters) == nil
    }

    private func containers(executable: String, connection: Connection, engine: ContainerEngine) throws -> [DockerContainer] {
        let format = #"{"ID":{{json .ID}},"Names":{{json .Names}},"Image":{{json .Image}},"State":{{json .State}},"Status":{{json .Status}}}"#
        let command = engine == .docker ? ["container", "ls"] : ["ps"]
        let output = try run(executable, connection.arguments + command + ["--all", "--no-trunc", "--format", format])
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
            case .notInstalled: String(localized: "Docker and Podman CLIs are not installed.")
            case .engineUnavailable: String(localized: "The container engine is stopped or unavailable.")
            case .remoteContext: String(localized: "Select a local Docker context or Podman connection in Terminal.")
            case .contextChanged: String(localized: "The container connection changed. Choose the container again.")
            case .containerChanged: String(localized: "The container state changed. Choose the container again.")
            case .timedOut: String(localized: "The container engine did not respond in time. Check the container state before retrying.")
            case .commandFailed(let detail):
                detail.isEmpty ? String(localized: "The container command failed.") : detail
            }
        }
    }
}
