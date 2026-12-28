import Foundation

struct DevListener: Codable, Hashable, Identifiable {
    struct ProcessIdentity: Codable, Hashable {
        let pid: Int32
        let startedAtSeconds: UInt64
        let startedAtMicroseconds: UInt64
    }

    struct ID: Codable, Hashable {
        let process: ProcessIdentity
        let address: String
        let port: UInt16
    }

    let id: ID
    let processName: String
    let canTerminate: Bool

    var browserURL: URL? {
        let host: String
        switch id.address {
        case "0.0.0.0": host = "127.0.0.1"
        case "::": host = "[::1]"
        default: host = id.address.contains(":") ? "[\(id.address)]" : id.address
        }
        return URL(string: "http://\(host):\(id.port)")
    }
}
