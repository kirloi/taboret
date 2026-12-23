import Carbon.HIToolbox

/// System-wide shortcuts. Carbon's hot keys need no Accessibility permission,
/// because the app is told only about its own combinations.
@MainActor
enum HotKey {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false

    /// False when another app already owns the combination.
    static func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) -> Bool {
        install()
        let id = UInt32(actions.count + 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                                         EventHotKeyID(signature: 0x5442_5254 /* TBRT */, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else { return false }
        actions[id] = action
        return true
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            // Carbon calls this on the main thread.
            MainActor.assumeIsolated { HotKey.actions[key.id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
