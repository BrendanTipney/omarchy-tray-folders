# Tray Folders

Omarchy's system tray, with folders. Put tray icons and bar widgets into a folder, hover it, and they rise out of the bar in a column.

![Folders open above the bar, and the panel for arranging them](preview.png)

- **Folders for anything in the tray:** app icons and the bar widgets in the tray section. Clicks go through to the real icon, and panels open from the folder.
- **Two looks:** a list with names, or a minimal strip of icons as wide as the bar is tall. The strip continues the bar: same wallpaper behind it, and the border of the window it cuts into.
- **40 folder icons**, and any name you like.
- **Labels on hover**, for folders and for the icons in a minimal strip.
- Everything the stock tray does, including pinning and hiding.

## Install

Needs Omarchy 4.6 or later.

```bash
omarchy plugin add https://github.com/BrendanTipney/omarchy-tray-folders.git --enable
```

It takes the place of the stock tray, in the same spot and with the same pinned and hidden icons. If you're asked where to put it, choose the section your tray is in now.

## Use

1. Click the tray's arrow to open its panel.
2. Choose **New folder**.
3. Use the folder button beside an icon to put it in a folder.

In the same panel, click a folder's icon to change it, click the pencil to rename it, and tick **Minimal folders (icons only)** for the strip.

Your folders are saved in the tray's entry in `~/.config/omarchy/shell.json`.

## Update

```bash
omarchy plugin update nullmoniker.tray
omarchy-restart-shell
```

## Remove

```bash
omarchy plugin remove nullmoniker.tray
```

The stock tray comes back in its place.

## Dependencies

None beyond Omarchy itself. The plugin makes no network requests. For the minimal strip it runs `hyprctl` and `jq` to read window positions and border colours, and looks up the current wallpaper's path.

## Known limits

- The minimal strip is for horizontal bars. On a vertical bar, folders open as the list with names. Vertical bars have had little testing.
- With a transparent bar over a video wallpaper, the strip uses a solid colour.
- The strip's border uses the first colour of a gradient border, and doesn't follow rounded window corners.

## Licence

MIT. Based on the system tray in [Omarchy](https://github.com/omacom/omarchy), © Omacom Foundation. See [LICENSE](LICENSE).
