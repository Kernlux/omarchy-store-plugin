# Omarchy Store bar button

A bar widget for the Omarchy shell that opens [Omarchy Store](https://omarchystore.com), the community app store for
Omarchy, from the bar.

By Kernlux Development Labs. An independent community project, not affiliated with Omarchy or 37signals.

![The mini store: Discover, the Mini view and See all](preview.png)

## What it does

A mini Omarchy Store under a bar button.

- **Saved:** a heart on every app, theme and plugin (in lists and on its page) keeps it in your Saved list.
- **Recently viewed:** the last twelve pages you opened.
- **Show:** a second drop-down beside Sort narrows a list to what is installed or not installed, to Arch's official
  repositories or the AUR, or to verified plugins. Each choice shows how many entries it leaves.
- **More like this:** every page ends with a few entries of the same category, one click away.
- **Screenshots:** an app's page shows a screenshot when the store has one (copies shipped with this plugin).
- **Apply a theme:** the page of a theme that is already on your computer has "Apply to desktop". It hands the
  theme's folder name to Omarchy's own `omarchy-theme-set`; themes you do not have are installed through the store.
- **Discover:** the mini store opens on a Discover page like the store's own (featured cards, Trending, Essentials,
  New Apps, themes), with tabs for Apps (one shelf per category), Themes, Plugins, My themes and Saved. What Discover
  shows is a copy made when this plugin was released; the plugin does not fetch it.
- **Real logos on colour cards:** every app shows its own logo on a card in that logo's own colour. Apps without a
  logo come last.
- **Shelves that take turns:** left alone, a shelf's cards fade out every few seconds and the next group fades in,
  like the collections of the Omarchy theme marketplace. It waits while the pointer is over the shelf, runs only
  while the mini store is open, and stops for good once you move the shelf yourself.
- **The wheel:** over a shelf it moves that shelf sideways, one card a notch (arrows, a drag or a swipe and the
  arrow keys do the same). Along the right edge it moves the page up and down, one shelf a notch.
- **Opens at full height:** the page takes the room the screen has and shows whole shelves only. It stops above a
  dock that keeps space free at the bottom of the screen.
- **See all:** a category or the themes as large cards you move through sideways, the same way as My themes.
- **Mini view:** the small Mini switch under "Open Omarchy Store" (or Settings, View: Mini) shows the small store without the big pictures: a strip of picks with small
  logos, the categories and plain lists. Full is the default.
- **Pin:** the pin in the header keeps the mini store open while you work in other windows; a click elsewhere then
  closes nothing. The bar button closes it. Older Omarchy versions without this panel mode show no pin.
- **Your size:** drag the small grip in the panel's lower corner and the panel follows while you drag: wider shows
  more cards side by side, taller shows more rows or a bigger card. Click the grip twice for the usual size. The size
  is kept on this computer with the plugin's other choices (two numbers in Omarchy's own bar settings); the shell
  keeps the panel on the screen.
- **Themes and screensavers, sideways:** My themes shows large, nearly square cards you move through to the left and
  right (swipe or drag, mouse wheel, arrow keys, or the two arrows). The card in the middle is the one you choose:
  a tap or Enter puts that theme on the desktop, "Choose picture" opens its pictures first. A second tab,
  Screensavers, shows Omarchy's own screensaver and every screensaver plugin on the computer the same way; choosing
  one turns it on and the others off. Omarchy has no single "which screensaver" setting, so this uses its plugin
  switch and its screensaver switch. "List" brings back the list of themes.
- **My themes:** the My themes tab opens every theme that is on your computer, yours and the ones that
  come with Omarchy, as picture cards with the one in use marked. Click a theme to see all of its pictures and
  choose the one it starts with: "Use this picture" for the theme in use, "Apply with this picture" for any other.
  Omarchy itself remembers that picture for the theme. A theme you installed yourself also has "Remove theme",
  which asks first; themes that come with Omarchy and the theme in use never have it.
- **Refresh (only without the desktop app):** the front page says how old the catalog is and has a Refresh button
  that fetches the store's current catalog. With the desktop app installed the catalog is the app's own, which
  updates by itself every day, and the button is not shown.
- **Sort:** a drop-down above every category list and above search results: the store's order (or best match),
  newest, most popular, or by name. Most popular uses the store's own chart weights (GitHub stars, package
  popularity and votes, review count); the store has no user ratings, so there is no "highest rated".
- **New Apps:** what was added to the store in the last 30 days, newest first, with two drop-downs to narrow it by
  category or by the day it was added.
- **Install, Update, Remove:** shown on an app's page only when the installed Omarchy Store desktop app says it
  accepts them. The button hands the app to the desktop app, which shows its own safety check and then opens your
  terminal with the command on screen; nothing runs until you press Enter there. This widget installs, updates and
  removes nothing itself.
- **No Remove for system apps:** Remove is shown only after the desktop app itself answered that this app may be
  removed, and never for an app that is part of Omarchy (the widget reads Omarchy's own package lists). If either
  answer is missing, there is no Remove button.
- **Information:** an app's page shows where it comes from (Arch Linux repository, AUR or Omarchy's installer), its
  package name, size and last update, and one sentence on what that source means. These are facts from the catalog,
  not the store's live safety check.
- **Plugins:** the Omarchy shell plugins listed in the store, by category, each marked as verified by the Omarchy
  Plugin Marketplace or not.
- **Search:** one line over all apps, themes and plugins.
- **Logos:** apps show their own icon beside the name.
- **Read:** click an app or theme and its page opens right there: what it is, who makes it, licence, version, and a
  theme's colours.
- **Open:** from that page, open it on omarchystore.com. When the Omarchy Store desktop app is installed the page
  says so and offers the app too. A store app that supports `--open <page>` shows that exact page; an older one is
  simply brought forward.
- **Updates waiting:** a banner in the mini store shows how many package updates are pending. A click lists every
  one with its old and new version, and a button there opens the store app's Updates page. The bar button itself
  shows no number.
- **Languages:** the widget's own words, the category names and the app descriptions come in the store's nine
  languages (English, Spanish, French, Italian, German, Greek, Russian, Chinese, Japanese). They follow the language
  of your Omarchy shell, or pick one under the gear button. Plugin and theme descriptions are in English.
- **Settings (gear button):** the language, and which version of the plugin you have.
- **The store's looks:** Glass in three shades (Glass, Dark, White), or Terminal. Terminal wears your own Omarchy theme,
  or any theme in the store: open a theme and click "Wear this theme". The shell remembers it.
- **Theme previews:** every theme shows a picture of the desktop it gives you, in the list and on its page.
- **Store Helper (the ? button):** answers common questions (installing, updates, looks, safety) from fixed text and
  finds apps, themes and plugins from plain words like "a password manager". No AI and no network; English only.
- **More and Community:** under the gear button, the store's own pages (submit an app, developers, contact, legal,
  about) and its community channels (Discord, YouTube, TikTok, X, Telegram). A click opens them in your browser.
- Buttons at the bottom open the full Omarchy Store app, its Updates page or its Installed page.
- **Right click** opens the full Omarchy Store app straight away.

A click on the Omarchy Store wordmark at the top goes back to the front page from anywhere.

Keys: type to search, arrows to move, Enter to open, Left or Escape to go back, Escape again to close.

It works with or without the desktop app. Without it, the catalog shipped inside the plugin is used (or the one you
fetched with Refresh, when that is newer) and every button opens omarchystore.com in your browser.

## Use

Left click the store icon on the bar: the mini store opens. Type to search, or click a category, then an app or
theme to read its page. Right click the icon to open the full Omarchy Store app (or omarchystore.com without it).
The gear button holds language, look and links; the ? button is the Store Helper.

## Install

```sh
omarchy plugin add https://github.com/Kernlux/omarchy-store-plugin.git --enable
```

The command shows what it is about to add and asks where on the bar to put it. The same code is on Codeberg, where it is
developed: `omarchy plugin add https://codeberg.org/kernlux/omarchy-store-plugin.git --enable` installs the same
plugin from there.

Update later with `omarchy plugin update kernlux.omarchy-store`, then restart the shell once with
`omarchy restart shell`: the bar keeps running the code it started with, so until that restart it still shows the
old version. From 1.8.2 on, the mini store says so itself when newer files are waiting.

## Turn off / on

Right-click the Omarchy Store button on the bar (long press on a touch screen) and choose "Turn this plugin off".
It asks once, then the button disappears from the bar. Nothing is deleted and your settings stay. The same from a
terminal:

```sh
omarchy plugin disable kernlux.omarchy-store
```

Bring it back with:

```sh
omarchy plugin enable kernlux.omarchy-store
```

## Dependencies

- Omarchy with the Quattro shell (`pacman` is used to count updates).
- Optional: the Omarchy Store desktop app (`omarchy-store-desktop`), from <https://omarchystore.com/get-desktop/>.
  With it the buttons open the app and the catalog is the app's current one. Install, Update and Remove buttons need
  version 1.1.20 or newer; the app's own answer on Remove needs 1.1.21 or newer.

Nothing else: no packages, services, build steps or accounts.

## Configure

```sh
omarchy bar move kernlux.omarchy-store --section right
```

## Remove

```sh
omarchy plugin remove kernlux.omarchy-store
```

Removing the plugin leaves one thing behind, and only if you ever pressed Refresh: the catalog it fetched, in
`~/.cache/omarchy-store-plugin/`. Delete that folder to remove it.

## What it reads

- The store catalog, read each time the mini store opens. What was read is kept in memory until the shell restarts,
  so the next opening is instant; a catalog file that changed is taken over at the next opening:
  `$XDG_CACHE_HOME/omarchy-store/catalog.json` (the store app's own local copy) and
  `$XDG_CACHE_HOME/omarchy-store-plugin/catalog.json` (what Refresh fetched). The newer of the two is used when it
  is at least as new as `assets/catalog.json`, the copy shipped with this plugin; otherwise the shipped copy is.
- The plugin list `assets/plugins.json` and, for a non-English shell, `assets/translations/<language>.json`, both
  shipped with this plugin.
- Theme preview pictures from `assets/previews/`, copies shipped with this plugin (440 px JPEGs, about 8.5 MB).
- App icons from `assets/icons/`, copies shipped with this plugin (64 px PNGs, about 7.5 MB). Nothing is fetched:
  an app without a shipped icon shows its first letter.
- App screenshots from `assets/appshots/`, copies shipped with this plugin (one 440 px JPEG per app that has one,
  about 8 MB). No picture is ever loaded from the network.
- In My themes only: the pictures inside the theme folders on your computer (`~/.config/omarchy/themes/*/backgrounds`,
  Omarchy's own themes, and `~/.config/omarchy/backgrounds/*`). A fixed script lists the file names and reads the first
  32 bytes of each (what kind of picture it is and how large); the pictures are then drawn as small thumbnails
  while that page is open. A JPEG is decoded at reduced size; a PNG, WebP, GIF or BMP is drawn only when its own
  header says it has at most 20 million pixels; anything else, and any file over about 40 MB, is listed by name.
- `assets/theme-dates.json`, shipped with this plugin: the day of the last change for themes the catalog has no
  date for, so "Newest" can sort them.
- The names of the theme folders in `~/.config/omarchy/themes` and `$OMARCHY_PATH/themes`, and the name of the
  theme in use (`~/.local/state/omarchy/current/theme.name`), while the mini store is open.
- The output of `pacman -Qu`, to count pending updates.
- Omarchy's own package lists (`$OMARCHY_PATH/install/omarchy-*.packages`), while the mini store is open and the
  desktop app accepts Remove, to know which apps are part of the system. Those never get a Remove button.
- The desktop app's hand-off list, `plugin-api.json` next to the app, and the shell's language setting
  `~/.config/omarchy/language`.
- Whether `omarchy-store-desktop` exists in `~/.local/bin`, `/usr/bin` or `/usr/local/bin`, while the mini store is
  open, to know if the desktop app is installed. Only its presence is checked; the file is not read.

Every file that does not ship with this plugin is read through a size limit that applies before any of it enters
the shell: a fixed `head -c` command passes on at most 8 MiB of the store app's catalog, 256 KiB of a package list,
2 KiB of the hand-off list and 64 bytes of the language setting, and only from a regular file. A file over its limit
is not used at all; for the catalog the copy shipped with the plugin is shown instead.

Both are treated as untrusted: ids must be plain lowercase ids, every text is cut to length and stripped of control
characters, only well-formed lines are counted, and everything is drawn as plain text.

## What it runs

- `pacman -Qu`, a read-only query that needs no privileges and downloads nothing. It runs once when the widget
  loads, when you open the mini store, and when pacman's log changes (something was installed or updated). If the
  package-list copy kept by `checkupdates` exists, that fresher copy is read. The plugin never refreshes package
  lists itself, so the number is as current as the last time your system or the store app checked.
- `pacman -Qq`, a read-only list of installed package names, once each time the mini store opens. It marks what is
  installed, feeds the Show drop-down and decides which of Install, Update and Remove an app page shows.
- A fixed script that lists theme folder names and the theme in use, once each time the mini store opens.
- On a click on "Apply to desktop", `omarchy-theme-set <folder name>`: Omarchy's own command, with the checked
  folder name of a theme that is already on this computer, as one argument.
- While the Screensavers tab of My themes is open, a fixed read-only listing: whether Omarchy's screensaver is there
  and switched on, the first 4 KiB of the text it animates (`~/.config/omarchy/branding/screensaver.txt`), the plugin
  folders in `~/.config/omarchy/plugins` and the first 32 bytes of each one's `preview.png`, and Omarchy's own
  `omarchy-plugin-list --json`. Nothing is written.
- On a click on "Use this screensaver": `omarchy-plugin-enable <id>` for the one chosen and `omarchy-plugin-disable
  <id>` for the other screensaver plugins that are on, or, for Omarchy's own screensaver, `omarchy-toggle-screensaver`
  when it is switched off. On "Preview": `omarchy-launch-screensaver force`. On "Settings": `omarchy-shell shell
  summon <id>`, the plugin's own page. Ids are checked twice; no file is written or removed by this plugin.
- While My themes is open, a fixed read-only listing (shell built-ins, `find`, `head -c 32` and `od`) of your theme
  folders, the names of their picture files and each file's first 32 bytes.
- On a click on a picture's button in My themes, `omarchy-theme-set <folder name>` when the theme is not the one in
  use, then `omarchy-theme-bg-set <that picture>`: Omarchy's own commands, with checked names as arguments.
- On the second click of "Remove theme" (the first only asks), `omarchy-theme-remove <folder name>`: Omarchy's own
  command, and only for a real folder among your own themes that is not in use.
- On a click on "Check for update" on the front page, `curl` fetches one small data file: the manifest of the newest
  release (`raw.githubusercontent.com/Kernlux/omarchy-store-plugin/main/manifest.json`, https only, 4 KiB and 15 s at
  most, no redirects, nothing written to disk), to read its version number. If it is newer, the mini store says so,
  shows the command and an **Update now** button. Nothing is installed by that click.
- On a click on "Update now": Omarchy's own floating terminal (`omarchy-launch-floating-terminal-with-presentation`)
  with one fixed line. The terminal prints what it is about to run and waits for Enter, then runs Omarchy's own
  updater, `omarchy plugin update kernlux.omarchy-store --yes`, waits for Enter again and runs
  `omarchy restart shell`. Ctrl+C at either question leaves without doing it. No password is asked for.
- On a click on "Restart the bar now", shown after the plugin was updated: `omarchy-restart-shell`.
  The plugin never updates itself on its own and never fetches code itself: an update happens only in that terminal,
  by Omarchy's updater, after your Enter.
- On the second click of "Turn this plugin off" (the first only asks), `omarchy-plugin-disable kernlux.omarchy-store`:
  Omarchy's own command, with this plugin's own fixed name. Nothing else is touched.
- On a click on Refresh, and only when the desktop app is not installed, `curl` with one fixed address,
  `https://omarchystore.com/catalog.json`: https only, no redirects, at most 8 MiB and 40 seconds, written to
  `~/.cache/omarchy-store-plugin/catalog.json`. It is a list of apps and themes (data, never code), and it is then
  read through the same size limit and checks as every other catalog.
- `head -c <limit>` on each file listed above that does not ship with this plugin, and a test for the desktop
  app's launcher (`[ -x ... ]`). Both are fixed text in `Model.js` and change nothing.
- `omarchy-store-desktop --can-remove <id>`, when the page of an installed app is open and the desktop app offers
  that question (1.1.21 or newer). It answers by exit code only, opens no window and removes nothing.
- On a click, one of three fixed commands (see `Model.js`) that start `omarchy-store-desktop`, optionally with
  `--updates` or `--installed`, and bring its window to the front with `omarchy-launch-or-focus`.
- On a click on "Open Omarchy Store app", `omarchy-store-desktop --open /app/<id>/` (or `/theme/<id>/`).
- On a click on Install, Update or Remove, `omarchy-store-desktop --install <id>` (or `--update`, `--remove`). The
  desktop app then shows its own sheet; this plugin starts no package command and no terminal.
- On a click on "Open on the web", or on any of the above without the desktop app,
  `xdg-open https://omarchystore.com/app/<id>/` (or `/theme/<id>/`). The id is checked against a strict pattern and
  passed as a single argument.

## What it never does

- Nothing on the network in the background, no telemetry, no listeners. It connects to one place only, and only when
  you click Refresh (see above): omarchystore.com, for the catalog. Everything else that touches the network is your
  browser, when you click a store page or one of the fixed More and Community links.
- No pictures, scripts or code from the network. The one download is the catalog, which is data.
- No polling, and nothing runs while the mini store is closed. While it is open and showing Discover, the shelves
  take turns every few seconds (an animation inside the panel; it reads and starts nothing, and it ends when the
  panel closes).
- No elevated privileges, no installers, no background services, no hooks.
- Bar position: built and tested on the horizontal bar (top or bottom). On a vertical bar the icon centres itself
  in the bar; that layout has not been tested yet.
- One file of its own, the catalog Refresh fetched. Everything else it remembers (your look, its shade or the worn
  theme's three colours, your language, the sort order, and your saved and recently viewed entries) is saved through
  the shell's own settings. It never touches the compositor config.
- No markup: every text item is `Text.PlainText`.

## Check it yourself

```sh
omarchy plugin validate .
node tests/selfcheck.js
node tools/snapshot-catalog.js   # maintainers: refresh the shipped catalog copy
python3 tools/snapshot-icons.py <store site checkout>   # maintainers: refresh the shipped app icons
python3 tools/snapshot-icons-extra.py                    # maintainers: add icons the catalog lacks (Flathub, the app's own Arch package or repository)
python3 tools/snapshot-previews.py <store site dist folder>   # maintainers: refresh the shipped theme previews
node tools/snapshot-extras.js <store site dist folder>   # maintainers: refresh the plugin list and translations
python3 tools/snapshot-shots.py <store site checkout>   # maintainers: refresh the shipped app screenshots
python3 tools/snapshot-dates.py   # maintainers: refresh the days of undated themes (asks GitHub's public feed)
```

## Languages

English, Spanish, French, Italian, German, Greek, Russian, Chinese, Japanese.

## License

[MIT](LICENSE), Kernlux Development Labs.

## Names and icons

The code is MIT (see `LICENSE`). App names, descriptions and icons in `assets/` come from the Omarchy Store catalog
and belong to their own projects; they are shown only to identify those apps and are not covered by the MIT licence.
See `NOTICE.md`. To have an entry or icon removed, write to <info@omarchystore.com>.

Omarchy Store is an independent community project by Kernlux Development Labs. Security contact: see `SECURITY.md`.
