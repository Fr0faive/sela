import Foundation
import AsyncXPCConnection

extension XPCHelperClient {
    @MainActor
    func devListeners() async throws -> [DevListener] {
        let data: Data = try await ensureRemoteService().withContinuation { service, continuation in
            service.devListeners { data, error in
                continuation.resume(with: Result {
                    if let error { throw error }
                    guard let data else { throw CocoaError(.coderReadCorrupt) }
                    return data
                })
            }
        }
        return try JSONDecoder().decode([DevListener].self, from: data)
    }

    @MainActor
    func terminateDevListener(_ listener: DevListener.ID) async throws {
        let data = try JSONEncoder().encode(listener)
        let _: Void = try await ensureRemoteService().withContinuation { service, continuation in
            service.terminateDevListener(data) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
