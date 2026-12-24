# Security

Report a problem privately to security@kernlux.com. Please do not open a public issue for a vulnerability.

## What this plugin does on your computer

- Network: nothing in the background, ever. One connection is possible, and only on your click: the Refresh button,
  shown only when the Omarchy Store desktop app is not installed, fetches `https://omarchystore.com/catalog.json`
  (https only, no redirects, at most 8 MiB, 40 seconds). That file is a list of apps and themes: data, never code.
  It is saved in `~/.cache/omarchy-store-plugin/` and then read through the same size limit and checks as every
  other catalog; anything that is not a valid catalog is ignored. No pictures or scripts are ever fetched. A store
  page opens in your own browser only when you click it.
- Privileges: none. It never asks for your password or admin rights. No hooks, no services, and nothing runs while the mini store is closed (while it is open, the shelves take turns every few seconds: an animation inside the panel that starts nothing).
- Processes it starts:
  - `pacman -Qu` (read-only) when the widget loads, when you open the mini store, and when pacman's log changes;
  - on your click, the Omarchy Store desktop app (or your browser at omarchystore.com when the app is not installed);
  - while the mini store is open: `pacman -Qq`, a read-only list of the packages on this computer, and a fixed
    script that lists the names of your theme folders and the theme in use (no network, no privileges);
  - on your click of "Apply to desktop": Omarchy's own `omarchy-theme-set` with the checked folder name of a theme
    that is already on this computer;
  - while the Screensavers tab is open: a fixed read-only listing (Omarchy's screensaver switch, the first 4 KiB of
    its text, the plugin folders and the first 32 bytes of each `preview.png`, `omarchy-plugin-list --json`);
  - on your click on a screensaver: Omarchy's own `omarchy-plugin-enable` / `omarchy-plugin-disable` with checked
    ids, or `omarchy-toggle-screensaver`; on "Preview" `omarchy-launch-screensaver force`; on "Settings"
    `omarchy-shell shell summon <id>`;
  - while "My themes" is open: a fixed read-only listing of your theme folders and the names of the picture files
    in them, with each file's first 32 bytes (shell built-ins, `find`, `head -c 32`, `od`; nothing is changed or
    sent anywhere);
  - on your click of a picture's button in My themes: Omarchy's own `omarchy-theme-set` (when the theme is not the
    one in use) and `omarchy-theme-bg-set`, with a checked theme folder name and a checked picture file name;
  - on your second click of "Remove theme" (the first click only asks): Omarchy's own `omarchy-theme-remove` with
    the checked folder name. It is offered only for a real folder among your own themes, never for a theme that
    comes with Omarchy, a linked folder, or the theme in use; the script checks that again before it runs;
  - on your click of "Check for update": one `curl` call for a 4 KiB data file with the newest version number (one
    fixed https address at raw.githubusercontent.com, no redirects, nothing saved). It is read as a version number
    and nothing else; no code is fetched, and nothing is installed;
  - on your click of "Update now" (shown only after "Check for update" found a newer version): Omarchy's own
    floating terminal with one fixed line. It prints the commands and waits for Enter, runs Omarchy's own updater
    (`omarchy plugin update kernlux.omarchy-store --yes`), waits for Enter again and runs `omarchy restart shell`.
    Nothing runs before your Enter, nothing runs hidden, and no password is asked for;
  - on your click of "Restart the bar now" (shown after the plugin was updated): `omarchy-restart-shell`. The
    plugin never downloads or pulls code itself and never updates on its own;
  - on your second click of "Turn this plugin off" in the right-click menu (the first click only asks): Omarchy's
    own `omarchy-plugin-disable` with this plugin's own fixed id. No file is deleted and no setting is written by
    the plugin; `omarchy plugin enable kernlux.omarchy-store` turns it on again;
  - on your click of Refresh: the one `curl` call described above;
  - Remove is never offered for an app that is part of Omarchy (read from Omarchy's own package lists and the
    catalog's source field). If those lists cannot be read, no Remove button is shown at all.
  - when an installed app's page is open and the desktop app offers it: `omarchy-store-desktop --can-remove <id>`,
    a question answered by exit code only. Remove is shown only after the desktop app said yes for that app.
  - on your click of Install, Update or Remove: the Omarchy Store desktop app with that app's checked id. The
    desktop app does the work, after its own safety check, in your own terminal.
  - on your click, `xdg-open` with one checked omarchystore.com address, or with one of eleven fixed addresses
    (six store pages, five community channels) listed in `Model.js`.
- Files it reads: the store catalog (the app's local copy, the one Refresh fetched, or the one shipped here), the
  shipped icons, screenshots and theme dates, the names of your theme folders, in My themes the picture files
  inside those folders (drawn as thumbnails: JPEGs at reduced size, other kinds only when their header says at most 20 million pixels,
  files over about 40 MB never), the desktop
  app's hand-off list, Omarchy's package lists, the shell's language setting, and whether the store app's launcher
  exists. Everything read is validated and drawn as plain text, never as markup.
- Size limits before reading: a file that does not ship with this plugin is passed through `head -c` with a fixed
  limit for its kind (catalog 8 MiB, package list 256 KiB, hand-off list 2 KiB, language 64 bytes) and must be a
  regular file. The limit applies before the content reaches the shell; an oversized file is refused whole and the
  shipped catalog is used instead.
- Files it writes: one, and only when you click Refresh: `~/.cache/omarchy-store-plugin/catalog.json`. Your look,
  its shade or theme, your language, the sort order and your saved and recently viewed entries are saved by the
  shell in its own settings.

`node tests/selfcheck.js` checks these rules against the source.
