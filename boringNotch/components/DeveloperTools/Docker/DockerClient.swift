import AsyncXPCConnection
import Foundation

extension XPCHelperClient {
    @MainActor
    func dockerSnapshot() async throws -> DockerSnapshot {
        let data: Data = try await ensureRemoteService().withContinuation { service, continuation in
            service.dockerSnapshot { data, error in
                continuation.resume(with: Result {
                    if let error { throw error }
                    guard let data else { throw CocoaError(.coderReadCorrupt) }
                    return data
                })
            }
        }
        return try JSONDecoder().decode(DockerSnapshot.self, from: data)
    }

    @MainActor
    func performDockerAction(_ request: DockerRequest) async throws {
        let data = try JSONEncoder().encode(request)
        let _: Void = try await ensureRemoteService().withContinuation { service, continuation in
            service.performDockerAction(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
