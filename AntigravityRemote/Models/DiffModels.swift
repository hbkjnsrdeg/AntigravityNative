import Foundation

struct DiffFile: Identifiable, Equatable {
    var path: String
    var patch: String
    var additions: Int
    var deletions: Int

    var id: String { path }

    var displayName: String {
        if let slash = path.lastIndex(of: "/") {
            return String(path[path.index(after: slash)...])
        }
        return path
    }

    var directory: String {
        if let slash = path.lastIndex(of: "/") {
            return String(path[..<slash])
        }
        return ""
    }
}

extension DiffFile: Decodable {
    private enum CodingKeys: String, CodingKey {
        case path
        case file
        case filename
        case patch
        case diff
        case additions
        case deletions
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        path = container.lenientString(.path)
            ?? container.lenientString(.file)
            ?? container.lenientString(.filename)
            ?? "unknown"
        patch = container.lenientString(.patch) ?? container.lenientString(.diff) ?? ""
        additions = container.lenientInt(.additions) ?? 0
        deletions = container.lenientInt(.deletions) ?? 0
    }
}

struct DiffResponse: Decodable {
    var files: [DiffFile]

    private enum CodingKeys: String, CodingKey {
        case files
        case changes
        case diff
    }

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            if let files = try? container.decode([DiffFile].self, forKey: .files) {
                self.files = files
                return
            }
            if let files = try? container.decode([DiffFile].self, forKey: .changes) {
                self.files = files
                return
            }
        }
        if let list = try? decoder.singleValueContainer().decode([DiffFile].self) {
            files = list
            return
        }
        files = []
    }
}
