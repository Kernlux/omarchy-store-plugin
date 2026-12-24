# Changelog

## 2.2.2 (24 December 2026)

- New pictures of the plugin as it is now: Discover, the Mini view, See all, the Apps tab. No change to how it works.

## 2.2.1 (23 December 2026)

- A small Mini switch on the front, under "Open Omarchy Store" (the same choice as Settings, View).

## 2.2.0 (23 December 2026)

- Mini view (Settings, View: Full or Mini): the small store without the big pictures, as it was in 1.8: a strip of
  picks with small logos (Featured, Saved, Recently viewed), the categories, and plain lists. Off by default;
  remembered.

## 2.1.1 (23 December 2026)

- A narrow panel: the Omarchy Store wordmark gets smaller in proportion and no longer runs under the header
  buttons.

## 2.1.0 (23 December 2026)

- One look: Colour cards. The layout choice and the first-opening question are gone.
- Shelves take turns: left alone, the cards fade out every few seconds and the next group fades in, like the
  collections of the Omarchy theme marketplace, Featured included. It waits under the pointer, runs only while the mini
  store is open, and stops once you move the shelf yourself.
- The wheel over a shelf moves that shelf sideways; along the right edge it moves the page up and down.
- Opens at full height with whole shelves only, and stops above a dock.
- See all: a category or the themes as large cards you move through sideways, like My themes.
- Shelves always rest on a whole card, so they line up under each other; the page glides one shelf a notch; the
  scroll bar at the right edge is wider and in the accent colour.
- The corner grip follows the hand: Discover opens at the full room and the grip makes it shorter or wider. The
  page height is no longer measured while dragging, which made the panel jump.
- A pin in the header keeps the mini store open while you work in other windows (on Omarchy versions whose panels
  can step aside; older ones show no pin). Pinned, a click elsewhere closes nothing; the bar button closes it.

## 2.0.1 (23 December 2026)

- **Update now.** When "Check for update" finds a newer version, a button opens a terminal that shows the update
  command, waits for Enter, runs Omarchy's own updater for this plugin, and after one more Enter restarts the bar.
  Nothing runs before your Enter and nothing runs hidden. The plugin still downloads no code itself.

## 2.0.0 (23 December 2026)

- Discover: the mini store opens on a Discover page that follows the store's own: the featured cards with the
  store's labels, Trending, the Essentials, New Apps, themes (the theme of the week first), what you looked at last.
  Tabs: Discover, Apps, Themes, Plugins, My themes, Saved.
- Real logos, big: every card, row and big card shows the app's own logo on one kind of tile (56 to 96 px), then the
  name and one line. Apps without a logo go to the end of a shelf or category and are never featured.
- Three layouts, your choice: Rows, Tiles or Colour cards (each card in its logo's own measured colour). Asked once
  at the first opening with a picture of each, changed any time in Settings. Colour cards when nothing is chosen.
- Every shelf is moved through sideways: arrows, a drag or a swipe, a sideways wheel (or Shift + wheel), the arrow
  keys. The whole list is reachable from the shelf; "See all" still opens the full list. As many cards show as the
  panel is wide, live while the panel is dragged; the next card fades out at the edge.
- Apps: one shelf per category.
- New shipped data, made when the plugin is released (nothing is fetched): the logos prepared for the tiles, each
  logo's colour, and what the store's Discover page shows.

## 1.9.0 (23 December 2026)

- My themes: large, nearly square cards you move through to the left and right (swipe, wheel, arrow keys, arrows).
  The card in the middle is the one you choose. "List" brings back the list.
- Your size: a grip in the panel's lower corner drags it wider or taller, live. Twice on the grip = the usual size.
- Screensavers: a second tab with Omarchy's own screensaver and every screensaver plugin on the computer as the same
  cards. Choosing one turns it on and the others off, with Omarchy's own switches only. Preview for Omarchy's
  screensaver, Settings for a plugin that has a page.

## 1.8.5 (22 December 2026)

- Plugins the store has an icon for show it (the Omarchy Store bar plugin and the Omarchy Store Screensaver), instead
  of a letter.

## 1.8.4 (22 December 2026)

- On an app, theme or plugin page the developer's name is a link: one click lists everything by that developer, the
  same entries as the developer page of the store. The search line then reads `by:<name>`; you can type that too.

## 1.8.3 (22 December 2026)

- The version is on the front page, under Installed, with **Check for update** beside it: one click reads the
  newest version number (data only) and, if it is newer, shows the command to update. Nothing installs by itself.
  After you update the plugin in a terminal, a **Restart the bar
  now** button finishes it. The plugin itself never fetches code.
- The store's own screenshots are shipped too (Rabbit Ears, Omarchy Store and nine featured apps).
- App icons that are dark on a see-through background (Rabbit Ears and 240 others) now sit on a light plate in the
  dark looks, and pale ones on a dark plate in the White look, so they no longer fade into the row.
- Right-click the bar button (long press on a touch screen) for a small menu: open the Omarchy Store app, open the
  mini store, or **turn this plugin off**. Turning it off asks first and uses Omarchy's own command; the question
  shows the line that brings it back (`omarchy plugin enable kernlux.omarchy-store`).

## 1.8.2 (22 December 2026)

- After an update the mini store now says that a newer version is installed and that the shell needs one restart
  (`omarchy restart shell`). The bar keeps running the code it started with, so an updated plugin used to go on
  showing the old version with no hint why.

## 1.8.1 (22 December 2026)

- No shipped picture has a file name that looks like an installer ("install", "setup"): the Omarchy marketplace's
  scanner stops on such a name whatever the file holds. One app icon was affected and is left out.

## 1.8.0 (22 December 2026)

- **My themes.** One row on the front page opens every theme that is on your computer, yours and the ones that come
  with Omarchy, as picture cards. Inside a theme you see all of its pictures and choose the one it starts with.
  A theme you installed yourself can be removed from there, after a question. Everything goes through Omarchy's own
  commands (`omarchy-theme-set`, `omarchy-theme-bg-set`, `omarchy-theme-remove`).
- **A new look.** Raised tiles and cards in all looks (Glass, Dark, White, Terminal).
- **Front page.** A strip with Featured, Saved and Recently viewed; the day the catalog is from.
- **Hearts** to save any app, theme or plugin, and a list of what you viewed last.
- **Show** drop-down beside Sort: installed, not installed, official repositories, AUR, verified.
- **More like this** on every page, and a **screenshot** on app pages that have one.
- **Apply to desktop** on the page of a theme that is already on your computer.
- **Refresh**, only when the Omarchy Store desktop app is not installed: one download of the store's catalog, started
  by your click (https, one fixed address, data only). With the desktop app the catalog updates by itself every day.
- **App icons:** 1,610 apps now show their own icon (706 before). Each added icon is the app's own published icon;
  its source and licence are recorded in `assets/icon-sources.json`.
- **Opens quickly:** what was read stays in memory until the shell restarts, and the long plugin list is read only
  when it is needed.
- Dates for themes the catalog has no date for.

## 1.7.0 (17 December 2026)

- A visible caret in the search line.
- Sort drop-down on every list: store order, newest, most popular, name.

## 1.6.7 (17 December 2026)

- Files that do not ship with the plugin are read with a size limit applied before they enter the shell.
