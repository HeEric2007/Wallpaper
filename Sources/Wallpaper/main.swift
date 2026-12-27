import AppKit

// One executable, three jobs: the menu bar app, its window, and the GIF importer.
// The last two run as separate processes so their memory is returned when they finish.
let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case ImportHelper.flag:
    ImportHelper.run(Array(arguments.dropFirst()))
case WindowLauncher.flag:
    WallpaperWindowApp.main()
default:
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
