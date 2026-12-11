# Developing Cra

Notes for working on the code. How to send a change is in
[CONTRIBUTING.md](../CONTRIBUTING.md); user-facing docs live in the help centre at
[crabrowser.app/help](https://crabrowser.app/help).

## Build

    scripts/build.sh          # fetches the Chromium engine and builds build/From.app
    scripts/build.sh debug    # debug build
    scripts/run.sh            # build if needed, then open; --rebuild [debug] forces a build
    scripts/dev.sh            # legacy CEF dev loop: debug CraDev.app, rebuilds + relaunches on save (~4 s)
    scripts/dev.sh --once     # build and launch CraDev.app once, logs in this terminal

`just` lists all of the scripts below with what each does (`brew install just`; the
[justfile](../justfile) is one recipe per script). A recipe passes its arguments on, so
`just build debug` runs `scripts/build.sh debug`. CI calls the scripts directly, and so can
you.

Requirements: macOS 14+ on Apple silicon, Xcode 16+, about 1 GB of disk for the engine and the
build products. `CRA_ARCH=x86_64 scripts/build.sh` cross-compiles the
Intel app into `build/x86_64/From.app` (another ~1 GB); every release ships both.

Cra runs on Chrome's own framework with a thin layer of Cra's code built into it: the engine
([chromium-engine.md](chromium-engine.md)). `scripts/fetch-engine.sh` pins its version and downloads it into
`vendor/engine` (not committed), from an `engine-*` release that `scripts/publish-engine.sh` publishes.
`scripts/build-chromium.sh` builds it from a Chrome stable tag (~45 GB, 2–4 h a CPU) with the layer, Cra's
patches and ungoogled-chromium's in `engine/chromium` (`apply.sh` puts them in the tree, each file it changes
rebuilt from Chrome's own copy, so it runs again on a tree it already patched);
`CRA_ENGINE_OUT=<out dir> scripts/build.sh` builds the app on such a local build. `scripts/check-engine-update.sh`
says when the engine lacks a security fix Chrome stable has shipped (each CVE in Chrome's release posts, traced
through Chromium's commits) or stable is newer; a release needs every fix.

`CRA_ENGINE=cef scripts/build.sh` still builds on CEF: `scripts/fetch-cef.sh` downloads Cra's CEF build
(`scripts/build-cef.sh`, `scripts/cef-patches`, published by `scripts/publish-cef.sh`) into `vendor/cef`, and
`Sources/CraCEF/CraCEF.mm` is the bridge.

## Layout

- `Sources/Cra` — the app: `App` (delegate, key bindings), `Services` (sidebar store,
  persistence, bookmarks, extensions), `UI` (sidebar, command bar, split
  view, windows, settings, onboarding)
- `Sources/CraCEF` — Swift-facing bridge header and the legacy CEF implementation
- `engine/chromium/cra` — the bridge implementation built into Chrome’s framework
- `Sources/CraHelper` — Chromium subprocess executable
- `Sources/Cra/Services/WebKit` — the WebKit page that DRM services open in
  ([protected-media.md](protected-media.md))
- `Packages/CraCore` — models and decisions with no AppKit or Chromium (the sidebar model,
  settings and the other data-folder files, Air Traffic Control, key chords,
  space themes, Arc theme import, the favorites grid), visible in every `Sources/Cra` file.
  The layer rules are in [CLAUDE.md](../CLAUDE.md)
- `Tests/` — the harnesses that compile production files against fakes, and the smoke test
- `resources/` — app icon, brand PNGs, the ad and tracker blocklist with its licence notices
- `scripts/` — build, release, CEF and test tooling; `scripts/clips` records release clips
- `docs/arc-reverse-engineering.md` — what was learned from Arc and how
- `docs/release.md` — signing, notarization and the release workflow
- `vendor/engine` — downloaded Chromium framework and helpers
- `vendor/cef` — optional CEF distribution for legacy builds

Data lives in `~/Library/Application Support/Cra`: the sidebar and archive as JSON,
`keybindings.json`, `page-watches.json` (Max ▸ Notify Me's watched pages and their last snapshots, not synced), each tab's
back and forward list in `PageHistory/`, cached favicons, the logs
and a Chromium profile folder. Delete it to
start over.

Settings ▸ General ▸ Sync keeps `sidebar.json`, `settings.json` (minus each Mac's own fields,
`AppSettings.forSync`), `keybindings.json` and the easels the same on the user's Macs, through iCloud
(`Documents/Cra` in the app's iCloud Documents container; docs/release.md says how the signed
build gets the entitlement) or through a folder a file provider syncs: `SettingsSyncService`
writes them with a `manifest.json` into a `Cra` folder there and applies a newer bundle another
Mac wrote (`SettingsSync` in CraCore decides). A file still downloading is waited for; files
from different writes (hashes that don't match the manifest, #378) are waited for one to two
minutes (`SyncMixWait`), then the Mac writes a whole bundle again; a file the manifest names that
is gone with no placeholder is put right the same way, after one minute on the Mac that wrote the
manifest and ten on another. A Mac that hasn't synced in the folder yet never writes over another
Mac's bundle: it waits for that Mac, then asks. A newer Cra's bundle is never written over. Each
bundle's manifest names the bundles its Mac had written or applied, newest first (`parentIDs`); a
Mac that has one of them (`sync-history.json`, the last eight written or applied, plus the last one applied from each
other Mac and the newest of its own that each other Mac's manifest names, `SyncHistory`)
merges the bundle with what changed here since the newest it has (`SidebarMerge` in CraCore: a tab closed on either Mac stays
closed, a tab opened on either is on both, an item both changed takes the other Mac's, a profile made on either Mac is kept,
and a field changed only here, such as a renamed link group or the Default profile's name, stays this Mac's) and writes
the merge back. A bundle with no bundle in common, from an older Cra or from one too far back, is put
together with this Mac's and nothing is deleted (`SidebarMerge.mergeWithoutBase`, `SettingsMerge.mergeWithoutBase`, #1199). Easels go in
the bundle's `Easels/` as in the data folder: `<id>.json` and the pictures its cards show in `<id>/`,
each with its hash under the manifest's `easels` (not `files`, so an older Cra still finds the bundle
whole). A picture the writing Mac lacks is left out, and one already in the folder stays only when its hash
matches. A bundle applies whole, pictures first, then the easels, then the sidebar; a picture the bundle
carries that this Mac lacks is copied whether or not its easel changed. Picture reads, hashes and copies run
off the main thread before the rest of a write or an apply, one task at a time; Export… and Import… run theirs the same
way, and Settings turns both off until they answer. A write whose pictures copied while another Mac wrote takes that
bundle first, as a look does. Each easel merges three ways (`Easel.merge`) against the newest bundle the
writer names under `easelParentIDs`, the parents it had easels for, and one deleted on either Mac
goes. With none of them here, easels are added and overwritten and none is deleted, and a blank
`Easel(id:)` (what an older Cra saves when a tab opens a row it has no file for) never replaces a real one. Import… and Use That Sidebar add and overwrite easels and delete none. A
manifest without `easels` (an older Cra's) changes no easel, and the next write puts this Mac's back.
After writing its manifest a Mac removes what `Easels/` holds that the manifest doesn't name. A Mac that
can't list its data folder's `Easels/`, or can't read an easel file it has no other copy of, writes no bundle, and
Settings names what it can't read. A
watcher on the data folder's `Easels/` writes a change within seconds, as for the sidebar.
The iPhone pins into a Space without writing the bundle: each phone keeps its own `phone-pins-<device>.json` in the
folder, requests to pin or unpin (`PhonePins` in CraCore, #829). A Mac whose sidebar holds the folder's latest carries
out the requests it hasn't handled at each look (`PhonePins.plan`, `SidebarStore.applyPhonePins`), remembers them in
`sync.json` and lists them in its next manifest (`phonePins`), written at once when the folder's manifest doesn't list
them yet. A pinned tab takes the request's id, so two Macs that carry out the same request make one tab.
`from://debug?sync=<label>` logs what the last look found. `sync.json` in the data
folder holds the location, the last bundle written or applied and the phone requests handled. To try it on one Mac, run a second instance on another
`CRA_DATA_DIR` with `CRA_SYNC_DEVICE=<name>` (a Mac is known in the folder by a hash of its
hardware UUID and the macOS user, which two instances run by one user share; two users of one Mac are two Macs);
`CRA_SYNC_ICLOUD_DIR=<folder>` makes both treat that folder as the iCloud container.

`cra.log` is Cra's own log: each tab's page opening, showing, loading, failing to load (with
the net error and the extension that set the proxy) and closing, and three seconds after a tab
comes on screen and its page has loaded, what the page holds (`blank`, `visibility`, element
and body child counts, `painted` for a first contentful paint, `frameRate` for the animation
frames it got in half a second, `video` for the first video's dropped/total frames) and where Cra put it (view size, `window=covered` when another
window hides it, `display=` the refresh rate of the display it is on). A visible page with
`frameRate=0` was never asked to draw; frames without `painted` never reached the screen. `chromium.log` holds Chromium's warnings,
failed page loads and crashed renderers. Each launch keeps the last one's as `*.previous.log`.
Logs name sites by host only. Help ▸ Export Diagnostics… zips both with the GPU report,
the displays and their refresh rates, whether Stage Manager is on, the on-screen pages' state, settings, extensions and the last week's crash reports, with
addresses cut to their host; `from://debug?exportDiagnostics=<path>` does the same without
the save panel.

## Tests

    scripts/test.sh                  # everything below except the smoke test, about a minute
    scripts/test.sh core             # only Packages/CraCore
    scripts/test-scenario-files.sh   # snapshot and crash-report filenames with spaces and newlines
    scripts/test-folder-glyph.sh      # folder emblems: layer projection, colors and Retina resolution
    Tests/smoke-launch.sh            # launches build/Cra.app three times, about 30 s
    scripts/scenario.sh all          # user journeys in build/Cra.app, about 6 minutes
    scripts/scenario.sh sleep-tabs   # one of them (Tests/Scenarios/<name>.scenario)
    scripts/coverage.py              # line coverage, and the changed-lines gate against origin/main
    scripts/coverage.py --base <ref> # the same against another base
    scripts/fuzz.sh                  # mutated importer fixtures under AddressSanitizer
    scripts/mutate.py [word]         # mutation testing of the pure code, about an hour; a word limits it

[testing.md](testing.md) has the rules, the layers, the gates and how to write a scenario.

CI runs the same tests on every push to main (no CEF download), once, through
`scripts/coverage.py` plus `scripts/lint.py`, and the smoke test on the app it builds. A change
to Markdown or `docs/` alone runs nothing.

A harness that needs CraCore sources `scripts/harness-cracore.sh` and puts `"${CRACORE[@]}"` on
its `swiftc` line instead of CraCore's files. CraCore is then built once as a library, with the
harness's `CRA_TEST_SWIFTC_FLAGS`, and kept in `build/harness-cracore/` until its sources, those
flags or the compiler change. Compiling CraCore's 370 files inside each harness took most of CI's
time, on one core. A harness that finds another build of the library under way waits for it (`CRA_CRACORE_WAIT`,
600 s) instead of compiling all of it beside: the on-screen lane starts at the same time as the library's own build.

`scripts/test.sh` lists the suites and `scripts/suites.py` runs them, `CRA_TEST_JOBS` at once (one per core, at most
8): a free job takes the next suite as soon as any ends, the longest first by their times on this Mac's last run
(`build/test-times.tsv`), and only the harnesses that link CraCore's library wait for it. Most suites wait more than
they compute, so 8 at once beat 4 by a third.

Harnesses compile through `scripts/harness-cache/xcrun`, first on their `PATH`, which gives back the binary an
identical compile made before (`build/harness-bin/`, kept between CI runs too): the same compiler and arguments, and
the same bytes in every file and search folder they name. Most of a harness's time was compiling what it compiled last
run. A compile that names a temporary folder its binary would keep is compiled every time, so a stand-in library
(the harnesses' `CraCEF`) gets `-Xlinker -install_name -Xlinker @rpath/libCraCEF.dylib` and the binary
`-Xlinker -rpath -Xlinker @executable_path`, not its `mktemp` folder. `CRA_HARNESS_CACHE=0` compiles everything.
CraCore's library for the harnesses (`scripts/harness-cracore.sh`) builds incrementally, and the cache keys a Swift
library beside its module by the module alone: CraCore's module stays byte for byte the same while only function
bodies change, so after most CraCore changes the library takes about 5 s and no harness compiles again. A harness
compile that misses builds incrementally too, in `build/harness-inc/<its arguments>`: what it takes from the
harness's `mktemp` folder (a generated source, a stand-in's object, a search folder with its module) is copied in under
a fixed name and the binary goes to a path of its own, so the driver sees the same arguments each run and compiles only
what a change reaches (store-tests after a SidebarStore.swift edit: about 2 s where the whole compile took 20 to 30
on one core). One compile holds a folder at a time; another beside it compiles whole. `CRA_HARNESS_INCREMENTAL=0`
compiles misses whole.

Debug builds (`scripts/build.sh debug`, `scripts/dev.sh`) write a Cra module without its internal declarations or
function bodies (`scripts/slim-app-module.sh`). Its emit-module job type-checked every declaration in `Sources/Cra` on
every build, about 10 s on an idle M2 Max and longer than the compile job of almost any one changed file, yet nothing
imports the executable's module. The binary is the same: only that one job changes, through the swift-frontend of
`build/slim-module.xctoolchain` (Xcode's toolchain, linked file by file), which `SWIFT_EXEC` points SwiftPM at. A one-file
change in a typical file builds in about half the time. CraCore's tests build with the same toolchain (`scripts/test.sh`,
`scripts/coverage.py`): nothing imports their module either, and its emit-module job was 24 of the 35 s their build took
on CI's fresh clone. A big file's own compile job is then the long pole, so
cra://debug's commands, 4,000 lines that once sat in `AppDelegate.handleInternalURL`, live in
`App/AppDelegate+DebugURL1.swift` to `…6.swift`, which the case runs in order (lint's `debug-url-part-not-called` keeps
each one called): an edit there compiles about a quarter of what it did, and one elsewhere in `AppDelegate.swift` less
than half. A new command goes in any part; split one that grows past about 1,000 lines.
`MainWindowController`'s sections are files of their own for the same reason (`UI/Windows/MainWindowController+PageWindows.swift`,
`+Tabs`, `+Library`, `+Extensions`, `+CommandBar`, `+AgentPills`, `+Observation`, `+WindowDelegate`, and `CraWindow.swift`):
an edit compiles about a third of what the 8,300-line file did. Stored properties stay in the class, in
`MainWindowController.swift`; a section that grows past about 1,500 lines gets a file of its own. `LittleWindowController`
is split the same way (`+Toolbar`, `+Peek`, `+Profile`, `+Delegates`, `+DevTools`, `+PageHealth`), its views in
`LittleShellView.swift` and `LittleToolbarView.swift`. `CRA_FULL_MODULE=1` builds the whole module, for LLDB's `po` on
Cra's own types. Release builds don't change.

An `@Observable` class keeps only its stored properties and initializers in its body; its methods and computed
properties live in an extension in the same file (lint's `observable-long-body`). The macro's expansion reads the
whole body, and every compile job of a file that uses one of the class's members expands it again: with SidebarStore's
4,000-line body, that was about 10 G instructions, a second, in most of the app's compile jobs.

One expression can cost as much as a file: `AgentGlow.state` built an array of four `CGFloat` differences and tested
it in one chain, which took the type checker over 4 s, nine tenths of its file's compile job. Typing the steps
(`let gaps: [CGFloat] = …`) took that to nothing. To find such expressions, build with
`-Xswiftc -Xfrontend -Xswiftc -warn-long-expression-type-checking=200`.

A test waits for what it waits on, not for time: a save is flushed (`SidebarStore.flushSaves()`, `JSONStore.flush()`)
rather than slept past, and a manual clock runs days in a second. Sync's look runs every 30 seconds of such a clock, so
what one look costs (one claim on the file coordinator, about a millisecond) is multiplied by thousands.

- `Packages/CraCore` (`swift test --package-path Packages/CraCore`): a package of its own, so
  its tests build without `vendor/cef`. Code that decides something without a window or a
  page belongs here, with a test: a layout rule, a mapping from Arc's or Chromium's files,
  a policy. Expected values for anything copied from Arc come from Arc's measurements in
  `docs/arc-reverse-engineering.md`; fixtures hold Arc's own JSON, trimmed to what is read.
  `Fixtures/Model` holds data-folder files, current and older shapes, each with what Cra
  saved after loading it (recorded before the model moved here, #51).
- `Tests/test-browser-manager.sh`, `scripts/test-floating-sidebar.sh`,
  `scripts/test-extension-popup-candidate.sh`, `scripts/test-extension-state.sh`: compile a
  few production files with `swiftc` against fakes (`Tests/BrowserManagerSupport` stands in
  for CraCEF and the rest of the app). When the manager calls something new from the app, add
  a stub to `AppServices.swift`.
- `scripts/test-site-icons.sh`: `SiteIconLoader` and `FaviconCache` against an HTTP server on
  127.0.0.1: a site that never answers, a dropped connection, redirects, the candidate limit, an
  icon that claims 20000 px, and a PDF served as an icon.
- `scripts/test-store.sh`: the real `SidebarStore`, `AppComposition` and importers on a
  `ManualScheduler`, against the made-up Arc and Chromium profiles in `Tests/Fixtures`.
- `scripts/test-filter-group-card.sh`: opens and closes a filter group using its accessibility button and checks the visible rows and selected count. The harness accepts the standard coverage flags.
- `scripts/test-mcp-agent-row.sh`: hosts `AnsweredAgentRow` in AppKit and checks **Forget**, **Copy Path**, **Show in Finder**, and legacy `team:` fallback without a path. Runs from `scripts/test.sh` and accepts `CRA_TEST_SWIFTC_FLAGS` and `CRA_TEST_KEEP`.
- `scripts/test-dns-provider-menu.sh`: hosts the DNS over HTTPS popup in AppKit and checks
  the selection binding, provider endpoint tooltips and managed (disabled) state. Runs from
  `scripts/test.sh` and accepts `CRA_TEST_SWIFTC_FLAGS` and `CRA_TEST_KEEP` for coverage.
- `scripts/test-policies.sh`: the decisions pulled out of the window controllers
  (`ExtensionLaunch`, `DevToolsToggle`, `FeatureFlags`).
- `scripts/test-content-blocker.sh`: the engine's ad and tracker matching
  (`Sources/CraCEF/CraContentBlocker.h`) on Cra's own list, through a C shim: sites' own hosts
  stay first party, and what a site needs to load isn't on the list (Reddit, #586).
- `scripts/test-webkit-stores.sh`: `WebKitStores` in a process where nothing has started WebKit
  yet, as at launch: a deleted profile's WebKit data goes without crashing.
- `scripts/test-folder-glyph.sh`: the standalone folder component's real AppKit layers and image
  pixels: emblems follow the front panel's perspective, keep their colors and proportions, and
  update at 1x/Retina. No CEF or visible window; coverage uses the same harness as `scripts/test.sh`.
- `scripts/test-ask-on-page-content.sh`, `scripts/test-ask-on-page-quotes.sh`,
  `scripts/test-ask-on-page-service.sh` and `scripts/test-ask-on-page-lifecycle.sh` cover
  page extraction, quotes, the model boundary and ownership across navigation and profile changes.
- `scripts/test-key-bindings.sh` covers the command list, synced shortcuts and resets.
- `scripts/test-sidebar-creation-menu.sh`: the sidebar + menu's real window and view off screen:
  rows and keys, clicks on enabled and disabled rows, Arc's open and close timings, and the +
  turning into an × on its spring.
- `scripts/test-easel-canvas.sh`: the real `EaselSheetView` in an off-screen window, driven with
  synthetic mouse and key events: one click picks a text block, a double click edits it, Return and
  Escape end editing, Delete removes it, its size pill follows a drag. Then `EaselBrowser` against
  a stub `CraBrowser`: Peek's opaque canvas, and the clear page and dark bar it reports to the tab
  that takes it over with ⤢.
- `scripts/test-perf.sh`: the performance recorder on a real main run loop: injected stalls,
  hang files with a `sample` stack, the session marker, ownership, the recording switch
  ([performance.md](performance.md)).
- `python3 Tests/test_cef_download.py`: offline checks for direct downloads, API fallback,
  checksum and metadata failures, and custom URLs; included in `scripts/test.sh`.
- `scripts/lint.py`: Cra's own rules (testing.md), checked by `scripts/test.sh`.
- `Tests/smoke-launch.sh [app]`: starts the app on a throwaway data folder with no pages,
  with a page opened, then with it restored, and quits it like ⌘Q after a settings write.
  It fails on a crash, a hang, an error exit or a new crash report, which is how a `CHECK`
  inside Chromium shows up. Its own data folder lets it run next to your daily Cra. A quit that
  Chromium's shutdown watchdog ends after 10 s (exit status 2) starts the launches over, up to three
  times: with every core busy (another build), Chromium's shutdown waits on background threads
  macOS hardly runs. Three in a row fail.

What none of these see: compositing (the sidebar blur), fullscreen spaces, and how real sites
behave. Check those by hand, and say how in the commit.

Scenario hooks for a command file (`from://debug?…`): `checkStore=1` logs a fault per broken
sidebar link, `pageJS=<js>` runs script in the focused page, `installExtension=<folder>` and
`removeExtension=<id>`, `extensionAction=<id>`, `sidePanelJS=<js>` (the value in the extension side panel's
page, to cra.log), `sidePanelHeaderAboveOn=1|0` (Settings ▸ Extensions ▸ Side panels ▸ "Show the side panel's name
above its page" switched), `sidePanelLook=<label>` (the panel's look and parts in the content area from its top left:
`side panel look <label>: setting=… look=… panel=… header=… card=… page=… round=… gap=…`),
`extensionPopupsAttachedOn=1|0` (Settings ▸ Extensions ▸ Popups ▸ "Attach popups to their icon" switched, #1379; a
popover's `extensionPopup=<step>` geometry reads `popover tip=dx,dy left=… right=… bottom=… top=… corners=…` and its
`tip:` line names the pinned button under the arrow), `extensionPageWindow=<label>` (the window a popup's page opens in
when Chrome's popup can't: `closed`, `window`, or `popover, tip over <id>, top=… movable=…`), `fullscreen=1|0`, `appActive=1|0` (the sidebar drawn as if
Cra were in front or behind, e.g. the download bin's dimming), `windowSize=1280x800`,
`snapshot=<ViewClass[,n]>&out=<png>`, `sleepTabs=<seconds>` (the 10 tabs used last too), `memoryPressure=warning|critical` (one
memory-pressure sweep at that level, if Settings ▸ Tabs has it on), `sleep=1` (what the Mac going to
sleep does: notes Chromium's audio service), `wake=1` (what waking the Mac does: the now-playing cards
re-read their tabs' sound, a tab-sleeping pass runs and cra.log says whether the audio service lived), `todayClear=<label>` (`today clear <label>: sidebar=shown|hidden|no line cards=<shown>/<lines>`, whether the line above Today shows ↓ Clear in the shown space and on the Library ▸ Spaces cards; `sidebarHover=1|0` moves the pointer in and out), `todayClearLook=<label>[&hover=1|0]` (`today clear look <label>: arrow=0|1 ink=rest|primary tip=<text> keys=<keys> arrowInk=rest|primary`, the shown space's ↓ Clear as drawn, the pointer put on it or off it first; `rest` is Arc's grey at rest), `stall=<ms>` (blocks the main
thread), `perfReport=<path>` (the recorder's perf.json now), `systemAppearance=light|dark|system`
(the appearance Auto space themes follow, without changing the Mac's), `themeEditor=1` (Edit
Theme Color… for the focused space), `themeEditorShown=<label>` (whether it is open, and for which space: `theme editor shown <label>: yes <space title>|no`), `glyphs=<View[,n]>&click=1` (the first sidebar glyph button in that view clicked at its middle through the event queue, as `clickAt` clicks, so mouse-down monitors see it: a Spaces page card's brush), `toolbar=out|in|sample|focus|blur|at:<x>,<y>|<label>` (the floating toolbar of Settings ▸ Tabs ▸ "Hide the toolbar until you need it": put it out or in, look at the pointer once, put the keyboard focus on its first button as Tab does with Full Keyboard Access or take it away, or say what a pointer at that point from the window's top left is to it, then log `toolbar <command>: floats=… out=… inset=… page=… hangs=… focus=…`; `littleToolbar=` takes the same for a Little Window's or Peek's bar, and `away` for one pointer sample off its bar), `findBar=<label>` (whether the find bar shows and how far its panel is from the focused page's top and trailing edges: `findBar <label>: visible=… top=… trailing=… size=…`), `littleFind=<label>` (the newest Little Window's or Peek's own find bar, #577: `little find <label>: visible=… top=… trailing=… child=… focused=… count=… active=… query=…`; `littleFindQuery=<text>` types into it, `key=…&target=littleFind` sends it a key), `littleRow=<text in an address>&typed=<text>` (the newest Little Window's ⌘L bar types `typed`, logs the row for that page, `little row <text>: kind=history|tab|archived trailing=…`, and picks it, #599), `littleKey=<n>` (the nth Little Window, oldest first, picked as Mission Control or App Exposé picks one: brought forward, made key, its page focused, #581), `littleOrder=<label>` (Cra's browser and Little Windows front to back as the window server has them: `little order <label>: little1 little0 main0`), `littleActivation=<label>` (whether the newest Little Window is a non-activating panel, its style and AppKit's own flag, and the kind of Space it is on: `little activation <label>: nonactivating=0 prevents=0 space=desktop`, #581), `appActivated=1` (AppKit's didBecomeActive, as when Cra comes forward; a background copy is refused the real thing), `sidebarShown=<label>` (whether the window shows its sidebar,
and the View menu's Hide/Show Sidebar row: its title and the key it answers to, an App Shortcut's
when one names it), `sidebarDensity=arc|compact` (0.1.60's "Compact tabs" switch: Tab height at Arc's 40 or 32, Discussions #637), `tabHeight=<pt>` and `tabTextSize=<pt>` (Settings ▸ Tabs ▸ Tab height / Text size moved there), `showSpaceHeader=on|off` (Settings ▸ Tabs ▸ "Space header" switched), `spaceHeader=<label>` (`space header <label>: header=shown|hidden icons=<n>`, the shown list's header and the dock's space icons), `spaceHeaderLook=<label>` (the shown space's header as drawn: `space header look <label>: name=<x> box=0|1 chevron=0|1 fill=0|1 more=0|1 field=0|1`; `hover=SpaceHeaderView` puts the pointer on it), `spacesCard=<label>` (Library ▸ Spaces' first card: `spaces card <label>: field=0|1 dash=0|1`, its name field and its icon box's dashed square; `&hover=icon` puts the pointer on the icon box first, `&click=name|icon` clicks there through the event queue instead), `favoritesPerRow=<n>` (Settings ▸ Tabs ▸ Favorites per row moved to 4–8, not in Arc), `narrowSidebarOn=1|0` (Settings ▸ Tabs ▸ "Fit more in a narrow sidebar" switched, Discussions #988), `favoritesGrid=<label>` (the shown favorites as drawn: `favorites grid <label>: tiles=<n> perRow=<k> tile=<w>x<h>`), `stretchLastFavoritesRowOn=1|0` (Settings ▸ Tabs ▸ "Stretch the last row of favorites" switched, Discussions #1456), `favoritesLastRow=<label>` (the shown favorites' last row as drawn: `favorites last row <label>: tiles=<n> tile=<w>x<h>`, its leftmost tile, or `tiles=0` when no shown grid has a tile), `spaceDock=<label>` (the window's space dock: `space dock <label>: <mark>@<width> … buttons=<library><plus>`), `libraryClickBesideOn=1|0` (Settings ▸ Tabs ▸ "Click beside the Library closes it" switched), `libraryClickBeside=<label>` (the switch, the Library's page and where the window's keys go: `library click beside <label>: on|off library=<page>|closed keys=page|<class>`), `folderCardsOn=1|0` (Settings ▸ Tabs ▸ "Open folders on cards" switched, #971), `optionShiftClickInGroupOn=1|0` (Settings ▸ Links ▸ "⌥⇧-click opens tab in group" switched), `newTabsAtTopOn=1|0` (Settings ▸ Tabs ▸ "New tabs at the top" switched), `folderCards=<label>` (the cards behind open folders in the shown list: `folder cards <label>: <folder> L<level> x,y wxh | … rows: <row>+<inset>, …`), `groupRows=<label>` (the shown list's item rows and their depth, a Tidy Tabs header with the folder glyph it draws, #1093: `group rows <label>: <row> d<depth>, … <group> d<depth> glyph=open|closed|none, …`), `showLoadedTabsInClosedFolders=on|off` (Settings ▸ General ▸ "Show loaded tabs in closed folders" switched, Discussion #1031), `closedFolderTabs=<label>` (every tab inside each closed folder and Tidy Tabs group of the shown list, whether it has a row under the closed header and whether its page is loaded: `closed folder tabs <label>: <folder>: <tab> shown|hidden[ loaded], … | …`), `dragGap=<label>` (Dia's gap while a drag is held over the shown list on Open folders on cards, `reorder=<label>&…&keep=1` holding it: `drag gap <label>: gap <pitch> d<depth> after <row> before <row> moved=<row><dy>,… [box=<folder> <h> <color> slide=<s>] float=l<left> r<right> h<height> [fill=<fill> [key=row|icon|rows=<drawn>/<rows> kept=<views>]] line=none`, or `none line=shown|none`: a closed folder's box grown over the gap, its GroupColor and how long it slid; where Dia's floating row floats, its edges from the list's left and right, and its height; the fill its image shows, the image component a drag shows it in at another level, and for an open folder's whole card how many of its rows it drew and how many views that left in the list), `dragDrop=<label>` (the held drag let go where it is: `drag drop <label>: <place>|none|nothing kept`), `dragOver=<label>&drag=<id>&path=<row id>:<f>` (the held drag goes on over the shown list of the window in use, another Space's or another window's, onto that row f of the way down, as a drag goes there: `drag over <label>: <place>|none|no row`), `dragItem=<label>` (the frame the held drag's item was last given on Open folders on cards: `drag item <label>: l<left> r<right> h<height> key=<key> space=<title> window=this|other`, its edges from the left and right of the list that gave it, the image component it shows it in, and that list's space and window, or `none`), `groupHeaders=<label>` (each folder and Tidy Tabs header with a view in the shown list as drawn, Arc's or Dia's on Open folders on cards, Arc's peek dots in its glyph, and its count, Dia's box and its buttons read with the pointer put on it: `group headers <label>: <title>[<arc|dia> icon=<0|1|1+dots> <weight> <pt> h<row height> chevron=<none|open+<gap>|closed+<gap>> count=<0|1> hover=<none|box,symbols>] …`), `groupColors=<label>` (each folder and Tidy Tabs header with a view in the shown list and the group color its card, name and chevron are drawn in, on Open folders on cards, with the box a closed one gets under the pointer and the one it draws at rest, and whether the first tab in a group keeps its title's own tone: `group colors <label>: <title> card=<color|none> name=<color|other> chevron=<color|none>[ box=<color> rest=<color|none>], … | tab <title> name=<own|color|other>`; a color is one of Dia's 8 by name or a custom color's Display P3 hex, `#12A5A8`; `folderMenu=<n>` and `groupMenu=<n>` open the menu as a right-click at the row's middle opens it, and `folderMenu=<n>&run=Color <name>` and `groupMenu=<n>&run=Color <name>` click a swatch, a left press and release at its middle sent to the view a hit test of the menu's row finds, as the menu is built and not open, and `run=Color custom` clicks the ring after them the same way, which removes the group's own custom color or else opens the picker; the menu's row reads `Colors 8+custom ring=<color|none>[ x=<color>]`, `x` the swatch or the ring whose click removes the group's own color), `groupIcons=<label>` (each folder header with a view in the shown list and the picture its row draws, a group on Open folders on cards its icon, GroupIcon: `group icons <label>: <title>=<folder|empty|globe|picked:<emoji|symbol|image>|tab:<title>|other>, …`), `groupIcon=<title>&pick=picker|emoji:<e>|symbol:<name>|none` (Change Icon… on the group of that name: whether a tab's Emoji | Icon picker is on screen, or that pick made as the picker makes it, then `group icon <title> <pick>: key=<prefix|none> image=<0|1>`), `moreFolderIconsOn=1|0` (Settings ▸ Tabs ▸ "More folder icons" switched, FolderIconLook), `folderIconSet=<pick>&id=<uuid>[&replaces=1|0]` (a pick in a folder's picker as the picker makes it, `folder:<name>`, an SF Symbol's name, `emoji:<e>` or `none`, and its Inside Folder \| Replace Folder: `folder icon set <pick>: <saved pick|none> replaces=0|1`), `folderGlyphs=<label>` (each folder header with a view in the shown list and its glyph as drawn: `folder glyphs <label>: <title>=<folder|inside:<pick>|replaced:<pick>|none>, …`, `none` while a group's icon on cards takes its place), `folderIconSuggestions=<label>` (each folder whose picker asked for More folder icons' Apple Intelligence row in this run, oldest first: `folder icon suggestions <label>: <title> keywords=<word,…|none> candidates=<n> symbols=<name,…|asking|none>, …`, or `none`; `symbolPicker=` then reads ` intelligence=<name,…|asking|none>` before `space=` while the row may show), `groupColorPicker=<label>[&enter=<hex>][&type=<hex>][&recent=<n>][&back=1]` (the ring's picker open beside a group: `group color picker <label>: <group> color=<hex> recent=<hex,…|none> ring=<color|none> x=<color|none> focus=<hex|none>`, or `none`, `focus` whether the hex field is being edited, its text selected or its caret showing; `enter` types a hex, `%23` for its #, and presses Return, `type` types one and ends the editing without Return, as the picker closing does, `recent` clicks the n-th color under Recent, a left press and release at its middle through the picker's window, each before the readout, and `back=1` presses Back and reads the menu it opens again and where, `back to <menu> at the right-click` when it opens where the right-click on the group's row opened its menu, else `back to <menu> at <x>,<y>, the right-click at <x>,<y>|none`), `groupAutoColor=<label>` (each group Max ▸ Add color to new tab groups looked at in this run, oldest first: the colors its pages gave, how one was picked and the color written: `group auto color <label>: <group> candidates=<color,…|none> pick=none|one|pending|model|fallback color=<color|none>, …`, or `none`; GroupAutoColor), `sidebarRowMetrics=<label>` (two tabs one under the other in the shown list and its first favorite tile as drawn: `sidebar rows <label>: row=… pitch=… corner=… tile=<w>x<h> text=<title pt>`), `memberCardHover=<x>,<y>|off` (the pointer on Settings' member card at that point of its flat 240 × 360 points, or off it, with no mouse), `memberCardReduceMotion=1|0|off` (Reduce Motion on, off, or the system's, for that card only), `memberCard=<label>` (`member card <label>: yaw=… pitch=… scale=… light=<x>,<y> strength=… pictures=<n>`, what the card turned to and the share pictures drawn since the last readout), `memberCardPoint=<x>,<y>` (`member card point: <x> <y>`, that point of the card in top-left screen points, where scenario.sh's `click member-card <x>,<y> move` puts the real pointer), `relaunch=1`, `quit=1`, and `nowPlaying=state|toggle|next|previous|pip|dismiss` (the sidebar player's
newest card, then a `Cra nowPlaying[<label>] <host> playing=… prev=… next=… video=… pip=…` line per card
on stdout; `&label=` tells checks apart).

## Running a test instance

`scripts/dev.sh` builds a separate `CraDev.app` on the same engine as `scripts/build.sh` (Chrome's
framework from `vendor/engine`, or CEF with `CRA_ENGINE=cef`), including Sparkle, without a production
update feed or URL registrations. `scripts/dev.sh --bundle` builds it without launching it;
`scripts/test-dev-app.sh` checks how it is put together. The script runs it on `build/dev-data` (set `CRA_DATA_DIR`
for another profile); opened directly from Finder, CraDev uses `~/Library/Application
Support/CraDev`, never the installed Cra's profile. Ad-hoc development builds use a mock
encryption key for fresh profiles; use test data and do not copy a daily browser profile
or real credentials into them.

The dev bundle records the legacy CEF download source and refreshes the framework when its pin changes.
Compilation happens before the running dev instance stops; bundle replacement happens
only after it has quit. Quit any separately launched CraDev before starting another dev
script, so it cannot overwrite a framework still in use.

Cra is single-instance and the installed copy receives every `from://` URL, so test a
build next to your daily Cra with its own data folder and a command file:

    CRA_DATA_DIR=/tmp/cra-test CRA_COMMAND_FILE=/tmp/cra-test.cmd build/From.app/Contents/MacOS/From &
    echo "from://action/newTab" >> /tmp/cra-test.cmd

Every line appended to `CRA_COMMAND_FILE` is handled like a `from://` URL, including the
scripting hosts below.

To measure smoothness, add `CRA_HITCH_LOG=/tmp/cra-hitch.log`: every main-thread stall of
8 ms or more is logged (`<seconds> stall <ms>`), with each command-file line as a
`mark` between them. The main thread is also Chromium's browser UI thread, so a stall
there delays input and scrolling too. Compare builds by running the same command
script against each.

`CRA_TEST_BACKGROUND=1` keeps a test instance behind whatever you are using: its windows
open at the back and it ignores every request to activate (Chromium's included). Launch it
with `open -g -n --env …` so macOS doesn't bring it forward either. Two command-file hooks
drive the sidebar without touching the pointer: `from://debug?swipe=-14,22` plays a space
swipe (22 trackpad samples of 14 pt) and `from://debug?scroll=30,30,150,700` scrolls the
scroll view at x 150, y 700 of the window (from its top left) 30 pt a frame for 30 frames.
Measure them with `sample <pid> 6 1` and compare the main thread's busy time between builds.

`CRA_TEST_SCREEN=<display>` opens every window of a test instance on that display instead of
the one you are using: `left`, `right`, `main` (the menu bar's) or a display's name as System
Settings ▸ Displays shows it (part of it is enough when only one display matches). Export it in
`~/.zshenv` and every launcher that runs the binary directly passes it on (`scenario.sh`,
`smoke-launch.sh`, `dev.sh`), so test copies started by agents stay on
one screen. Saved window frames keep their place relative to their display; `clip.sh` ignores it.
Unset, or naming no connected display, windows open as usual.

Ask on Page uses the on-device Apple Intelligence model. Enable it in Settings ▸ Advanced ▸
Search and open Find with ⌘F. The Ask scenarios use `CRA_ASK_FAKE_MODEL=1` for a controlled
answer on any test Mac. `scripts/test-ask-on-page-service.sh --real-model` requires Apple
Intelligence to be available.

`from://debug?dragEnd=<text>` ends a drag of the window's tab whose URL holds the text, let go
with nothing taking it, the way a drag out of the sidebar ends: outside every Cra window it opens
in a new Blank Window (`&at=x,y` picks the point, from the screen's top left).
`from://debug?blankMoveTo=<n>` picks the nth space in the Blank Window's "Move to…".
`from://debug?extensionInstallAsk=<name>` offers Cra's extension install sheet (#998) a made-up prompt, built as the
engine's dictionary (`ExtensionInstallAsk.Key`) and shown over the front window by `AppDelegate.askExtensionInstall`,
the same way as Chromium's own prompt from an engine with `cra-extension-install-prompt.patch` (CraCEF.h's
`browser:asksExtensionInstall:…`, which the page's window answers):
`&lines=<line>|<line>` are what it can do, `&type=<kind>` and `&extras=<a>,<b>` try a prompt that stays Chromium's,
and `&icon=<png>` is the extension's icon. Both log `extension install asked <name>: <state>` (or `left to Chromium`),
and `extension install <name> answered true|false` once `from://debug?answerDialog=Add Extension` (or `Cancel`) answers.
`from://debug?extensionInstall=<label>` logs the sheet up now: its title, Arc's line or `heading=It can: lines=<n>`,
`add=on|off` (off for the first half second), its frame and `onScreen=`, or `none`.
`from://debug?browserWindows=<label>` logs each browser window's kind (normal, blank, incognito),
space, tabs, open tab and frame; cra.log gets the kinds and counts only.
`cra://debug?key=%1B,53,0&target=sheet` sends Escape to the sheet over the window in use, and
`cra://debug?windowClose=<label>` closes that window at once (`NSWindow.close()`, no `windowShouldClose:`) after it
logs `window close <label>: sheet=1|0`; scenario `extension-install-engine-prompt-escape-close` answers the sheet with
both.

`from://debug?menuAt=315,24` opens the menu a click at that window point would open (the
developer-mode ⌄ here), and `&button=right` the context menu, a tab row's for instance.
`&target=little` aims at the newest Little Window instead (its profile chip, for one).
Posted mouse events don't reach Cra's views and the rows have no AX menu action, so this is
the way to check a menu without the pointer. The menu shows up on screen. While it's open,
it is an AXMenu child of the app: each item's `AXMenuItemCmdChar`, `AXMenuItemCmdModifiers`
and `AXMenuItemMarkChar` give its shortcut and checkmark, and AXCancel closes it (a posted
Esc doesn't). The first menu after a launch can close before AX sees it, so open it again.
`from://debug?spaceMenu=<label>` logs the rows of the open space's header menu without showing
it (`&window=incognito` for the newest incognito window's), and `from://debug?listMenu=<label>` those of
the menu a right-click under its rows opens (`&run=<row>` picks one). `from://debug?dialogField=<label>`
logs the open dialog's title, field text and selection; `answerDialog=<button>&input=<text>` types into
its field before pressing the button.

The sidebar's tab list and space pager are AppKit (`UI/Sidebar/List`): rows are plain
layer-backed views rebuilt from the store when it changes, a swipe moves the pager's layers
and the window tint (`PagedGradientView`) in Core Animation, and SwiftUI keeps the favorites,
space header, top bar and dock.

Pages are embedded in their pane cards (`EmbeddedPages.swift`): Chromium's page views move
from their Chrome window into the card, like Arc and Dia, and the Chrome window stays behind
empty, click-through and never key. Pages go back into their window while DevTools is open.
`CRA_EMBED_PAGES=0` (or `defaults write dk.kildahl.cra embedPages -bool NO`) keeps pages in
their own child windows, the hosting before 0.1.17, for comparing the two.

### Cleaning up after test copies

A renamed test copy leaves files outside its own folder: a 300 MB–1 GB code sign clone in
the per-user temp folder when it's killed instead of quit, plus caches, preferences and
LaunchServices entries under its bundle id. Dozens of them filled a 460 GB disk. Give a
copy a bundle id starting with `dk.kildahl.cra.test.` (or another `dk.kildahl.cra`,
`dk.kildahl.test.`, `app.crabrowser.` or `dev.cra.` id), quit it through its menu rather
than killing it, and delete it when you're done.

`scripts/clean-test-leftovers.sh` removes what's left: clones no process has open, the data
of test bundle ids that aren't running, Claude Code scratchpads of this repo that haven't
changed for a day, and LaunchServices entries of deleted Cra bundles. It never touches
the installed Cra's ids, CraClip, a running app or anything changed in the last hour. Use
`--dry-run` to see what it would do. In Claude Code it runs in the background at most every
30 minutes as a Stop hook (`.claude/settings.json`), and the log of the last run is
`$(getconf DARWIN_USER_TEMP_DIR)cra-clean-test-leftovers.log`.

## Scripting hooks

Cra registers the `from://` scheme so it can be driven from a shell:

    open "from://action/newTab"              # any action id from KeyBindings.swift
    open "from://commandbar?query=github"    # open the command bar with text
    open "from://open?url=https://example.com&background=1"   # a tab behind; Cra stays where it is
    open "from://open?url=https://example.com&little=1"   # in a Little Window
    open "from://open?url=https://example.com&space=<space id>"   # in that space (its id in sidebar.json)
    open "from://import?source=arc&archive=1&settings=1"  # headless import
    open "from://dismiss"                    # close sheets, command bar, find bar

Links from other apps and browsers only reach `commandbar`, `dismiss` and `open` with an
http(s) URL; pages inside Cra reach none of them. The rest (`action`, `navigate`, `key`,
`import`, `debug`) run scripts and DevTools Protocol commands, so they need either
`defaults write dk.kildahl.cra scriptingURLs -bool YES` or a test instance's
`CRA_COMMAND_FILE`. See `AppDelegate.isUserFacing` before adding a host.

## Rendering calibration

`open "from://debug?lift=0&liftInactive=0.75&alpha=1&material=13&state=follows&appearance=dark"`
changes the vibrancy parameters live (see `Sources/Cra/UI/Tuning.swift`). `material` is the
raw `NSVisualEffectView.Material` value, `alpha` scales the gradient opacity.

## Brand assets

This fork has one logo, the From icon: `resources/AppIcon.icns`, with PNG copies in
`resources/brand`, `resources/app-icons/segments.png` and `brand/from-icon.png`. The marketing site lives in a separate private repository.

## Releasing

`scripts/release.sh` builds, signs with a Developer ID, notarizes, and packages a DMG and
zip into `build/dist`, for Apple silicon and Intel. Pushing a `v*` tag runs the same through GitHub Actions and
publishes a release. Releases with UI changes get short clips on the release notes first
(`scripts/clips`, `.claude/skills/release-clips`). See [release.md](release.md) for the
one-time certificate setup.

## MCP

See [Agents in Cra (MCP)](mcp.md) for setup, tools and access boundaries.
