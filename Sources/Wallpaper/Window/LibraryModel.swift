import ServiceManagement
import SwiftUI
import WallpaperCore

/// What the window shows. Changes are saved to the shared settings, and the menu bar app acts on them.
@MainActor
final class LibraryModel: ObservableObject {
    @Published private(set) var items: [WallpaperItem] = []
    @Published private(set) var importing: [PendingImport] = []
    @Published private(set) var currentID: String?
    @Published private(set) var isPaused = false
    @Published private(set) var status: String?
    @Published var scaling: Scaling = .fill {
        didSet { if scaling != Settings.scaling { Settings.scaling = scaling; changed() } }
    }
    @Published var pausesOnBattery = false {
        didSet { if pausesOnBattery != Settings.pausesOnBattery { Settings.pausesOnBattery = pausesOnBattery; changed() } }
    }

    // What the window is asking about, if anything.
    @Published var isSettingUp = !Settings.hasFinishedSetup {
        didSet { if !isSettingUp { Settings.hasFinishedSetup = true } }
    }
    @Published var isChoosingFiles = false
    @Published var renaming: WallpaperItem?
    @Published var removing: WallpaperItem?
    @Published var failure: Failure?

    struct Failure {
        let title: String
        let message: String
    }

    struct PendingImport: Identifiable {
        let id = UUID()
        let url: URL
        var name: String { url.deletingPathExtension().lastPathComponent }
    }

    /// Set while the app is waiting for imports before it quits.
    var onImportsFinished: (() -> Void)?

    private let library: WallpaperLibrary?
    private var power: PowerMonitor?
    private let stills = NSCache<NSString, CGImage>()

    var current: WallpaperItem? { items.first { $0.id == currentID } }

    init() {
        library = try? WallpaperLibrary.standard()
        if library == nil {
            failure = Failure(title: "Your wallpapers couldn’t be opened", message: "Check that your disk isn’t full, then open Wallpaper again.")
        }
        power = PowerMonitor { [weak self] in self?.reload() }
        AppMessage.changed.observe { [weak self] in self?.reload() }
        reload()
    }

    func reload() {
        items = library?.items().reversed() ?? []
        currentID = Settings.currentID
        isPaused = Settings.isPaused
        scaling = Settings.scaling
        pausesOnBattery = Settings.pausesOnBattery
        var reasons: PauseReasons = []
        if isPaused { reasons.insert(.user) }
        if PowerMonitor.isLowPowerMode { reasons.insert(.lowPowerMode) }
        if pausesOnBattery && PowerMonitor.isOnBattery { reasons.insert(.battery) }
        status = reasons.statusText
    }

    private func changed() {
        AppMessage.changed.post()
        reload()
    }

    // MARK: Actions

    func select(_ item: WallpaperItem?) {
        Settings.currentID = item?.id
        Settings.isPaused = false
        changed()
    }

    func finishSetup(_ choices: SetupChoices?) {
        isSettingUp = false
        guard let choices else { return }
        if choices.keepsWindowsInPlace { DesktopClick.movesWindows = false }
        if choices.opensAtLogin { try? SMAppService.mainApp.register() } // Settings shows whether it worked
        Task {
            // In the background, because macOS may stop to ask for permission.
            let problems = await Task.detached {
                var problems: [String] = []
                if choices.addsShortcut {
                    do { try DesktopShortcut.add() } catch { problems.append("Desktop shortcut: \(error.localizedDescription)") }
                }
                if choices.trashesInstaller {
                    do { try Installer.ejectAndTrash() } catch { problems.append("Installer: \(error.localizedDescription)") }
                }
                return problems
            }.value
            if !problems.isEmpty {
                failure = Failure(title: "Setup couldn’t finish everything", message: problems.joined(separator: "\n"))
            }
        }
    }

    func togglePause() {
        Settings.isPaused.toggle()
        changed()
    }

    func rename(_ item: WallpaperItem, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do { try library?.rename(id: item.id, to: name) } catch {
            failure = Failure(title: "“\(item.name)” couldn’t be renamed", message: error.localizedDescription)
        }
        changed()
    }

    func remove(_ item: WallpaperItem) {
        if Settings.currentID == item.id { Settings.currentID = nil }
        library?.remove(id: item.id)
        changed()
    }

    /// Converts GIFs one at a time, then shows the last one on the desktop.
    func add(_ urls: [URL]) {
        guard let library, !urls.isEmpty else { return }
        let pending = urls.map(PendingImport.init)
        let size = ImportHelper.screenPixelSize
        let previous = queue
        importing += pending
        queue = Task {
            await previous?.value
            var added: WallpaperItem?
            var failures: [String] = []
            for job in pending {
                let result = await Task.detached(priority: .userInitiated) {
                    Result { try library.add(gif: job.url, maxPixelSize: size) }
                }.value
                importing.removeAll { $0.id == job.id }
                switch result {
                case .success(let item): added = item
                case .failure(let error): failures.append("\(job.url.lastPathComponent): \(error.localizedDescription)")
                }
                reload()
            }
            if let added { select(added) }
            if !failures.isEmpty {
                failure = Failure(title: failures.count == 1 ? "A GIF couldn’t be added" : "Some GIFs couldn’t be added",
                                  message: failures.joined(separator: "\n"))
            }
            if importing.isEmpty { onImportsFinished?() }
        }
    }
    private var queue: Task<Void, Never>?

    // MARK: Images

    func frames(for item: WallpaperItem) -> URL? { library?.frames(for: item.id) }

    func still(for item: WallpaperItem) async -> CGImage? {
        if let cached = stills.object(forKey: item.id as NSString) { return cached }
        guard let url = frames(for: item) else { return nil }
        let image = await Task.detached(priority: .userInitiated) {
            try? FramePlayer(file: FrameFile(url: url)).stillImage(minSide: 320)
        }.value
        if let image { stills.setObject(image, forKey: item.id as NSString) }
        return image
    }
}
