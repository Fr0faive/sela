import Foundation

struct Snippet: Codable, Identifiable, Sendable {
    var id = UUID()
    let title: String
    let text: String

    func matches(_ query: String) -> Bool {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return search.isEmpty || title.localizedStandardContains(search) || text.localizedStandardContains(search)
    }
}

actor SnippetLibrary {
    enum SaveError: Error {
        case missingTitleOrText
    }

    static let shared = SnippetLibrary()

    private let storageURL: URL?

    init(storageURL: URL? = nil) {
        self.storageURL = storageURL
    }

    func load() throws -> [Snippet] {
        let url = try fileURL()
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode([Snippet].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    func save(_ snippet: Snippet) throws -> [Snippet] {
        let title = snippet.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !snippet.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SaveError.missingTitleOrText
        }
        var snippets = try load()
        let updated = Snippet(id: snippet.id, title: title, text: snippet.text)
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = updated
        } else {
            snippets.insert(updated, at: 0)
        }
        try write(snippets)
        return snippets
    }

    func delete(_ id: Snippet.ID) throws -> [Snippet] {
        var snippets = try load()
        snippets.removeAll { $0.id == id }
        try write(snippets)
        return snippets
    }

    private func fileURL() throws -> URL {
        if let storageURL { return storageURL }
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
        return support.appendingPathComponent("boringNotch/Snippets/items.json")
    }

    private func write(_ snippets: [Snippet]) throws {
        let url = try fileURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snippets).write(to: url, options: .atomic)
    }
}
