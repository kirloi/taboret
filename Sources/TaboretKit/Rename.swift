import Foundation

/// How a batch of files is renamed. The extension is never touched.
public struct RenameRule: Equatable, Sendable {
    public enum Case: String, CaseIterable, Sendable {
        case keep = "As it is", lower = "lower case", upper = "UPPER CASE", web = "for-the-web"
    }

    public var find = ""
    public var replace = ""
    public var usesRegex = false
    public var letters = Case.keep
    /// `{name}`, `{n}` and `{date}` are replaced.
    public var pattern = "{name}"
    public var start = 1
    public var digits = 2

    public init() {}

    /// Nil when the regular expression can't be read.
    func name(from original: String, number: Int, date: Date) -> String? {
        var name = original
        if !find.isEmpty {
            if usesRegex {
                guard let regex = try? NSRegularExpression(pattern: find) else { return nil }
                name = regex.stringByReplacingMatches(in: name, range: NSRange(name.startIndex..., in: name), withTemplate: replace)
            } else {
                name = name.replacingOccurrences(of: find, with: replace)
            }
        }
        switch letters {
        case .keep: break
        case .lower: name = name.lowercased()
        case .upper: name = name.uppercased()
        case .web:
            let plain = name.folding(options: .diacriticInsensitive, locale: nil).lowercased()
            name = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let n = String(number), padded = String(repeating: "0", count: max(0, digits - n.count)) + n
        // {name} last: a file called "{n}" must keep its name, not become a number.
        return pattern.replacingOccurrences(of: "{n}", with: padded)
            .replacingOccurrences(of: "{date}", with: formatter.string(from: date))
            .replacingOccurrences(of: "{name}", with: name)
    }
}

public struct RenameItem: Identifiable, Equatable, Sendable {
    public var from: URL
    public var to: URL
    /// Why it can't be done. One problem stops the whole batch.
    public var problem: String?
    public var id: URL { from }
    public var changes: Bool { from.lastPathComponent != to.lastPathComponent }
}

public enum Rename {
    public struct Failed: LocalizedError {
        public let errorDescription: String?
    }

    public static func plan(_ files: [URL], rule: RenameRule) -> [RenameItem] {
        let sources = Set(files.map(key))
        var items: [RenameItem] = files.enumerated().map { offset, url in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .contentModificationDateKey])
            // A folder called "v1.2" has no extension; an app or a package does.
            let isFolder = values?.isDirectory == true && values?.isPackage != true
            let ext = isFolder ? "" : url.pathExtension
            let base = ext.isEmpty ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
            guard let name = rule.name(from: base, number: rule.start + offset, date: values?.contentModificationDate ?? Date()) else {
                return RenameItem(from: url, to: url, problem: "The regular expression isn’t valid")
            }
            let full = ext.isEmpty ? name : name + "." + ext
            // Built from text, because appending a name with "/" would make a folder of it.
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty, !name.contains("/"), !name.contains(":"),
                  !name.contains("\0"), full.utf8.count <= 255 else {
                return RenameItem(from: url, to: url, problem: name.isEmpty ? "The name would be empty" : "This name isn’t allowed")
            }
            return RenameItem(from: url, to: url.deletingLastPathComponent().appending(path: full), problem: nil)
        }
        let targets = Dictionary(grouping: items.indices.filter { items[$0].problem == nil }) { key(items[$0].to) }
        for (target, indices) in targets {
            if indices.count > 1 {
                indices.forEach { items[$0].problem = "Two files would have this name" }
            } else if !sources.contains(target), FileManager.default.fileExists(atPath: items[indices[0]].to.path) {
                items[indices[0]].problem = "A file with this name already exists"
            }
        }
        return items
    }

    /// Mac disks usually ignore case, so names that differ only in case are the same file.
    private static func key(_ url: URL) -> String { url.standardizedFileURL.path.precomposedStringWithCanonicalMapping.lowercased() }

    /// Renames all or nothing, and returns the pairs that undo it. Never overwrites.
    /// Files pass through a temporary name, so a→b with b→a, and a→A, both work.
    @discardableResult
    public static func run(_ pairs: [(from: URL, to: URL)]) throws -> [(from: URL, to: URL)] {
        let files = FileManager.default
        let steps = pairs.map { ($0.from, $0.from.deletingLastPathComponent().appending(path: ".taboret-\(UUID().uuidString)"), $0.to) }
        var done: [(from: URL, to: URL)] = []
        do {
            for (from, temporary, _) in steps {
                try files.moveItem(at: from, to: temporary)
                done.append((from, temporary))
            }
            for (_, temporary, to) in steps {
                try files.moveItem(at: temporary, to: to)
                done.append((temporary, to))
            }
        } catch {
            var stuck: [String] = []
            for step in done.reversed() {
                do { try files.moveItem(at: step.to, to: step.from) } catch { stuck.append(step.to.path) }
            }
            let end = stuck.isEmpty ? "Nothing was renamed." : "These couldn’t be put back: " + stuck.joined(separator: ", ")
            throw Failed(errorDescription: "\(error.localizedDescription) \(end)")
        }
        return pairs.map { ($0.to, $0.from) }
    }
}
