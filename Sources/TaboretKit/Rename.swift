import Foundation

/// How a batch of files is renamed: one mode at a time, or several together in `advanced`.
public struct RenameRule: Equatable, Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        case find = "Find and Replace", sequence = "Sequence", compose = "Compose", prefix = "Add Prefix", suffix = "Add Suffix"
        case insert = "Insert", remove = "Remove", letters = "Change Case", ext = "Set Extension", advanced = "Advanced"
    }

    public enum Case: String, CaseIterable, Sendable {
        case keep = "As it is", lower = "lower case", upper = "UPPER CASE", title = "Title Case", web = "for-the-web"
    }

    public var mode = Mode.find
    public var find = ""
    public var replace = ""
    public var usesRegex = false
    public var letters = Case.keep
    /// `{name}`, `{n}` and `{date}` are replaced.
    public var pattern = "{name}"
    public var start = 1
    public var digits = 2
    /// What is added, or the name every numbered file gets.
    public var text = ""
    /// Letters to skip before inserting or removing.
    public var position = 0
    /// Letters to remove.
    public var count = 1
    /// Counts `position` from the end of the name.
    public var fromEnd = false
    /// Empty leaves the extension alone.
    public var newExtension = ""

    public init() {}

    /// The rule at work on a name with no file behind it.
    public func example(_ base: String, ext: String) -> String {
        let name = name(from: base, number: start, date: Date()) ?? base, ext = self.ext(from: ext)
        return ext.isEmpty ? name : name + "." + ext
    }

    /// Only one mode touches it, and never for a folder.
    func ext(from original: String) -> String {
        guard mode == .ext else { return original }
        let new = newExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return new.isEmpty ? original : new
    }

    /// Nil when the regular expression can't be read.
    func name(from original: String, number: Int, date: Date) -> String? {
        switch mode {
        case .find: return replaced(original)
        case .sequence: return text + padded(number)
        case .compose: return composed(original, number, date)
        case .prefix: return text + original
        case .suffix: return original + text
        case .insert:
            var name = original
            name.insert(contentsOf: text, at: index(in: name))
            return name
        case .remove:
            var name = original
            let at = index(in: name)
            let other = fromEnd ? name.index(at, offsetBy: -count, limitedBy: name.startIndex) ?? name.startIndex
                : name.index(at, offsetBy: count, limitedBy: name.endIndex) ?? name.endIndex
            name.removeSubrange(min(at, other)..<max(at, other))
            return name
        case .letters: return cased(original)
        case .ext: return original
        case .advanced: return replaced(original).map { composed(cased($0), number, date) }
        }
    }

    /// Where `position` falls; past the other end it stops there.
    private func index(in name: String) -> String.Index {
        fromEnd ? name.index(name.endIndex, offsetBy: -position, limitedBy: name.startIndex) ?? name.startIndex
            : name.index(name.startIndex, offsetBy: position, limitedBy: name.endIndex) ?? name.endIndex
    }

    private func replaced(_ name: String) -> String? {
        guard !find.isEmpty else { return name }
        guard usesRegex else { return name.replacingOccurrences(of: find, with: replace) }
        guard let regex = try? NSRegularExpression(pattern: find) else { return nil }
        return regex.stringByReplacingMatches(in: name, range: NSRange(name.startIndex..., in: name), withTemplate: replace)
    }

    private func cased(_ name: String) -> String {
        switch letters {
        case .keep: return name
        case .lower: return name.lowercased()
        case .upper: return name.uppercased()
        case .title: return name.capitalized
        case .web:
            let plain = name.folding(options: .diacriticInsensitive, locale: nil).lowercased()
            return plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: "-")
        }
    }

    private func padded(_ number: Int) -> String {
        let n = String(number)
        return String(repeating: "0", count: max(0, digits - n.count)) + n
    }

    private func composed(_ name: String, _ number: Int, _ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        // {name} last: a file called "{n}" must keep its name, not become a number.
        return pattern.replacingOccurrences(of: "{n}", with: padded(number))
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
            // An app without its extension stops being one, so only plain files get a new one.
            let newExt = values?.isDirectory == true ? ext : rule.ext(from: ext)
            let full = newExt.isEmpty ? name : name + "." + newExt
            // Built from text, because appending a name with "/" would make a folder of it.
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty, !full.contains("/"), !full.contains(":"),
                  !full.contains("\0"), full.utf8.count <= 255 else {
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
