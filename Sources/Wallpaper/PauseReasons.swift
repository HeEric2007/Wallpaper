/// Why playback is stopped. It runs only when this is empty.
struct PauseReasons: OptionSet {
    let rawValue: Int
    static let user = PauseReasons(rawValue: 1 << 0)
    static let hidden = PauseReasons(rawValue: 1 << 1)
    static let away = PauseReasons(rawValue: 1 << 2)

    /// What the menu says, for the reasons worth explaining.
    var statusText: String? {
        if contains(.user) { return "Paused" }
        return nil
    }
}
