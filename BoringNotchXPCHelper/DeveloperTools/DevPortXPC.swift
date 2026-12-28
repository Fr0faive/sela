import Foundation
import Security

enum DevPortXPC {
    // The helper is embedded at Host.app/Contents/XPCServices/Helper.xpc.
    static let hostRequirement: String? = {
        let hostURL = Bundle.main.bundleURL
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var code: SecStaticCode?
        var requirement: SecRequirement?
        var text: CFString?
        guard SecStaticCodeCreateWithPath(hostURL as CFURL, [], &code) == errSecSuccess,
              let code,
              SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess,
              let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess else { return nil }
        return text as String?
    }()
}

extension BoringNotchXPCHelper {
    @objc func devListeners(with reply: @escaping (Data?, NSError?) -> Void) {
        guard let devClientPID else {
            reply(nil, NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)))
            return
        }
        DevPortService.queue.async {
            do {
                let listeners = try DevPortService.listeners(clientPID: devClientPID)
                reply(try JSONEncoder().encode(listeners), nil)
            } catch {
                reply(nil, error as NSError)
            }
        }
    }

    @objc func terminateDevListener(_ data: Data, with reply: @escaping (NSError?) -> Void) {
        guard let devClientPID else {
            reply(NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM)))
            return
        }
        DevPortService.queue.async {
            do {
                let listener = try JSONDecoder().decode(DevListener.ID.self, from: data)
                try DevPortService.terminate(listener, clientPID: devClientPID)
                reply(nil)
            } catch {
                reply(error as NSError)
            }
        }
    }
}
