import Darwin
import Foundation

struct CacheCandidate: Identifiable, Sendable {
    enum Kind: String, Sendable {
        case derivedData = "DerivedData"
        case nodeModules = "node_modules"
    }

    struct Identity: Equatable, Sendable {
        let device: Int32
        let inode: UInt64
        let birthSeconds: Int
        let birthNanoseconds: Int
    }

    let url: URL
    let relativePath: String
    let kind: Kind
    let size: Int64
    let modified: Date
    let identity: Identity

    var id: URL { url }
}

enum CacheCleanerService {
    static let minimumAge: TimeInterval = 30 * 24 * 60 * 60

    struct Scan: Sendable {
        let root: URL
        let candidates: [CacheCandidate]
        let incomplete: Bool
    }

    enum Failure: LocalizedError {
        case folderUnavailable, candidateChanged, unreadableCache

        var errorDescription: String? {
            switch self {
            case .folderUnavailable: String(localized: "Choose the folder again to restore access.")
            case .candidateChanged: String(localized: "This cache changed since the scan. Scan again before moving it to Trash.")
            case .unreadableCache: String(localized: "Some contents of this cache could not be read.")
            }
        }
    }

    static func scan(_ selected: URL, now: Date = .now) throws -> Scan {
        try selected.accessSecurityScopedResource { selected in
            let root = selected.resolvingSymlinksInPath().standardizedFileURL
            guard let rootIdentity = identity(of: root) else { throw Failure.folderUnavailable }

            var candidates: [CacheCandidate] = []
            var incomplete = false

            func inspect(_ url: URL, kind: CacheCandidate.Kind, directory: CacheCandidate.Identity) throws {
                do {
                    let measured = try measure(url)
                    guard identity(of: url) == directory else { throw Failure.candidateChanged }
                    guard kind == .derivedData || now.timeIntervalSince(measured.modified) >= minimumAge else { return }
                    candidates.append(CacheCandidate(
                        url: url,
                        relativePath: url.path == root.path ? url.lastPathComponent : String(url.path.dropFirst(root.path.count + (root.path == "/" ? 0 : 1))),
                        kind: kind, size: measured.size, modified: measured.modified, identity: directory
                    ))
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    incomplete = true
                }
            }

            if let kind = CacheCandidate.Kind(rawValue: root.lastPathComponent) {
                try inspect(root, kind: kind, directory: rootIdentity)
            } else {
                let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey]
                guard let entries = FileManager.default.enumerator(
                    at: root, includingPropertiesForKeys: Array(keys), options: [.skipsPackageDescendants],
                    errorHandler: { _, _ in incomplete = true; return true }
                ) else { throw Failure.folderUnavailable }

                for case let entry as URL in entries {
                    try Task.checkCancellation()
                    guard let properties = try? entry.resourceValues(forKeys: keys) else {
                        incomplete = true
                        entries.skipDescendants()
                        continue
                    }
                    guard properties.isSymbolicLink != true, properties.isDirectory == true else { continue }
                    if [".git", ".Trash", ".Trashes"].contains(entry.lastPathComponent) {
                        entries.skipDescendants()
                    } else if let kind = CacheCandidate.Kind(rawValue: entry.lastPathComponent) {
                        entries.skipDescendants()
                        guard let directory = identity(of: entry) else { incomplete = true; continue }
                        try inspect(entry, kind: kind, directory: directory)
                    }
                }
            }

            return Scan(root: root, candidates: candidates.sorted { $0.size > $1.size }, incomplete: incomplete)
        }
    }

    static func trash(_ candidate: CacheCandidate, in selected: URL, now: Date = .now) throws {
        try selected.accessSecurityScopedResource { selected in
            let root = selected.resolvingSymlinksInPath().standardizedFileURL
            let url = URL(fileURLWithPath: candidate.url.path, isDirectory: true)
            let prefix = root.path == "/" ? "/" : root.path + "/"
            guard identity(of: root) != nil,
                  url.path == root.path || url.path.hasPrefix(prefix),
                  url.resolvingSymlinksInPath().standardizedFileURL.path == url.path,
                  url.lastPathComponent == candidate.kind.rawValue,
                  identity(of: url) == candidate.identity else { throw Failure.candidateChanged }

            if candidate.kind == .nodeModules {
                let measured = try measure(url)
                guard now.timeIntervalSince(measured.modified) >= minimumAge else { throw Failure.candidateChanged }
            }
            guard url.resolvingSymlinksInPath().standardizedFileURL.path == url.path,
                  identity(of: url) == candidate.identity else { throw Failure.candidateChanged }
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }

    private static func identity(of url: URL) -> CacheCandidate.Identity? {
        var info = stat()
        guard url.withUnsafeFileSystemRepresentation({ path in
            guard let path else { return false }
            return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
        }) else { return nil }

        return CacheCandidate.Identity(device: info.st_dev, inode: info.st_ino, birthSeconds: info.st_birthtimespec.tv_sec,
                                       birthNanoseconds: info.st_birthtimespec.tv_nsec)
    }

    private static func measure(_ directory: URL) throws -> (size: Int64, modified: Date) {
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
                                         .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        var failed = false
        guard let entries = FileManager.default.enumerator(
            at: directory, includingPropertiesForKeys: Array(keys),
            errorHandler: { _, _ in failed = true; return false }
        ) else { throw Failure.unreadableCache }

        guard var latest = try directory.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else {
            throw Failure.unreadableCache
        }
        var size: Int64 = 0
        for case let url as URL in entries {
            try Task.checkCancellation()
            let attributes = try url.resourceValues(forKeys: keys)
            if attributes.isSymbolicLink == true { continue }
            if let modified = attributes.contentModificationDate {
                latest = max(latest, modified)
            }
            let bytes = Int64(attributes.totalFileAllocatedSize ?? attributes.fileAllocatedSize ?? attributes.fileSize ?? 0)
            size += min(max(0, bytes), Int64.max - size)
        }
        guard !failed else { throw Failure.unreadableCache }
        return (size, latest)
    }
}
