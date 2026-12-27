# Layout of the installer window, read by dmgbuild (see make-dmg.sh).
files = ["build/Wallpaper.app"]
symlinks = {"Applications": "/Applications"}
# No custom volume icon: with the app's icon, the opened installer looks like the app itself.
background = "scripts/dmg-background.tiff"
format = "UDZO"
window_rect = ((200, 160), (640, 448))  # the extra 28 points are the title bar
default_view = "icon-view"
show_toolbar = show_status_bar = show_sidebar = show_pathbar = show_tab_view = False
icon_size = 112
text_size = 13
icon_locations = {"Wallpaper.app": (170, 200), "Applications": (470, 200)}
