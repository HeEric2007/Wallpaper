import QuartzCore
import Foundation

/// Choices that survive a restart.
enum Settings {
    private static let defaults = UserDefaults.standard

    static var currentID: String? {
        get { defaults.string(forKey: "currentID") }
        set { defaults.set(newValue, forKey: "currentID") }
    }
    static var isPaused: Bool {
        get { defaults.bool(forKey: "isPaused") }
        set { defaults.set(newValue, forKey: "isPaused") }
    }
    static var pausesOnBattery: Bool {
        get { defaults.bool(forKey: "pausesOnBattery") }
        set { defaults.set(newValue, forKey: "pausesOnBattery") }
    }
}
