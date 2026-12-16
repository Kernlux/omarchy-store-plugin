# Security

Report a problem privately to security@kernlux.com. Please do not open a public issue for a vulnerability.

## What this plugin does on your computer

- Network: none. It never connects anywhere. A store page opens in your own browser only when you click it.
- Privileges: none. It never asks for your password or admin rights. No hooks, no services, no timers, nothing on a schedule.
- Processes it starts:
  - `pacman -Qu` (read-only) when the widget loads, when you open the mini store, and when pacman's log changes;
  - on your click, the Omarchy Store desktop app (or your browser at omarchystore.com when the app is not installed);
  - while the mini store is open, and only when the desktop app takes hand-offs: `pacman -Qq`, a read-only list of
    the packages on this computer (no network, no privileges).
  - Remove is never offered for an app that is part of Omarchy (read from Omarchy's own package lists and the
    catalog's source field). If those lists cannot be read, no Remove button is shown at all.
  - when an installed app's page is open and the desktop app offers it: `omarchy-store-desktop --can-remove <id>`,
    a question answered by exit code only. Remove is shown only after the desktop app said yes for that app.
  - on your click of Install, Update or Remove: the Omarchy Store desktop app with that app's checked id. The
    desktop app does the work, after its own safety check, in your own terminal.
  - on your click, `xdg-open` with one checked omarchystore.com address, or with one of ten fixed addresses
    (five store pages, five community channels) listed in `Model.js`.
- Files it reads: the store catalog (the app's local copy or the one shipped here), the shipped icons, the desktop
  app's hand-off list, Omarchy's package lists, the shell's language setting, and whether the store app's launcher
  exists. Everything read is validated and drawn as plain text, never as markup.
- Size limits before reading: a file that does not ship with this plugin is passed through `head -c` with a fixed
  limit for its kind (catalog 8 MiB, package list 256 KiB, hand-off list 2 KiB, language 64 bytes) and must be a
  regular file. The limit applies before the content reaches the shell; an oversized file is refused whole and the
  shipped catalog is used instead.
- Files it writes: none. Your look, its shade or theme, and your language are saved by the shell in its own settings.

`node tests/selfcheck.js` checks these rules against the source.
