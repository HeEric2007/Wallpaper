# Wallpaper

Use your own GIFs as animated wallpaper on macOS, at almost no cost.

Wallpaper lives in the menu bar. There are no accounts, no network access and no dependencies.

## Install

You need macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/HeEric2007/Wallpaper.git
cd Wallpaper
./scripts/build-app.sh
cp -R build/Wallpaper.app /Applications/
open /Applications/Wallpaper.app
```

## Use

- **Add a GIF:** choose **Add GIF…** from the menu bar icon, or drop GIFs onto the icon.
- **Switch:** pick any GIF from the menu.
- **Scaling:** Fill crops to cover the screen, Fit shows the whole GIF, Stretch distorts it to fit.
- **Pause on Battery** and **Open at Login** are in the same menu.

The same wallpaper plays on every display. Your original GIFs are never changed. Converted copies are
kept in `~/Library/Application Support/Wallpaper` and are often larger than the GIF itself.

## What it costs

Measured on an M1 MacBook with a 1080×1080, 25 fps GIF:

| | CPU (of one core) | Memory |
|---|---|---|
| Desktop visible | about 2% | about 20 MB |
| Desktop covered | 0% | about 16 MB |

Larger GIFs with more movement cost more.

## How it stays small

- **Convert once.** A GIF is unpacked a single time, in a helper process that exits and returns its
  memory. The result stores only the 16×16 tiles that change between frames.
- **Touch only what changed.** Playback alternates between two GPU-shared surfaces and updates just the
  changed tiles. The file is memory-mapped, so frames aren't held in the app's memory.
- **Decode once for all displays.** Every screen shows the same surface.
- **Stop when nobody's looking.** Playback pauses when windows cover the desktop, the display sleeps, the
  screen is locked, or Low Power Mode is on.
- **Skip what you can't notice.** Playback is capped at 30 fps, and GIFs are never stored larger than
  your screen needs.

## Develop

```sh
./scripts/test.sh
```

`Sources/WallpaperCore` holds the frame format, importer and player. `Sources/Wallpaper` is the app.
