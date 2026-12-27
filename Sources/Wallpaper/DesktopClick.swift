import Foundation

/// The macOS setting "Click wallpaper to show desktop", in System Settings > Desktop & Dock.
///
/// It's on by default. Clicking the wallpaper then pushes every window aside and dims the edges of
/// the screen, which people easily mistake for the wallpaper being the wrong size.
/// Only change it when someone asks for that.
enum DesktopClick {
    private static let domain = "com.apple.WindowManager" as CFString
    private static let key = "EnableStandardClickToShowDesktop" as CFString

    /// The setting arrived in macOS 14.
    static var isSupported: Bool {
        if #available(macOS 14, *) { return true } else { return false }
    }

    static var movesWindows: Bool {
        get {
            CFPreferencesAppSynchronize(domain)
            return CFPreferencesCopyAppValue(key, domain) as? Bool ?? true
        }
        set {
            CFPreferencesSetAppValue(key, newValue as CFBoolean, domain)
            CFPreferencesAppSynchronize(domain) // takes effect right away
        }
    }
}
