import ServiceManagement
import SwiftUI

/// Shown once, the first time the window opens. Nothing changes until Continue is clicked.
struct SetupView: View {
    let finish: () -> Void
    @State private var keepsWindowsInPlace = true
    @State private var opensAtLogin = false
    private let offersClickSetting = DesktopClick.isSupported && DesktopClick.movesWindows

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                Text("Welcome to Wallpaper").font(.title.weight(.semibold))
                Text("Choose how it should work on your Mac.").foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                if offersClickSetting {
                    option("Keep windows in place", isOn: $keepsWindowsInPlace,
                           detail: "Normally, clicking the wallpaper moves your windows away and darkens the edges of the screen. This changes that macOS setting.")
                    Divider().padding(.horizontal, 14)
                }
                option("Open at login", isOn: $opensAtLogin,
                       detail: "Your wallpaper starts by itself when you turn on your Mac.")
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("You can change these later in Settings.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Skip", action: finish).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Continue", action: apply).keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 440)
    }

    private func option(_ title: String, isOn: Binding<Bool>, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .padding(14)
    }

    private func apply() {
        if offersClickSetting && keepsWindowsInPlace { DesktopClick.movesWindows = false }
        if opensAtLogin { try? SMAppService.mainApp.register() } // Settings shows whether it worked
        finish()
    }
}
