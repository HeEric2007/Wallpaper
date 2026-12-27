import QuartzCore
import Foundation

enum Scaling: String, CaseIterable {
    case fill, fit, stretch

    var title: String {
        switch self {
        case .fill: return "Fill Screen"
        case .fit: return "Fit to Screen"
        case .stretch: return "Stretch to Fill Screen"
        }
    }
    var gravity: CALayerContentsGravity {
        switch self {
        case .fill: return .resizeAspectFill
        case .fit: return .resizeAspect
        case .stretch: return .resize
        }
    }
}

/// Choices that survive a restart.
enum Settings {
    private static let defaults = UserDefaults.standard

    static func synchronize() { defaults.synchronize() }

    static var currentID: String? {
        get { defaults.string(forKey: "currentID") }
        set { defaults.set(newValue, forKey: "currentID") }
    }
    static var isPaused: Bool {
        get { defaults.bool(forKey: "isPaused") }
        set { defaults.set(newValue, forKey: "isPaused") }
    }
    static var hasFinishedSetup: Bool {
        get { defaults.bool(forKey: "hasFinishedSetup") }
        set { defaults.set(newValue, forKey: "hasFinishedSetup") }
    }
    static var pausesOnBattery: Bool {
        get { defaults.bool(forKey: "pausesOnBattery") }
        set { defaults.set(newValue, forKey: "pausesOnBattery") }
    }
    static var scaling: Scaling {
        get { defaults.string(forKey: "scaling").flatMap(Scaling.init) ?? .fill }
        set { defaults.set(newValue.rawValue, forKey: "scaling") }
    }
}
