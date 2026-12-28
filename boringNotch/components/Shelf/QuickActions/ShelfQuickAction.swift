import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ShelfQuickAction: Sendable {
    case zipFolder
    case compressImage

    var title: String {
        switch self {
        case .zipFolder: String(localized: "Zip Folder Without node_modules")
        case .compressImage: String(localized: "Compress Image")
        }
    }

    func accepts(_ url: URL) -> Bool {
        url.accessSecurityScopedResource { url in
            let values = try? url.resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey, .isSymbolicLinkKey])
            switch self {
            case .zipFolder:
                return values?.isDirectory == true && values?.isSymbolicLink != true
                    && url.lastPathComponent != "node_modules"
            case .compressImage:
                return values?.isDirectory != true && values?.contentType?.conforms(to: .image) == true
            }
        }
    }

    func makeShelfFile(from source: URL) throws -> Data {
        try source.accessSecurityScopedResource { source in
            let workspace = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: false)

            do {
                let output: URL
                switch self {
                case .zipFolder: output = try zip(source, into: workspace)
                case .compressImage: output = try compress(source, into: workspace)
                }
                return try Bookmark(url: output).data
            } catch {
                try? FileManager.default.removeItem(at: workspace)
                throw error
            }
        }
    }

    private func zip(_ folder: URL, into workspace: URL) throws -> URL {
        guard accepts(folder) else { throw ShelfQuickActionError.invalidFolder }

        // The archive tool only reads from the app's temporary directory. The app
        // itself holds security-scoped access to the selected folder while staging it.
        let staging = workspace.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: staging) }
        let name = folder.path == "/" ? "Archive" : folder.lastPathComponent
        let stagedFolder = staging.appendingPathComponent(name, isDirectory: true)
        try stage(folder, at: stagedFolder, excluding: workspace.resolvingSymlinksInPath().path)

        let archive = workspace.appendingPathComponent(name + ".zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-cf", archive.path, "--format", "zip", "--options", "zip:compression=deflate",
                             "-C", staging.path, "--", "./" + name]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw ShelfQuickActionError.archiveFailed }
        return archive
    }

    private func stage(_ source: URL, at target: URL, excluding workspacePath: String) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: target, withIntermediateDirectories: false)
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let entries = try manager.contentsOfDirectory(at: source, includingPropertiesForKeys: Array(keys))
        for entry in entries where entry.lastPathComponent != "node_modules" {
            let values = try entry.resourceValues(forKeys: keys)
            let destination = target.appendingPathComponent(entry.lastPathComponent)
            if values.isSymbolicLink == true || values.isRegularFile == true {
                try manager.copyItem(at: entry, to: destination)
            } else if values.isDirectory == true, entry.resolvingSymlinksInPath().path != workspacePath {
                try stage(entry, at: destination, excluding: workspacePath)
            }
        }
    }

    private func compress(_ source: URL, into workspace: URL) throws -> URL {
        guard let image = CGImageSourceCreateWithURL(source as CFURL, nil) else {
            throw ImageProcessingError.invalidImage
        }
        guard CGImageSourceGetCount(image) == 1 else { throw ShelfQuickActionError.multipleFrames }
        guard let frame = CGImageSourceCreateImageAtIndex(image, 0, nil) else {
            throw ImageProcessingError.invalidImage
        }

        let preservesTransparency: Bool
        switch frame.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: preservesTransparency = false
        default: preservesTransparency = true
        }
        let format: UTType = preservesTransparency ? .png : .jpeg
        let suffix = preservesTransparency ? ".png" : ".jpg"
        let name = source.deletingPathExtension().lastPathComponent
        let output = workspace.appendingPathComponent(name + "_compressed" + suffix)
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, format.identifier as CFString, 1, nil) else {
            throw ImageProcessingError.saveFailed
        }

        var properties: [CFString: Any] = [:]
        if !preservesTransparency {
            properties[kCGImageDestinationLossyCompressionQuality] = 0.72
        }
        if let original = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any] {
            properties[kCGImagePropertyOrientation] = original[kCGImagePropertyOrientation]
        }
        CGImageDestinationAddImageFromSource(destination, image, 0, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ImageProcessingError.saveFailed }

        let originalSize = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let outputSize = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let originalSize, let outputSize, outputSize < originalSize else {
            throw ShelfQuickActionError.alreadyCompact
        }
        return output
    }
}

private enum ShelfQuickActionError: LocalizedError {
    case invalidFolder
    case archiveFailed
    case multipleFrames
    case alreadyCompact

    var errorDescription: String? {
        switch self {
        case .invalidFolder: String(localized: "The selected folder is unavailable.")
        case .archiveFailed: String(localized: "Could not create the ZIP archive.")
        case .multipleFrames: String(localized: "Compress Image supports single-frame images.")
        case .alreadyCompact: String(localized: "A smaller copy could not be created.")
        }
    }
}
