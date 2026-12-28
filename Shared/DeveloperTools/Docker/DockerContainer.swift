import Foundation

struct DockerContainer: Codable, Identifiable, Sendable {
    let id: String
    let name: String
    let image: String
    let state: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case name = "Names"
        case image = "Image"
        case state = "State"
        case status = "Status"
    }

    var action: DockerAction? {
        switch state {
        case "created", "configured", "exited", "stopped": .start
        case "running", "restarting", "paused": .stop
        default: nil
        }
    }

    static func isValidID(_ id: String) -> Bool {
        id.utf8.count == 64 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

enum DockerAction: String, Codable, Sendable {
    case start
    case stop
}

struct DockerSnapshot: Codable, Sendable {
    let engine: ContainerEngine
    let endpoint: String
    let containers: [DockerContainer]
}

struct DockerRequest: Codable, Sendable {
    let id: String
    let endpoint: String
    let action: DockerAction
    let engine: ContainerEngine
}

enum ContainerEngine: String, Codable, CaseIterable, Sendable {
    case docker, podman

    var name: String { self == .docker ? "Docker" : "Podman" }
}
