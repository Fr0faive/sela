import Foundation

extension BoringNotchXPCHelper {
    @objc func dockerSnapshot(with reply: @escaping (Data?, NSError?) -> Void) {
        guard devClientPID != nil else {
            reply(nil, NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)))
            return
        }
        DockerService.queue.async {
            do {
                let snapshot = try DockerService.shared.snapshot()
                reply(try JSONEncoder().encode(snapshot), nil)
            } catch {
                reply(nil, Self.dockerXPCError(error))
            }
        }
    }

    @objc func performDockerAction(_ data: Data, with reply: @escaping (NSError?) -> Void) {
        guard devClientPID != nil else {
            reply(NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)))
            return
        }
        DockerService.queue.async {
            do {
                let request = try JSONDecoder().decode(DockerRequest.self, from: data)
                try DockerService.shared.perform(request)
                reply(nil)
            } catch {
                reply(Self.dockerXPCError(error))
            }
        }
    }

    private static func dockerXPCError(_ error: Error) -> NSError {
        let underlying = error as NSError
        return NSError(domain: underlying.domain, code: underlying.code,
                       userInfo: [NSLocalizedDescriptionKey: error.localizedDescription])
    }
}
