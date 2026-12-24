import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI
import TaboretKit

/// What a shortcut can do from any app, besides moving windows.
enum AppAction: String, CaseIterable {
    case cabinet, pick, pickSeveral, board, contrast, history, renamer, sound, scroll, island

    var title: String {
        switch self {
        case .cabinet: "Open Taboret"
        case .pick: "Pick a colour"
        case .pickSeveral: "Pick until Esc"
        case .board: "Colour board"
        case .contrast: "Contrast"
        case .history: "History"
        case .renamer: "Renamer"
        case .sound: "Sound"
        case .scroll: "Smooth scrolling"
        case .island: "Open the island"
        }
    }

    var help: String {
        switch self {
        case .scroll: "Turns smooth scrolling on or off"
        case .island: "Opens the Dynamic Island, and closes it again"
        case .history: "Shows the clipboard history"
        default: title
        }
    }

    fileprivate var standard: Shortcut? {
        func all(_ key: Int, _ letter: String) -> Shortcut { Shortcut(keyCode: key, modifiers: controlKey | optionKey | cmdKey, label: "⌃⌥⌘" + letter) }
        return switch self {
        case .pick: all(kVK_ANSI_P, "P")
        case .pickSeveral: all(kVK_ANSI_O, "O")
        case .history: all(kVK_ANSI_V, "V")
        default: nil
        }
    }

    @MainActor fileprivate func perform() {
        let store = Store.shared
        switch self {
        case .cabinet: Windows.showCabinet()
        case .pick: store.pick()
        case .pickSeveral: store.pick(several: true)
        case .board: store.show(.board); Windows.showCabinet()
        case .contrast: store.show(.contrast); Windows.showCabinet()
        case .history: store.summonClipboard()
        case .renamer: store.openDrawer = .renamer; Windows.showCabinet()
        case .sound: store.openDrawer = .sound; Windows.showCabinet()
        case .scroll: MouseStore.shared.isOn.toggle()
        case .island: Island.shared.toggle()
        }
    }
}

/// The app's own shortcuts. The windows' ones live with their layouts, in `WindowPlan`.
@MainActor @Observable
final class Shortcuts {
    static let shared = Shortcuts()

    private var book = UserDefaults.standard.data(forKey: "shortcuts").flatMap { try? JSONDecoder().decode(ShortcutBook.self, from: $0) } ?? ShortcutBook()
    /// Keys macOS refused, because something else has them.
    private(set) var refused: Set<AppAction> = []
    /// While a shortcut is being chosen ours are let go, or they would act instead of being typed.
    var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            update()
            WindowManager.shared.isRecording = isRecording
        }
    }
    private var keys: [UInt32] = []

    subscript(_ action: AppAction) -> Shortcut? {
        get { book[action.rawValue, standard: action.standard] }
        set {
            book[action.rawValue, standard: action.standard] = newValue
            UserDefaults.standard.set(try? JSONEncoder().encode(book), forKey: "shortcuts")
            update()
        }
    }

    func update() {
        keys.forEach(HotKey.unregister)
        keys = []
        refused = []
        guard !isRecording else { return }
        for action in AppAction.allCases {
            guard let shortcut = self[action] else { continue }
            if let key = HotKey.register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers, action: action.perform) {
                keys.append(key)
            } else {
                refused.insert(action)
            }
        }
    }

    /// The name of whatever else in Taboret has these keys. Nil when they are free.
    func user(of keys: Shortcut, besides action: AppAction? = nil, window: WindowAction? = nil) -> String? {
        if let user = AppAction.allCases.first(where: { $0 != action && keys.isSameKeys(as: self[$0]) }) { return user.title }
        let plan = WindowManager.shared.plan
        return plan.user(of: keys, besides: window).map(plan.name)
    }

    /// For a button's tip: its name, with the keys when there are any.
    func tip(_ title: String, _ action: AppAction) -> String { self[action].map { "\(title) (\($0.label))" } ?? title }
}

// MARK: Rows

/// An action with the keys that do it.
struct AppShortcutRow: View {
    let action: AppAction
    /// On its own tab the row is only called "Shortcut".
    var title: String?
    private let shortcuts = Shortcuts.shared

    var body: some View {
        HStack(alignment: .top) {
            Text(title ?? action.title).font(.callout).lineLimit(1).frame(height: 26)
            Spacer(minLength: 4)
            ShortcutField(name: action.title, shortcut: shortcuts[action], isRefused: shortcuts.refused.contains(action)) { new in
                if let new, let user = shortcuts.user(of: new, besides: action) { return "\(new.label) is already used by \(user)" }
                shortcuts[action] = new
                return nil
            }
        }
        .help(action.help)
    }
}

struct WindowShortcutField: View {
    let action: WindowAction
    private let manager = WindowManager.shared

    var body: some View {
        ShortcutField(name: manager.plan.name(of: action), shortcut: manager.plan[shortcut: action], isRefused: manager.refused.contains(action)) { new in
            if let new, let user = Shortcuts.shared.user(of: new, window: action) { return "\(new.label) is already used by \(user)" }
            manager.plan[shortcut: action] = new
            return nil
        }
    }
}

/// Every shortcut Taboret has, in one place.
struct ShortcutSettings: View {
    private let manager = WindowManager.shared

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                card("Colour", "paintpalette", [.pick, .pickSeveral, .board, .contrast])
                card("Clipboard", "list.clipboard", [.history])
                card("Taboret", "cabinet", [.cabinet, .renamer, .sound, .scroll, .island])
            }
            Card(title: "Windows", symbol: "macwindow.on.rectangle") {
                ForEach(manager.plan.actions, id: \.self) { action in
                    HStack(alignment: .top) {
                        Text(manager.plan.name(of: action)).font(.callout).lineLimit(1).frame(height: 26)
                        Spacer(minLength: 4)
                        WindowShortcutField(action: action)
                    }
                }
                if !manager.isOn {
                    Text("These work once the window manager is on.").font(.caption).foregroundStyle(.secondary)
                    Button("Turn On") { manager.isOn = true }
                }
            }
        }
        Text("They work in every app. Click one, then press the keys: Esc cancels, × leaves it empty.")
            .font(.caption).foregroundStyle(.secondary).padding(.leading, 6)
    }

    private func card(_ title: String, _ symbol: String, _ actions: [AppAction]) -> some View {
        Card(title: title, symbol: symbol) { ForEach(actions, id: \.self) { AppShortcutRow(action: $0) } }
    }
}
