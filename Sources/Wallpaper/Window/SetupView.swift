import SwiftUI

/// Shown once, the first time the window opens. Nothing changes until Continue is clicked.
struct SetupView: View {
    /// Called with what to set up, or nil if it was skipped.
    let finish: (SetupChoices?) -> Void
    @State private var choices = SetupChoices()
    @State private var offersClickSetting = DesktopClick.isSupported && DesktopClick.movesWindows
    @State private var offersTrashingInstaller = Installer.isOpen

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
                    option("Keep windows in place", isOn: $choices.keepsWindowsInPlace,
                           detail: "Normally, clicking the wallpaper moves your windows away and darkens the edges of the screen. This changes that macOS setting.")
                    Divider().padding(.horizontal, 14)
                }
                option("Add a shortcut to the desktop", isOn: $choices.addsShortcut,
                       detail: "The app itself stays in your Applications folder.")
                if offersTrashingInstaller {
                    Divider().padding(.horizontal, 14)
                    option("Move the installer to the Trash", isOn: $choices.trashesInstaller,
                           detail: "Wallpaper is installed, so you don’t need it anymore.")
                }
                Divider().padding(.horizontal, 14)
                option("Open at login", isOn: $choices.opensAtLogin,
                       detail: "Your wallpaper starts when you turn on your Mac.")
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("macOS may ask for permission to use your Desktop or Downloads folder.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("Skip") { finish(nil) }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Continue") { finish(offered) }.keyboardShortcut(.defaultAction)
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

    /// Leaves out choices that weren't shown.
    private var offered: SetupChoices {
        var offered = choices
        offered.keepsWindowsInPlace = choices.keepsWindowsInPlace && offersClickSetting
        offered.trashesInstaller = choices.trashesInstaller && offersTrashingInstaller
        return offered
    }
}

struct SetupChoices {
    var keepsWindowsInPlace = true
    var addsShortcut = true
    var trashesInstaller = true
    var opensAtLogin = false
}
