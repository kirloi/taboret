import Carbon.HIToolbox

/// System-wide shortcuts. Carbon's hot keys need no Accessibility permission,
/// because the app is told only about its own combinations.
@MainActor
enum HotKey {
    private static var active: [UInt32: (ref: EventHotKeyRef, action: () -> Void)] = [:]
    private static var next: UInt32 = 1
    private static var installed = false

    /// Nil when another app already owns the combination. Keep the number to unregister.
    @discardableResult
    static func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) -> UInt32? {
        install()
        let id = next
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers),
                                         EventHotKeyID(signature: 0x5442_5254 /* TBRT */, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return nil }
        next += 1
        active[id] = (ref, action)
        return id
    }

    static func unregister(_ id: UInt32) {
        if let key = active.removeValue(forKey: id) { UnregisterEventHotKey(key.ref) }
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
            MainActor.assumeIsolated { HotKey.active[key.id]?.action() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
