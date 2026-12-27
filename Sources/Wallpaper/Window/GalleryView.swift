import SwiftUI
import UniformTypeIdentifiers
import WallpaperCore

struct GalleryView: View {
    @ObservedObject var model: LibraryModel
    @State private var isDropTarget = false
    @State private var newName = ""

    var body: some View {
        ZStack { // not Group: alerts must survive the switch from the empty state
            if model.items.isEmpty && model.importing.isEmpty {
                EmptyLibraryView { model.isChoosingFiles = true }
            } else {
                library
            }
        }
        .frame(minWidth: 560, minHeight: 440)
        .overlay { if isDropTarget { DropHighlight() } }
        .onDrop(of: [.fileURL, .gif], isTargeted: $isDropTarget, perform: drop)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                SettingsButton()
                Button { model.isChoosingFiles = true } label: { Label("Add GIFs", systemImage: "plus") }
                    .help("Add GIFs from your Mac")
            }
        }
        .sheet(isPresented: $model.isSettingUp) { SetupView { model.isSettingUp = false } }
        .fileImporter(isPresented: $model.isChoosingFiles, allowedContentTypes: [.gif], allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { model.add(urls) }
        }
        .alert("Rename Wallpaper", isPresented: isPresent($model.renaming), presenting: model.renaming) { item in
            TextField("Name", text: $newName)
            Button("Rename") { model.rename(item, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: model.renaming) { if let item = $0 { newName = item.name } }
        .alert("Remove “\(model.removing?.name ?? "")”?", isPresented: isPresent($model.removing), presenting: model.removing) { item in
            Button("Remove", role: .destructive) { model.remove(item) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It will be removed from Wallpaper. Your original GIF file won’t be deleted.")
        }
        .alert(model.failure?.title ?? "", isPresented: isPresent($model.failure), presenting: model.failure) { _ in
            Button("OK") {}
        } message: { Text($0.message) }
    }

    private var library: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                NowPlayingView(model: model)
                Text("Your GIFs").font(.headline).accessibilityAddTraits(.isHeader)
                    .padding(.bottom, -12)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 240), spacing: 16)], spacing: 16) {
                    ForEach(model.importing) { ImportingCard(name: $0.name) }
                    ForEach(model.items) { WallpaperCard(item: $0, model: model) }
                }
                .animation(.default, value: model.items.map(\.id))
            }
            .padding(20)
        }
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        Task { @MainActor in
            var urls: [URL] = []
            for provider in providers {
                if let url = await provider.droppedGIF() { urls.append(url) }
            }
            model.add(urls)
        }
        return true
    }

    private func isPresent<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding { value.wrappedValue != nil } set: { if !$0 { value.wrappedValue = nil } }
    }
}

// MARK: - Top of the window

/// The current wallpaper with its controls, laid out like Wallpaper in System Settings.
private struct NowPlayingView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var screenShape: CGFloat {
        guard let size = NSScreen.main?.frame.size, size.height > 0 else { return 1.6 }
        return min(max(size.width / size.height, 1.2), 2.4)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            preview
                .aspectRatio(screenShape, contentMode: .fit)
                .frame(minWidth: 190, idealWidth: 256, maxWidth: 256)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.current?.name ?? "No Wallpaper Selected")
                        .font(.title2.weight(.semibold)).lineLimit(2)
                    Text(statusText).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if model.current != nil {
                    Picker("Scaling", selection: $model.scaling) {
                        ForEach(Scaling.allCases, id: \.self) { Text($0.title) }
                    }
                    .fixedSize()
                    HStack {
                        Button { model.togglePause() } label: {
                            Label(model.isPaused ? "Resume" : "Pause", systemImage: model.isPaused ? "play.fill" : "pause.fill")
                        }
                        Button("Turn Off") { model.select(nil) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder private var preview: some View {
        if let item = model.current, let url = model.frames(for: item) {
            AnimatedPreview(url: url, scaling: model.scaling, isPlaying: model.status == nil && !reduceMotion)
        } else {
            ZStack {
                Rectangle().fill(.quaternary)
                Image(systemName: "photo").font(.largeTitle).foregroundStyle(.tertiary)
            }
            .accessibilityHidden(true)
        }
    }

    private var statusText: String {
        if model.current == nil { return "Choose a GIF below to play it on your desktop." }
        return model.status ?? "Playing on your desktop. It keeps playing when you close this window."
    }
}

// MARK: - Grid

private struct WallpaperCard: View {
    let item: WallpaperItem
    @ObservedObject var model: LibraryModel
    @State private var still: CGImage?
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isCurrent: Bool { item.id == model.currentID }

    var body: some View {
        VStack(spacing: 6) {
            Button { model.select(item) } label: { picture }
                .buttonStyle(.plain)
                .help("Use “\(item.name)” as your wallpaper")
                .accessibilityLabel(item.name)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
                .overlay(alignment: .topTrailing) {
                    Menu { actions } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.button).menuIndicator(.hidden).controlSize(.small).fixedSize()
                        .padding(8)
                        .opacity(isHovering ? 1 : 0)
                        .accessibilityLabel("Actions for \(item.name)")
                }
            Text(item.name).lineLimit(1).truncationMode(.middle)
                .fontWeight(isCurrent ? .semibold : .regular)
                .accessibilityHidden(true)
        }
        .onHover { isHovering = $0 }
        .contextMenu { actions }
        .task { still = await model.still(for: item) }
    }

    private var picture: some View {
        Color.clear
            .aspectRatio(1.6, contentMode: .fit)
            .overlay {
                if let still {
                    Image(decorative: still, scale: 1).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .overlay {
                if isHovering, !reduceMotion, let url = model.frames(for: item) { AnimatedPreview(url: url) }
            }
            .cardShape(selected: isCurrent)
            .overlay(alignment: .bottomTrailing) {
                if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette).foregroundStyle(.white, Color.accentColor)
                        .font(.title2).padding(8)
                }
            }
            .contentShape(Rectangle())
    }

    @ViewBuilder private var actions: some View {
        Button("Use as Wallpaper") { model.select(item) }.disabled(isCurrent)
        Button("Rename…") { model.renaming = item }
        Divider()
        Button("Remove…", role: .destructive) { model.removing = item }
    }
}

private struct ImportingCard: View {
    let name: String

    var body: some View {
        VStack(spacing: 6) {
            Rectangle().fill(.quaternary)
                .aspectRatio(1.6, contentMode: .fit)
                .overlay { ProgressView().controlSize(.small) }
                .cardShape(selected: false)
            Text("Adding \(name)…").lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Adding \(name)")
    }
}

private extension View {
    /// Rounded picture with a ring, set slightly outside it, when selected.
    func cardShape(selected: Bool) -> some View {
        clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator))
            .padding(4)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 3)
                }
            }
    }
}

// MARK: - Empty and drop states

private struct EmptyLibraryView: View {
    let choose: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.badge.plus").font(.system(size: 52)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Add Your First GIF").font(.title.weight(.semibold))
            Text("Drag a GIF here, or choose one from your Mac.\nIt plays on your desktop, behind your icons and windows.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Choose GIFs…", action: choose)
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                .padding(.top, 8)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct DropHighlight: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                Label("Drop to Add", systemImage: "plus.circle.fill")
                    .font(.title2.weight(.semibold)).padding(.horizontal, 20).padding(.vertical, 12)
                    .background(.regularMaterial, in: Capsule())
            }
            .padding(8)
            .allowsHitTesting(false)
    }
}

private extension NSItemProvider {
    /// A dropped file, or a temporary copy of a GIF dragged from a web page.
    func droppedGIF() async -> URL? {
        if hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            return await withCheckedContinuation { done in
                _ = loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) }
            }
        }
        return await withCheckedContinuation { done in
            _ = loadFileRepresentation(forTypeIdentifier: UTType.gif.identifier) { url, _ in
                guard let url else { return done.resume(returning: nil) }
                // The system deletes its copy when this closure returns.
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                let copy = folder.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                    done.resume(returning: copy)
                } catch { done.resume(returning: nil) }
            }
        }
    }
}
