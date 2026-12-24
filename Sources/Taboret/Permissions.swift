import AppKit
import EventKit
import Observation
import ServiceManagement
import SwiftUI

/// What macOS has to allow, which feature needs it, and where to change it.
enum Permission: String, CaseIterable {
    case accessibility = "Accessibility", pasteboard = "Paste from Other Apps", audio = "System Audio Recording"
    case automation = "Automation", calendars = "Calendars"

    var reason: String {
        switch self {
        case .accessibility: "Moving windows, smooth scrolling, and pausing from the island"
        case .pasteboard: "The clipboard history"
        case .audio: "The volume of each app"
        case .automation: "Pausing songs and showing covers in the island"
        case .calendars: "Your events in the island"
        }
    }

    private var pane: String {
        switch self {
        case .accessibility: "Privacy_Accessibility"
        case .pasteboard: "Privacy_Pasteboard"
        case .audio: "Privacy_AudioCapture"
        case .automation: "Privacy_Automation"
        case .calendars: "Privacy_Calendars"
        }
    }

    /// The name macOS's own tool knows it by.
    var service: String {
        switch self {
        case .accessibility: "Accessibility"
        case .pasteboard: "Pasteboard"
        case .audio: "AudioCapture"
        case .automation: "AppleEvents"
        case .calendars: "Calendar"
        }
    }

    /// Nil when macOS doesn't say, or hasn't asked yet.
    @MainActor var isAllowed: Bool? {
        switch self {
        case .accessibility: return Accessibility.shared.isGranted
        case .pasteboard:
            return switch NSPasteboard.general.accessBehavior {
            case .alwaysAllow: true
            case .alwaysDeny: false
            default: nil
            }
        case .calendars:
            return switch EKEventStore.authorizationStatus(for: .event) {
            case .fullAccess: true
            case .notDetermined: nil
            default: false
            }
        case .automation: return NowPlaying.shared.isRefused ? false : nil
        case .audio: return nil
        }
    }

    @MainActor func open() {
        if self == .accessibility { return Accessibility.shared.openSettings() }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

/// Which permissions Taboret may use. macOS has the last word on giving one, but Taboret can
/// stop using it by itself and hand it back.
@MainActor @Observable
final class Permissions {
    static let shared = Permissions()

    /// Nothing here for one never asked about.
    private var choices = UserDefaults.standard.dictionary(forKey: "permissions") as? [String: Bool] ?? [:]

    /// Turned off in the settings. Whatever needs it has to leave it alone.
    func isOff(_ permission: Permission) -> Bool { choices[permission.rawValue] == false }

    /// Something that needs it was turned on or used.
    func want(_ permission: Permission) { set(permission, true) }

    func isOn(_ permission: Permission) -> Bool {
        if isOff(permission) { return false }
        // macOS says nothing about sound, and little about the others until they are used.
        return permission.isAllowed ?? (choices[permission.rawValue] == true || (permission == .pasteboard && ClipStore.shared.isOn))
    }

    /// Wanted, and macOS hasn't agreed.
    func isBlocked(_ permission: Permission) -> Bool {
        guard permission.isAllowed == false else { return false }
        if let choice = choices[permission.rawValue] { return choice }
        return switch permission {
        case .accessibility: WindowManager.shared.isOn || MouseStore.shared.isOn
        case .pasteboard: ClipStore.shared.isOn
        case .calendars: Island.shared.showsCalendar
        // Refused means it was tried.
        case .automation, .audio: true
        }
    }

    func turnOn(_ permission: Permission) {
        want(permission)
        switch permission {
        case .accessibility: Accessibility.shared.request()
        case .pasteboard: ClipStore.shared.isOn = true
        case .audio: break
        case .automation: NowPlaying.shared.checkControls()
        case .calendars:
            Island.shared.showsCalendar = true
            AgendaStore.shared.ask()
        }
    }

    func turnOff(_ permission: Permission) {
        set(permission, false)
        // Let go first: macOS can stall the mouse if the wheel is still held when the permission goes.
        switch permission {
        case .accessibility: Accessibility.shared.letGo()
        case .pasteboard: ClipStore.shared.isOn = false
        case .audio: SoundStore.shared.letGo()
        case .automation: NowPlaying.shared.letGoOfControls()
        case .calendars: Island.shared.showsCalendar = false
        }
        Task { await handBack(permission) }
    }

    private func set(_ permission: Permission, _ choice: Bool) {
        guard choices[permission.rawValue] != choice else { return }
        choices[permission.rawValue] = choice
        UserDefaults.standard.set(choices, forKey: "permissions")
    }

    /// An app may reset its own permissions, with macOS's tool for it. The next use asks again.
    private func handBack(_ permission: Permission) async {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let service = permission.service
        let done = await Task.detached {
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/tccutil")
            process.arguments = ["reset", service, id]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do { try process.run() } catch { return false }
            process.waitUntilExit()
            return process.terminationStatus == 0
        }.value
        if !done { Store.shared.problem = "Taboret no longer uses \(permission.rawValue), but macOS still lists it as allowed. You can remove it in System Settings." }
    }
}

/// Every permission with its switch.
struct PermissionList: View {
    private let permissions = Permissions.shared
    /// Changes when Taboret comes back to the front, since the answer is given elsewhere.
    @State private var checked = Date()

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Permission.allCases, id: \.self) { permission in
                let isBlocked = permissions.isBlocked(permission)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(permission.rawValue).font(.callout)
                        Text(isBlocked ? "macOS hasn’t allowed it yet." : permission.reason)
                            .font(.caption).foregroundStyle(isBlocked ? Brand.red : .secondary)
                    }
                    Spacer()
                    if isBlocked {
                        Button("Allow…") { permission.open() }.accessibilityLabel("Allow \(permission.rawValue) in System Settings")
                    } else if permission.isAllowed == nil, !permissions.isOff(permission) {
                        Text(permissions.isOn(permission) ? "Asked when needed" : "Not used yet").font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle(permission.rawValue, isOn: Binding(
                        get: { permissions.isOn(permission) || isBlocked },
                        set: { $0 ? permissions.turnOn(permission) : permissions.turnOff(permission) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Brand.red)
                }
            }
        }
        .id(checked)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Accessibility.shared.refresh()
            checked = Date()
        }
    }
}

/// macOS keeps the list of what opens at login, so it is asked, never remembered here.
struct LoginSwitch: View {
    @State private var isOn = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SwitchRow(title: "Open Taboret at login", isOn: Binding(get: { isOn }, set: { change($0) }))
            if let problem { Text(problem).font(.caption).foregroundStyle(Brand.red).fixedSize(horizontal: false, vertical: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isOn = SMAppService.mainApp.status == .enabled
        }
    }

    private func change(_ wanted: Bool) {
        problem = nil
        do {
            try wanted ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
        } catch { problem = "macOS didn’t accept it: \(error.localizedDescription)" }
        if SMAppService.mainApp.status == .requiresApproval {
            problem = "Allow Taboret in System Settings, General, Login Items."
            SMAppService.openSystemSettingsLoginItems()
        }
        isOn = SMAppService.mainApp.status == .enabled
    }
}
