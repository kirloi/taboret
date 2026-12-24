import Foundation

/// The JSON files Taboret keeps.
enum SavedFile {
    /// Nil when there is none. An unreadable one is set aside, never overwritten.
    static func load<Value: Decodable>(_ type: Value.Type, from url: URL) -> (value: Value?, setAside: URL?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (nil, nil) }
        if let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(type, from: data) { return (value, nil) }
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return (nil, aside)
    }
}
