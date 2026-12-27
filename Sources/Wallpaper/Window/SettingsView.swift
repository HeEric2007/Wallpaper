import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: LibraryModel
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginProblem: String?
    @State private var keepsWindowsInPlace = !DesktopClick.movesWindows

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: Binding { opensAtLogin } set: { setOpensAtLogin($0) })
                if let loginProblem { Text(loginProblem).font(.callout).foregroundStyle(.secondary) }
            }
            if DesktopClick.isSupported {
                Section {
                    Toggle("Keep windows in place when clicking the wallpaper", isOn: Binding { keepsWindowsInPlace } set: {
                        DesktopClick.movesWindows = !$0
                        keepsWindowsInPlace = $0
                    })
                } footer: {
                    Text("This is the “Click wallpaper to show desktop” setting in Desktop & Dock.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Pause while on battery", isOn: $model.pausesOnBattery)
            } footer: {
                Text("Wallpaper always pauses when windows cover your desktop, your display is off, or Low Power Mode is on.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Either one may have been changed in System Settings.
            opensAtLogin = SMAppService.mainApp.status == .enabled
            keepsWindowsInPlace = !DesktopClick.movesWindows
        }
    }

    private func setOpensAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginProblem = nil
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            loginProblem = "This couldn’t be changed: \(error.localizedDescription)"
        }
        opensAtLogin = service.status == .enabled
        if enabled, service.status == .requiresApproval {
            loginProblem = "Allow Wallpaper in System Settings > General > Login Items to finish."
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

/// Opens Settings from the toolbar.
struct SettingsButton: View {
    var body: some View {
        Group {
            if #available(macOS 14, *) {
                SettingsLink { label }
            } else {
                Button { NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil) } label: { label }
            }
        }
        .help("Settings")
    }

    private var label: some View { Label("Settings", systemImage: "gearshape") }
}
