import AppKit
import EventKit
import ServiceManagement
import SwiftUI

/// What macOS has to allow, which feature needs it, and where to change it.
enum Permission: String, CaseIterable {
    case accessibility = "Accessibility", pasteboard = "Paste from Other Apps", audio = "System Audio Recording"
    case automation = "Automation", calendars = "Calendars"

    var reason: String {
        switch self {
        case .accessibility: "Windows, and smooth scrolling"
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

/// Every permission, whether it is given, and a way to its page.
struct PermissionList: View {
    /// Changes when Taboret comes back to the front, since the answer is given elsewhere.
    @State private var checked = Date()

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Permission.allCases, id: \.self) { permission in
                let isAllowed = permission.isAllowed
                HStack(spacing: 10) {
                    Image(systemName: isAllowed == true ? "checkmark.circle.fill" : isAllowed == false ? "xmark.circle" : "circle.dashed")
                        .foregroundStyle(isAllowed == false ? Brand.red : isAllowed == true ? Brand.ink : .secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(permission.rawValue).font(.callout)
                        Text(permission.reason).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(isAllowed == true ? "Allowed" : isAllowed == false ? "Not allowed" : "Asked when needed").font(.caption).foregroundStyle(.secondary)
                    Button("Open") { permission.open() }.accessibilityLabel("Open \(permission.rawValue) in System Settings")
                }
            }
        }
        .id(checked)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in checked = Date() }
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
