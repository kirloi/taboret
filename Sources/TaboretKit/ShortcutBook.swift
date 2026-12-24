/// The shortcuts someone chose, by action. One with nothing here has the keys it came with;
/// one that was emptied is kept as empty, so its first keys don't come back.
public struct ShortcutBook: Codable, Equatable, Sendable {
    private var chosen: [String: Shortcut?] = [:]

    public init() {}

    public subscript(_ action: String, standard standard: Shortcut?) -> Shortcut? {
        get { chosen[action] ?? standard }
        set { chosen[action] = .some(newValue) }
    }
}
