# Wallpaper

Turn any GIF into your Mac’s desktop wallpaper, at almost no cost to your battery or memory.

### [⬇ Download for Mac](https://heeric2007.github.io/Wallpaper/?download)

macOS 13 or later, Apple Silicon or Intel. Free, with no account and no tracking.

![The Wallpapers window, with a preview and controls at the top and a grid of GIFs below](docs/window.png)

## Install

1. Open the downloaded **Wallpaper.dmg** and double-click **Wallpaper**. macOS will block it the first time,
   because the app isn’t registered with Apple’s paid developer program. Click **Done**.
2. To allow it, open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**
   next to the message about Wallpaper. On macOS 13 or 14 you can instead Control-click the app and
   choose **Open**.
3. Click **Install**. Wallpaper goes in your Applications folder and opens by itself.

You can also drag Wallpaper onto the Applications folder, but then you need to open it from there yourself.

You only do this once. The first time it opens, Wallpaper offers to add a shortcut to your desktop, move the
installer to the Trash, and keep your windows in place when you click the wallpaper. You choose which.

If you’d rather not allow a blocked app, you can [build it yourself](#build-it-yourself).

## Use

- **Add GIFs:** drag them into the window, or click **+**. You can also drop them on the menu bar icon.
- **Change wallpaper:** click a GIF. Point at one to preview it.
- **Adjust it:** choose Fill, Fit or Stretch, pause it, or turn it off from the top of the window.
- **Rename or remove:** point at a GIF and click **⋯**, or Control-click it.
- **Close the window** whenever you like. The wallpaper keeps playing, and the menu bar icon brings
  the window back.
- **Settings (⌘,)** has Open at login, Keep windows in place, and Pause while on battery.

The same wallpaper plays on every display. Wallpaper keeps its own converted copies, so your original
GIFs are never changed and can be moved or deleted.

**If it looks frozen,** open the window to see why. It pauses while windows cover the desktop, while the
display is off or locked, and in Low Power Mode.

**If the edges of the screen go dark when you click the wallpaper,** that’s macOS showing the desktop. Turn on
**Keep windows in place** in Settings to stop it.

## What it costs

Measured on an M1 MacBook with a 1080×1080, 25 fps GIF:

| | CPU (of one core) | Memory |
|---|---|---|
| Desktop visible | 2–3% | about 20 MB |
| Desktop covered | 0% | about 16 MB |

Larger GIFs with more movement cost more. The window uses more memory while it’s open and gives it all
back when you close it.

## How it stays small

- **Convert once.** A GIF is unpacked a single time, then stored as only the 16×16 tiles that change
  between frames. The converted copy is often larger than the GIF.
- **Touch only what changed.** Playback alternates between two GPU-shared surfaces and updates just the
  changed tiles. The file is memory-mapped, so frames aren’t held in the app’s memory.
- **Decode once for all displays.** Every screen shows the same surface.
- **Stop when nobody’s looking,** and never play faster than 30 fps.
- **Keep the heavy parts separate.** The window and the importer run as their own processes, so the part
  that stays running is tiny.

## Build it yourself

You need only the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/HeEric2007/Wallpaper.git
cd Wallpaper
./scripts/build-app.sh --native
open build/Wallpaper.app
```

Run the tests with `./scripts/test.sh`, and make the installer with `./scripts/make-dmg.sh` (needs Python 3).

| Folder | What’s in it |
|---|---|
| `Sources/WallpaperCore` | Frame format, GIF importer, player and library |
| `Sources/Wallpaper` | Menu bar app and desktop windows |
| `Sources/Wallpaper/Window` | The Wallpapers window and Settings |
