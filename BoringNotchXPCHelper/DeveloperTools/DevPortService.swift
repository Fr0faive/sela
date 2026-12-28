import Darwin
import Foundation

enum DevPortService {
    static let queue = DispatchQueue(label: "theboringteam.boringnotch.dev-ports", qos: .utility)

    static func listeners(clientPID: pid_t) throws -> [DevListener] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { throw posixError(errno) }

        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let listed = pids.withUnsafeMutableBytes {
            proc_listallpids($0.baseAddress, Int32($0.count))
        }
        guard listed > 0 else { throw posixError(errno) }

        var listeners: [DevListener] = []
        for pid in pids.prefix(Int(listed)) where pid > 0 {
            guard let process = processInfo(pid) else { continue }
            let identity = identity(of: process)
            let endpoints = listenerIDs(for: process)
            guard !endpoints.isEmpty else { continue }

            var name = [CChar](repeating: 0, count: Int(MAXCOMLEN) * 2 + 1)
            let read = proc_name(pid, &name, UInt32(name.count))
            guard let current = processInfo(pid), identity == self.identity(of: current) else { continue }
            let processName = read > 0 ? String(cString: name) : "PID \(pid)"
            let canTerminate = mayTerminate(current, clientPID: clientPID)
            listeners.append(contentsOf: endpoints.map {
                DevListener(id: $0, processName: processName, canTerminate: canTerminate)
            })
        }
        return listeners.sorted {
            ($0.id.port, $0.id.process.pid, $0.id.address) < ($1.id.port, $1.id.process.pid, $1.id.address)
        }
    }

    static func terminate(_ listener: DevListener.ID, clientPID: pid_t) throws {
        let pid = listener.process.pid
        guard pid > 1, let process = processInfo(pid), identity(of: process) == listener.process else {
            throw staleListener()
        }
        guard mayTerminate(process, clientPID: clientPID) else { throw posixError(EPERM) }
        guard listenerIDs(for: process).contains(listener),
              let current = processInfo(pid), identity(of: current) == listener.process else {
            throw staleListener()
        }
        guard mayTerminate(current, clientPID: clientPID) else { throw posixError(EPERM) }

        if kill(pid, SIGTERM) != 0 {
            let code = errno
            throw code == ESRCH ? staleListener() : posixError(code)
        }
    }

    private static func processInfo(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info
    }

    private static func identity(of process: proc_bsdinfo) -> DevListener.ProcessIdentity {
        DevListener.ProcessIdentity(
            pid: Int32(process.pbi_pid),
            startedAtSeconds: process.pbi_start_tvsec,
            startedAtMicroseconds: process.pbi_start_tvusec
        )
    }

    private static func mayTerminate(_ process: proc_bsdinfo, clientPID: pid_t) -> Bool {
        let pid = Int32(process.pbi_pid)
        let uid = geteuid()
        return pid > 1 && pid != getpid() && pid != clientPID && uid != 0
            && process.pbi_uid == uid && process.pbi_ruid == uid && process.pbi_svuid == uid
            && process.pbi_flags & UInt32(PROC_FLAG_SYSTEM | PROC_FLAG_INEXIT) == 0
    }

    private static func listenerIDs(for process: proc_bsdinfo) -> Set<DevListener.ID> {
        let identity = identity(of: process)
        let pid = identity.pid
        let stride = MemoryLayout<proc_fdinfo>.stride
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return [] }

        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride + 32)
        let read = descriptors.withUnsafeMutableBytes {
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count))
        }
        guard read > 0 else { return [] }

        var listeners: Set<DevListener.ID> = []
        for descriptor in descriptors.prefix(Int(read) / stride) where descriptor.proc_fdtype == PROX_FDTYPE_SOCKET {
            var socket = socket_fdinfo()
            let size = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDSOCKETINFO, &socket, size) == size,
                  socket.psi.soi_kind == SOCKINFO_TCP else { continue }
            let tcp = socket.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == TSI_S_LISTEN else { continue }

            let endpoint = tcp.tcpsi_ini
            let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: endpoint.insi_lport))
            guard port > 0, let address = address(of: endpoint) else { continue }
            listeners.insert(.init(process: identity, address: address, port: port))
        }
        return listeners
    }

    private static func address(of endpoint: in_sockinfo) -> String? {
        var text = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        if endpoint.insi_vflag & UInt8(INI_IPV4) != 0 {
            var address = endpoint.insi_laddr.ina_46.i46a_addr4
            guard inet_ntop(AF_INET, &address, &text, socklen_t(text.count)) != nil else { return nil }
        } else if endpoint.insi_vflag & UInt8(INI_IPV6) != 0 {
            var address = endpoint.insi_laddr.ina_6
            guard inet_ntop(AF_INET6, &address, &text, socklen_t(text.count)) != nil else { return nil }
        } else {
            return nil
        }
        return String(cString: text)
    }

    private static func posixError(_ code: Int32) -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(code))
    }

    private static func staleListener() -> NSError {
        NSError(
            domain: "theboringteam.boringnotch.dev-ports", code: 1,
            userInfo: [NSLocalizedDescriptionKey: "The listener has changed or is no longer running."]
        )
    }
}
