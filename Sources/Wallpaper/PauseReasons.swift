/// Why playback is stopped. It runs only when this is empty.
struct PauseReasons: OptionSet {
    let rawValue: Int
    static let user = PauseReasons(rawValue: 1 << 0)
    static let hidden = PauseReasons(rawValue: 1 << 1)
    static let away = PauseReasons(rawValue: 1 << 2)
    static let lowPowerMode = PauseReasons(rawValue: 1 << 3)
    static let battery = PauseReasons(rawValue: 1 << 4)

    /// What the menu says, for the reasons worth explaining.
    var statusText: String? {
        if contains(.user) { return "Paused" }
        if contains(.lowPowerMode) { return "Paused: Low Power Mode" }
        if contains(.battery) { return "Paused: On Battery" }
        return nil
    }
}
