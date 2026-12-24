import AppKit
import Observation
import TaboretKit

/// Watches the pasteboard while the history is on, and keeps the clips.
@MainActor @Observable
final class ClipStore {
    static let shared = ClipStore()

    var history: ClipHistory { didSet { if history != oldValue { save() } } }
    /// Off until asked for: nothing is read before that.
    var isOn = UserDefaults.standard.bool(forKey: "clipboardOn") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "clipboardOn")
            if isOn { Permissions.shared.want(.pasteboard) }
            watch()
        }
    }
    /// Bundle identifiers whose copies are never kept.
    var excluded = UserDefaults.standard.stringArray(forKey: "clipboardExcluded") ?? [] {
        didSet { UserDefaults.standard.set(excluded, forKey: "clipboardExcluded") }
    }

    private let folder = URL.applicationSupportDirectory.appending(path: "Taboret/Clipboard")
    private var index: URL { folder.appending(path: "history.json") }
    private var timer: Timer?
    private var seen = 0
    @ObservationIgnored private let thumbnails = NSCache<NSString, NSImage>()

    private init() {
        history = ClipHistory()
        let loaded = ClipHistory.load(from: index)
        history = loaded.history
        if let aside = loaded.setAside {
            Store.shared.problem = "The clipboard history couldn't be read. It was kept as \(aside.lastPathComponent)."
        }
    }

    /// True when macOS has been told not to let Taboret read the clipboard.
    var isBlocked: Bool { NSPasteboard.general.accessBehavior == .alwaysDeny }

    func watch() {
        timer?.invalidate()
        timer = nil
        guard isOn else { return }
        // What is already there was copied before the history was wanted.
        seen = NSPasteboard.general.changeCount
        // The count is free to read; the content is read only when it changes.
        let timer = Timer(timeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { ClipStore.shared.check() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func check() {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != seen else { return }
        seen = pasteboard.changeCount
        let front = NSWorkspace.shared.frontmostApplication
        if let id = front?.bundleIdentifier, excluded.contains(id) { return }
        guard let read = ClipReader.read(pasteboard, app: front?.localizedName) else { return }
        if let png = read.png, let file = read.clip.imageFile {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                try png.write(to: folder.appending(path: file), options: .atomic)
            } catch {
                Store.shared.problem = "An image couldn't be kept: \(error.localizedDescription)"
                return
            }
        }
        var next = history
        let dropped = next.add(read.clip)
        history = next
        removeFiles(of: dropped)
        Island.shared.show(.clip(read.clip.title, symbol: read.clip.symbol))
    }

    // MARK: Using a clip

    /// Puts a clip back on the pasteboard. `plain` leaves its formatting behind.
    func copy(_ clip: Clip, plain: Bool = false) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        switch clip.kind {
        case .image where !plain:
            if let url = imageURL(clip), let data = try? Data(contentsOf: url) { pasteboard.setData(data, forType: .png) }
        case .files where !plain:
            pasteboard.writeObjects(clip.text.split(separator: "\n").map { URL(filePath: String($0)) as NSURL })
        default:
            pasteboard.setString(clip.text, forType: .string)
            if !plain {
                if let rtf = clip.rtf { pasteboard.setData(rtf, forType: .rtf) }
                if let html = clip.html { pasteboard.setData(html, forType: .html) }
            }
        }
        // Our own write is not a new copy; the clip just moves up.
        seen = pasteboard.changeCount
        var next = history
        var used = clip
        used.date = Date()
        next.add(used)
        history = next
    }

    func togglePin(_ clip: Clip) {
        guard let i = history.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var next = history
        next.clips[i].pinned.toggle()
        let dropped = next.trim()
        history = next
        removeFiles(of: dropped)
    }

    func remove(_ clip: Clip) {
        history.clips.removeAll { $0.id == clip.id }
        removeFiles(of: [clip])
    }

    func clear() {
        var next = history
        let dropped = next.clear()
        history = next
        removeFiles(of: dropped)
    }

    func setLimit(_ limit: Int) {
        var next = history
        next.limit = limit
        let dropped = next.trim()
        history = next
        removeFiles(of: dropped)
    }

    // MARK: Files

    private func imageURL(_ clip: Clip) -> URL? {
        // The name comes from a file on disk: keep it inside the folder.
        clip.imageFile.map { folder.appending(path: ($0 as NSString).lastPathComponent) }
    }

    func thumbnail(_ clip: Clip) -> NSImage? {
        guard let url = imageURL(clip) else { return nil }
        if let cached = thumbnails.object(forKey: url.path as NSString) { return cached }
        guard let small = Picture.load(url, side: 200) else { return nil }
        let image = NSImage(cgImage: small, size: .zero)
        thumbnails.setObject(image, forKey: url.path as NSString)
        return image
    }

    /// Large enough to look at, and its real size in pixels.
    func preview(_ clip: Clip) -> (image: NSImage, size: CGSize)? {
        guard let url = imageURL(clip), let image = Picture.load(url, side: 1600), let size = Picture.size(url) else { return nil }
        return (NSImage(cgImage: image, size: .zero), size)
    }

    func addPalette(from clip: Clip) {
        guard let url = imageURL(clip), Store.shared.addPalette(picture: url, name: "From an image") else {
            Store.shared.problem = "The image’s colours couldn’t be read."
            return
        }
    }

    private func removeFiles(of dropped: [Clip]) {
        let kept = Set(history.clips.compactMap(\.imageFile))
        for clip in dropped where clip.imageFile.map({ !kept.contains($0) }) == true {
            if let url = imageURL(clip) { try? FileManager.default.removeItem(at: url) }
        }
    }

    private func save() {
        do { try history.save(to: index) }
        catch { Store.shared.problem = "The clipboard history couldn't be saved: \(error.localizedDescription)" }
    }
}
