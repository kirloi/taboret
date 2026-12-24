import AppKit
import Carbon.HIToolbox
import Observation
import TaboretKit
import UniformTypeIdentifiers

@MainActor @Observable
final class Store {
    static let shared = Store()

    var library: Library { didSet { if library != oldValue { save() } } }
    /// Shown as an alert by the main window.
    var problem: String?
    /// What the cabinet shows. Kept here, so it survives the panel closing while you pick.
    var openDrawer: Drawer? = .colour
    var openSet: ColourSet?
    var chosen: Colour?
    /// What takes the place of the palettes in the colour drawer.
    var tool: ColourTool?
    /// The colour on the board.
    var board = HSL(Colour(hex: "FB542B")!)
    /// Whether the cabinet's window stays above other apps.
    var floats = UserDefaults.standard.bool(forKey: "floats") {
        didSet {
            UserDefaults.standard.set(floats, forKey: "floats")
            Windows.applyLevel()
        }
    }
    var appearance = Appearance(rawValue: UserDefaults.standard.string(forKey: "appearance") ?? "") ?? .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "appearance")
            appearance.apply()
        }
    }
    var menuBarIcon = MenuBarIcon(rawValue: UserDefaults.standard.string(forKey: "menuBarIcon") ?? "") ?? .colour {
        didSet { UserDefaults.standard.set(menuBarIcon.rawValue, forKey: "menuBarIcon") }
    }
    var settingsPage = SettingsPage.general
    /// The colours the contrast screen compares.
    var text = Colour(hex: "1D1D1F")!
    var background = Colour(hex: "FFFFFF")!

    /// The app that was in front before Taboret, which decides the smart format.
    private(set) var otherApp: String?
    /// Its process, whose window the window drawer moves.
    private(set) var otherPID: pid_t?
    private let file = URL.applicationSupportDirectory.appending(path: "Taboret/library.json")
    private var sampler: NSColorSampler?

    private init() {
        let loaded = Library.load(from: file)
        library = loaded.library
        if let aside = loaded.setAside {
            problem = "The saved palettes couldn't be read. They were kept as \(aside.lastPathComponent) in \(aside.deletingLastPathComponent().path)."
        }
    }

    func start() {
        appearance.apply()
        note(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.note(app) }
        }
        let modifiers = controlKey | optionKey | cmdKey
        let one = HotKey.register(keyCode: kVK_ANSI_P, modifiers: modifiers) { Store.shared.pick() }
        let several = HotKey.register(keyCode: kVK_ANSI_O, modifiers: modifiers) { Store.shared.pick(several: true) }
        let history = HotKey.register(keyCode: kVK_ANSI_V, modifiers: modifiers) { Store.shared.summonClipboard() }
        ClipStore.shared.watch()
        WindowManager.shared.update()
        MouseStore.shared.update()
        Island.shared.update()
        if one == nil || several == nil || history == nil {
            problem = "Another app already uses ⌃⌥⌘P, ⌃⌥⌘O or ⌃⌥⌘V. Change it there, then open Taboret again."
        }
    }

    /// Set when the clipboard was called up by its shortcut: after choosing, step aside.
    private var summoned = false

    func summonClipboard() {
        openDrawer = .clipboard
        summoned = true
        Windows.showCabinet()
    }

    func clipboardUsed() {
        // Hands the focus back, so ⌘V goes to the app you were in.
        if summoned { NSApp.hide(nil) }
        summoned = false
    }

    private func note(_ app: NSRunningApplication?) {
        guard let id = app?.bundleIdentifier, app?.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        otherApp = id
        otherPID = app?.processIdentifier
        // Left without choosing: the next clip clicked is an ordinary one.
        summoned = false
    }

    private func save() {
        do { try library.save(to: file) }
        catch { problem = "Your palettes couldn't be saved: \(error.localizedDescription)" }
    }

    /// Shows a tool, or the palettes again when it is already in view.
    func toggle(_ wanted: ColourTool) {
        tool = tool == wanted && openDrawer == .colour ? nil : wanted
        openDrawer = .colour
    }

    func showOnBoard(_ colour: Colour) {
        board = HSL(colour, keeping: board)
        tool = .board
        openDrawer = .colour
    }

    // MARK: Picking and copying

    /// Opens the system loupe. With `several`, it opens again until Esc.
    func pick(several: Bool = false, then: ((Colour) -> Void)? = nil) {
        guard sampler == nil else { return }
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { picked in
            // AppKit calls back on the main thread.
            MainActor.assumeIsolated {
                self.sampler = nil
                guard let c = picked?.usingColorSpace(.sRGB) else { return }
                let colour = Colour(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
                self.library.remember(colour)
                if then == nil, let active = self.library.activePalette { self.add(colour, to: active) }
                self.copy(colour)
                then?(colour)
                if several { self.pick(several: true, then: then) }
            }
        }
    }

    func copy(_ colour: Colour, as format: ColourFormat? = nil) {
        let text = (format ?? library.format(forApp: otherApp)).string(for: colour)
        copy(text)
        Island.shared.show(.colour(colour, text))
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: Palettes

    /// Unfolds a palette or the history, with its first colour chosen.
    func open(_ set: ColourSet?) {
        openDrawer = .colour
        tool = nil
        openSet = set
        chosen = switch set {
        case .history: library.history.first
        case .palette(let id): palette(id)?.swatches.first?.colour
        case nil: nil
        }
    }

    func palette(_ id: Palette.ID) -> Palette? { library.palettes.first { $0.id == id } }

    @discardableResult
    func addPalette(_ palette: Palette = Palette(name: "New palette")) -> Palette.ID {
        library.palettes.append(palette)
        open(.palette(palette.id))
        return palette.id
    }

    /// Every edit goes through here: a locked palette refuses it, and the date follows.
    func change(_ id: Palette.ID, _ edit: (inout Palette) -> Void) {
        guard let i = library.palettes.firstIndex(where: { $0.id == id }), !library.palettes[i].isLocked else { return }
        var palette = library.palettes[i]
        edit(&palette)
        guard palette != library.palettes[i] else { return }
        palette.modified = Date()
        library.palettes[i] = palette
    }

    func setLocked(_ locked: Bool, _ id: Palette.ID) {
        guard let i = library.palettes.firstIndex(where: { $0.id == id }) else { return }
        library.palettes[i].locked = locked
    }

    func add(_ colour: Colour, to id: Palette.ID) {
        change(id) { $0.swatches.append(Swatch(name: ColourNames.name(for: colour), colour: colour)) }
    }

    func delete(_ id: Palette.ID) {
        if openSet == .palette(id) { openSet = nil; chosen = nil }
        if library.activePalette == id { library.activePalette = nil }
        library.palettes.removeAll { $0.id == id }
    }

    /// The history, newest first, in the shape of a palette.
    var historySwatches: [Swatch] {
        library.history.map { colour in
            var swatch = Swatch(name: ColourNames.name(for: colour), colour: colour)
            swatch.id = UUID(uuidString: "00000000-0000-4000-8000-000000" + colour.hex) ?? swatch.id
            return swatch
        }
    }

    // MARK: Files

    func importPalettes() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = PaletteFile.allCases.compactMap { UTType(filenameExtension: $0.rawValue) }
        if panel.runModal() == .OK { addPalettes(from: panel.urls) }
    }

    func choosePicture() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK { addPalettes(from: panel.urls) }
    }

    /// Palette files are read; pictures give their main colours.
    func addPalettes(from urls: [URL]) {
        var failed: [String] = []
        for url in urls {
            do {
                if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
                    if !addPalette(picture: url, name: url.deletingPathExtension().lastPathComponent) {
                        failed.append("\(url.lastPathComponent): the picture can’t be read.")
                    }
                } else {
                    addPalette(try PaletteFile.read(url))
                }
            } catch { failed.append("\(url.lastPathComponent): \(error.localizedDescription)") }
        }
        if !failed.isEmpty { problem = failed.joined(separator: "\n") }
    }

    @discardableResult
    func addPalette(picture url: URL, name: String) -> Bool {
        // A small copy is enough for its colours, and quick even for a huge photo.
        guard let small = Picture.load(url, side: 256), let colours = ImagePalette.colours(of: small, count: 8), !colours.isEmpty else { return false }
        addPalette(Palette(name: name, swatches: colours.map { Swatch(name: ColourNames.name(for: $0), colour: $0) }))
        return true
    }

    func export(_ palette: Palette, as kind: PaletteFile) {
        NSApp.activate()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: kind.rawValue)].compactMap { $0 }
        panel.nameFieldStringValue = palette.name.replacingOccurrences(of: "/", with: "-") + "." + kind.rawValue
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try kind.write(palette, to: url) }
        catch { problem = "The palette couldn't be exported: \(error.localizedDescription)" }
    }
}
