<p align="center">
  <img src="brand/from-icon.png" alt="OhMyBrowser logo" width="128" height="128">
</p>

<h1 align="center">OhMyBrowser</h1>

<p align="center">
  A native macOS browser with a sidebar instead of a tab strip.<br>
  Free and open-source, built to replace Arc one to one.
</p>

<p align="center">
  <a href="https://github.com/stephen198400/OhMyBrowser/releases/latest/download/OhMyBrowser.dmg"><b>Download for macOS</b></a> ·
  <a href="https://github.com/stephen198400/OhMyBrowser/releases/latest/download/OhMyBrowser-Intel.dmg">Intel Mac</a> ·
  <a href="https://github.com/stephen198400/OhMyBrowser/releases">What's new</a> ·
  <a href="https://github.com/VictorKildahl/cra">Based on Cra</a>
</p>

<p align="center">
  <a href="https://github.com/stephen198400/OhMyBrowser/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/stephen198400/OhMyBrowser?label=release"></a>
  <img alt="macOS 14+, Apple silicon and Intel" src="https://img.shields.io/badge/macOS-14%2B%20·%20Apple%20silicon%20%26%20Intel-lightgrey">
  <a href="LICENSE"><img alt="MIT licence" src="https://img.shields.io/github/license/stephen198400/OhMyBrowser"></a>
</p>

<p align="center">
  <img src="docs/screenshots/cra.jpg" alt="OhMyBrowser with favorites, a space with pinned tabs and folders, and a split view in the sidebar" width="760">
</p>

Arc ends on 22 December 2026. OhMyBrowser keeps the parts of it worth keeping: spaces, pinned tabs
that remember where they started, favorites, a command bar that searches everything,
Today tabs that archive themselves, split view, Little Windows and Arc's keyboard
shortcuts. Import your Arc sidebar in one go and carry on where you left off.

The app is Swift (AppKit and SwiftUI) and the engine is Chromium, through the Chromium
Embedded Framework, so sites and Chrome extensions work as they do in Chrome.

## Install

<p align="center">
  <a href="https://github.com/stephen198400/OhMyBrowser/releases/latest/download/OhMyBrowser.dmg"><img alt="Download for Mac" src="docs/assets/download.png" width="272" height="60"></a>
</p>

<p align="center">
  Open the DMG and drag OhMyBrowser to Applications. It keeps itself up to date.<br>
  An ad-hoc signed release says so in its notes, with the one-time steps to open it.<br>
  On an Intel Mac, download <a href="https://github.com/stephen198400/OhMyBrowser/releases/latest/download/OhMyBrowser-Intel.dmg">OhMyBrowser-Intel.dmg</a> instead.
</p>

## Coming from Arc

| Arc feature | OhMyBrowser |
|---|:---:|
| Spaces | ✅ |
| Pinned tabs | ✅ |
| Today tabs and auto-archive | ✅ |
| Favorites | ✅ |
| Folders | ✅ |
| Command bar | ✅ |
| Little Arc | ✅ |
| Split View | ✅ |
| Picture in Picture | ✅ |
| Developer Mode | ✅ |
| Library | ✅ Media, Downloads, Easels, Spaces, Boosts and Archive; screenshots you take show up by themselves in the Library button's downloads list, ready to drag onto a page |
| Air Traffic Control | ✅ |
| Live folders | Left out |
| Profiles | ✅ |
| Private windows | ✅ |
| Arc's keyboard shortcuts | ✅ |
| Import from Arc | Left out: only bookmarks come over |
| Easels | ✅ |
| Boosts | ✅ |
| Peek | ✅ |
| Netflix, Disney+, Spotify and other DRM streaming | ✅ In Safari's engine with Apple's FairPlay; Disney+ and Prime Video [confirmed playing signed in](docs/protected-media.md#confirmed-playing). Not only a fixed list: [any site whose Widevine fails](docs/protected-media.md#widevine-that-fails) moves to Safari's engine by itself, signed in |
| Notes | Left out: Arc itself no longer makes new Notes |
| Ask on Page | On-device Apple Intelligence. Enable it in Settings ▸ Advanced ▸ Search, then press ⌘F on a page. |

## Import

OhMyBrowser ▸ Import Bookmarks… (also Settings ▸ Advanced) brings another browser's bookmarks onto
the bookmarks bar: its bar onto the bar, the rest into Other Bookmarks.

- **Chrome, Brave, Edge, Opera, Vivaldi, Chromium, Helium:** read from the browser's profiles.
- **Safari:** the file Safari exports itself (File ▸ Export ▸ Bookmarks…, or the .zip from
  File ▸ Export Browsing Data).

Bookmarks that are already there are skipped. Nothing else comes over: no spaces, tabs,
history, passwords, sign-ins or extensions.

## Keyboard

OhMyBrowser uses Arc's defaults, and every one can be changed in Settings ▸ Shortcuts. The ones
you'll use most:

| Shortcut | Action |
|---|---|
| <kbd>⌘</kbd> <kbd>T</kbd> | New tab (command bar) |
| <kbd>⌘</kbd> <kbd>L</kbd> | Edit the URL |
| <kbd>⌘</kbd> <kbd>W</kbd> | Close tab |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>T</kbd> | Restore closed tab |
| <kbd>⌘</kbd> <kbd>D</kbd> | Pin or unpin tab |
| <kbd>⌘</kbd> <kbd>S</kbd> | Show or hide the sidebar |
| <kbd>⌃</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to space |
| <kbd>⌘</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to tab |
| <kbd>⌃</kbd> <kbd>Tab</kbd> | Switch to recent tab |
| <kbd>⌃</kbd> <kbd>⇧</kbd> <kbd>=</kbd> | Split view |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New Little Window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New incognito window |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>C</kbd> | Copy URL |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>K</kbd> | Clear Today |
| <kbd>⌘</kbd> <kbd>Y</kbd> | History and archive |
| <kbd>⌃</kbd> <kbd>D</kbd> | Developer Mode |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>I</kbd> | DevTools |

Pages get the first chance at shortcuts OhMyBrowser doesn't reserve, like in Chrome, so ⌘F in
Google Docs works. Settings ▸ Shortcuts has the full list.

## Privacy and security

OhMyBrowser has no account, and it shares nothing about how you use it: no usage stats, no crash
reports; the only request it makes on its own is the update check, which sends nothing about you. Spaces, tabs and the archive are plain JSON in
`~/Library/Application Support/Cra`. A built-in blocker stops
requests to more than 22,000 ad and tracker domains.

Pages run in Chromium's sandbox with site isolation, passwords and cookies are encrypted
with a key in your Keychain, and new Chromium releases are checked daily; this fork updates
itself (Sparkle, from its own signed feed) to pick them up. To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Build from source

    scripts/build.sh          # fetches the Chromium engine and builds build/OhMyBrowser.app
    scripts/run.sh            # build if needed, then open
    scripts/dev.sh            # legacy CEF dev loop: debug CraDev.app, rebuilds + relaunches on save

Needs Xcode 16+ and CMake (`brew install cmake`). [CONTRIBUTING.md](CONTRIBUTING.md)
covers sending a change, and [docs/development.md](docs/development.md) covers the code
layout, scripting hooks and test instances.

## Licence

MIT, see [LICENSE](LICENSE). OhMyBrowser is a fork of
[Cra](https://github.com/VictorKildahl/cra) by Victor Kildahl. Arc is a trademark of The Browser
Company; OhMyBrowser is an independent project and is not affiliated with it.
