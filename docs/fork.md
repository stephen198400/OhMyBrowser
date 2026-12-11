# OhMyBrowser and upstream Cra

OhMyBrowser is a fork of [Cra](https://github.com/VictorKildahl/cra) (remote `upstream`).
This file lists what the fork changes, so an upstream merge can be checked against it
instead of reading the history again. Update it in the same commit as any change that adds
to the list, and after every upstream merge.

## Baseline

| | |
|---|---|
| Last upstream commit merged | `361fac86` (Cra 0.1.70, 10 Dec 2026) |
| Merge commit | `ecb706a9` "Merge Cra 0.1.70 into From" |
| Fork commits since | `git log --oneline --no-merges main ^upstream/main` |

Useful commands before a merge:

    git fetch upstream
    git log --oneline upstream/main ^main                      # what upstream has that we don't
    git log --oneline --no-merges main ^upstream/main          # what we have that upstream doesn't
    git diff $(git merge-base main upstream/main) upstream/main --stat   # files upstream touched
    git diff $(git merge-base main upstream/main) main --stat            # files we touched

A file in both `--stat` lists is a likely conflict. Check it against the sections below.

## Identity: renamed or kept

The user sees OhMyBrowser. The internal names stay Cra's, so existing data loads and
upstream merges stay small. **Don't rename the "kept" column.**

| Renamed (OhMyBrowser) | Kept (Cra / From) |
|---|---|
| `CFBundleName`, `CFBundleDisplayName`, `CFBundleExecutable` | Bundle id `dk.kildahl.cra` (dev: `dk.kildahl.cra.dev`) |
| `build/OhMyBrowser.app`, `OhMyBrowser.dmg`, `OhMyBrowser-Intel.dmg`, `OhMyBrowser-<version>-<build>.zip` | Data folder `~/Library/Application Support/Cra` (dev: `CraDev`) |
| Every word the user reads: menus, dialogs, update window, `NewestCopy`, release notes | Keychain item "Cra Safe Storage" |
| GitHub repo `stephen198400/OhMyBrowser` | Swift modules `Cra`, `CraCore`, `CraCEF`; `CRA_*` environment variables |
| README, CONTRIBUTING, SECURITY | Sparkle key's keychain account `From` (`CRA_SPARKLE_ACCOUNT`, default `From`) |
| | URL schemes: `from://` for internal pages (upstream: `cra://`), `cra-boost`, `cra-easel` |

## Updates and releases (fork-only)

- Sparkle updates from the fork's own feed, signed with the fork's EdDSA key, never upstream's
  (`632d234d`). Feed: `SUFeedURL` in `resources/Info.plist`, the R2 bucket `from-updates`,
  Apple silicon only. `scripts/appcast.sh` writes it, `scripts/release.sh --publish` uploads it.
  Details: [release.md](release.md).
- An update toast says when an update is ready.
- `.github/workflows/release.yml` publishes to this repo; without signing secrets it ships an
  ad-hoc build with `.github/release-notes-unsigned.md`.
- Release builds keep only English and Chinese Chromium locales and strip local symbols
  (`b3b187e8`). Opt out: `CRA_ALL_LOCALES=1`, `CRA_KEEP_SYMBOLS=1`.
- **Merge rule:** keep the fork's `Info.plist` feed and key, `release.yml`, `appcast.sh` and
  `release.sh`. Upstream's feed, key, download links and crabrowser.app reporting stay out.

## Features the fork adds or changes

Toolbar, bars and sidebar (`b1c18476`):
- Toolbar always shown, Dia style: sidebar toggle, back, forward and reload at the left; the
  address reads "host / title"; editing drops suggestions under the field; a star (⌘D)
  bookmarks the page. Pin/Unpin moves to ⇧⌘D. The sidebar address field and the toolbar
  switch are gone.
- Bookmarks bar under the toolbar, with folders and Chrome-style drag and drop.
- Toolbar and bookmarks bar take the page's colour (theme-color, else the band across the
  page's top edge).
- Favorites grid at Dia's spacing (43 pt tiles, 6 pt apart); space header row hidden; Settings
  at the dock's left; new Library glyph.
- Settings panes as tabs across the top of the window.
- Site search aliases, plus ChatGPT, Claude, Perplexity, Stack Overflow, MDN, IMDb,
  Matterport and Redfin.
- Slim page scrollbars, applied from the first layout, private pages included
  (`6af5fba4`, `67a5258c`).

Downloads (`d7f8b57d`): only in the card under the sidebar header's downloads button. The
Library has no Downloads page and opens on Media; ⇧⌘J opens the card; the Library button
shows no download list or badge.

Behaviour fixes upstream doesn't have:
- A bookmark clicked while a pinned tab or favorite is selected opens a new tab
  (`03076433`, `PinnedNavigation.bookmark`).
- A `target=_blank` link in a Little Window loads in that window (`a58ae66f`).
- Extension side panels (ChatGPT's) see the page beside them as their current window and
  follow tab switches (`bccb59f8`, `7cda606e`, `27cdaba2`, `7a81723d`). Upstream's #1182 fix
  came in with the merge; the fork's tab lookup stays.

Themes (`6f000025`, `fb78622e`): Auto keeps separate light and dark colours (the dark half's
`key` in `sidebar.json`, written only when it differs); a Dia theme button in the theme editor
(`SpaceTheme.dia`).

Performance (`0c05fcf7`, `b3b187e8`): favicons observed per key, command bar builds only the
top six rows, `sidebar.json` built on save; performance recording off by default (`CRA_PERF=1`
turns it on; `scripts/scenario.sh` sets it); floating-sidebar pointer sampling only while
hidden or floating.

One app icon, the fork's own (`280bb07d`): no alternate icons, no icon picker; the menu bar
item is a globe.

## Features the fork removes

Committed (`50d3833c` unless noted):
- Importing from Arc, Dia, Zen and Chromium profiles (spaces, passwords, cookies,
  extensions), onboarding, launch-time cookie repair. Bookmark import stayed until the second pass.
- Live folders, plugins and the `CraPluginHost` process; live calendar; Join Meeting.
- Apple Intelligence Max features: 5-Second Previews, Tidy Tabs, Tidy Titles, Tidy Downloads;
  favorite preview cards (Gmail, Calendar). `TidyTitleRules` stays.
- Emoji and folder icon pickers, settings illustrations, the download flight, music-note
  particles.
- Usage and crash sharing; `CraCEF.fetchURL`.
- Alternate app icons and the icon picker (`280bb07d`).
- Library ▸ Downloads (`d7f8b57d`).

Removed in the second pass (11 Dec 2026):
- MCP and local agents (`MCP*`, agent pills, agent marks, `cra` command line).
- Performance recording, Settings ▸ Performance, Help ▸ Export Diagnostics, hang monitor.
- Ask on Page (kept in `1cd00bb8`, removed here).
- Safari's engine (WebKit tabs), protected-media handoff (Netflix, Disney+ etc.), per-site
  engine switch.
- Reader, Capture and the screenshot editor, Portrait capture, screenshot feed, Library ▸ Media
  (the Library opens on Easels).
- Handoff, AppleScript (`Cra.sdef`), iPhone pinned-tab sync (`PhonePins`), ChatGPT in the
  command bar, Arc theme import, bookmark import (`BookmarkImport`), with its `importData` action and
  Connect an Agent… (`connectAgent`).
- Dock tile plug-in. (Ionicons stays in `resources/fonts`: folder icons saved earlier draw with it.)
- The CEF engine build path (`CRA_ENGINE=cef`, `CraCEF.mm`, `CraHelper`): Chrome's framework
  is the only engine.
- The `from://debug` harness files (`AppDelegate+DebugURL*`, `TestScreen`) and the performance
  recorder. **`scripts/scenario.sh` can't run any scenario now**: every run expects `perf.json` and
  quits through `from://debug`. The scenarios stay in `Tests/Scenarios` (those of removed features
  are deleted); bring the harness back before relying on them.

## Data and promises

- Old `sidebar.json` files with live folders load them as plain folders
  (`ModelFixtureTests.liveFoldersLoadAsPlainFolders`); live-folder keys and
  `hasSeenImportPrompt` are no longer written. Removed settings fields are ignored.
- `performanceRecording` loads as off when missing (#91 changed on purpose).
- Tab sleep defaults: after 30 minutes instead of 4 hours, on memory pressure on, the 5 most
  recent tabs kept instead of 10 (#136, #153, #237 changed on purpose). The recorded settings
  fixtures carry the new defaults.
- Promises changed on purpose: #12 (favorites tile widths), #50, #88, #185, #287, #305
  (toolbar and sidebar header), #91, #339, #274, #88/#139; scenarios use `from://`.
- Promises dropped with removed features: #30, #131, #215, #245, #252, #258, #303, #344,
  `crash-mcp-bridge-sandboxed-launch`; in the second pass the tests (or the parts of
  an issue's tests) tied to removed features for #30, #66, #80, #91, #135, #155, #171, #300, #392,
  #393, #408, #417, #428, #451, #459, #490, #584, #585, #588, #596, #643, #677, #724, #739, #745,
  #796, #822, #828, #829, #835, #851, #865, #884, #920, #976, #1097, #1158, #1180, #1202, #1203,
  #1293, #1295, #1330, #1361, #1362, #1393, #1399, #1424, #1447, and crash-perf-counter-overflow,
  crash-watchdog-cpu-clock-back, crash-webkit-tab-closed-entering-fullscreen. Changed with removed menus and pages: #279 (File menu without capture), #942
  (incognito Library is Easels only), #1172.
- Contract tests, scenarios, fixtures and release-checklist lines of removed features are
  deleted; the tests of kept features follow the new tab sleep, thumbnail and favicon behaviour
  (#136, #843, #1188, #1328, #1374, #1383, #1425 changed on purpose).

## Merge breakage found and fixed

- `SidebarStore.updateTab` lost `it.data = .tab(t)` in the 0.1.70 merge, so tab titles and
  addresses were never stored or saved; restored, with the fork's coalesced save.
- `putBackClosed` lost upstream's #1129 fix (a tab restored without selecting it outlives the
  next archive pass); restored.
- Check both after every merge: `scripts/test-store.sh`.

## Merging upstream: what to do with each kind of change

| Upstream change touches | Do |
|---|---|
| A removed feature (lists above) | Drop it. Don't bring back files, settings or promises for it. |
| Toolbar, sidebar header, favorites grid, Library downloads, Settings layout | Keep the fork's version; take only fixes that still apply. |
| Release, update feed, Sparkle, app icons, branding, crabrowser.app links | Keep the fork's. |
| Extension side panels | Keep the fork's tab lookup; take upstream's other fixes. |
| Engine version (`scripts/fetch-engine.sh`, `engine/chromium`) | Take it. |
| Everything else (Arc parity, sidebar behaviour, crashes) | Take it. |

After the merge:
1. `python3 scripts/lint.py`
2. `scripts/promises.py` (a failing locked test means the merge broke shipped behaviour,
   unless it belongs to a removed feature)
3. `swift test --package-path Packages/CraCore --filter <the areas the merge touched>`
4. `scripts/build.sh` and `Tests/smoke-launch.sh build/OhMyBrowser.app` (scenarios can't run
   until the harness is back, see above), plus the `scripts/test-<area>.sh` of the areas touched
5. Update the baseline table at the top of this file.
