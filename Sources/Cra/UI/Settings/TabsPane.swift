import SwiftUI

/// Settings ▸ Tabs. Dia draws this pane as a two-column form of checkboxes, whose titles didn't
/// say what each one did. Cra gives every setting a line saying what it changes.
/// Links have a pane of their own, as in Arc.
struct TabsPane: View {
    @Environment(SidebarStore.self) private var store

    var body: some View {
        @Bindable var store = store
        SettingsCardPane {
            // The address bar is always in the toolbar here (Dia): #305's sidebar/toolbar choice is gone.
            SettingsHeader("Bookmarks")
            SettingsFeatureCard {
                // Chrome's bookmarks bar, not in Arc (bookmarks.json; Arc's bookmarks are pinned tabs).
                SettingsToggleRow("Auto-hide toolbar", detail: "Show the toolbar when the pointer reaches the top.", isOn: $store.settings.autoHideToolbar)
                SettingsCardDivider()
                SettingsToggleRow("Show bookmarks bar",
                                  detail: "A row of your bookmarks under the toolbar. \(KeyBindingRegistry.shared.action("toggleBookmarksBar")?.primary?.display ?? "⇧⌘B") switches it, \(KeyBindingRegistry.shared.action("toggleBookmark")?.primary?.display ?? "⌘D") or the star in the address bookmarks the page.",
                                  isOn: $store.settings.showBookmarksBar)
            }
            .padding(.top, 12)

            SettingsHeader("Sidebar").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("New tabs at the top",
                                  detail: "A new tab goes above your other tabs instead of below them.",
                                  isOn: $store.settings.newTabsAtTop)
                SettingsCardDivider()
                SettingsToggleRow("New Tab button above tabs",
                                  detail: "The + New Tab row sits at the top of the tab list, where you can always reach it.",
                                  isOn: $store.settings.newTabButtonAtTop)
                SettingsCardDivider()
                SettingsToggleRow("Translucent sidebar",
                                  detail: "Let the desktop and page show through the sidebar.",
                                  isOn: $store.settings.translucentSidebar)
                SettingsCardDivider()
                SettingsToggleRow("Folder previews",
                                  detail: "Hover over a closed folder to see the tabs inside it.",
                                  isOn: $store.settings.folderPreviews)
                SettingsCardDivider()
                SettingsToggleRow("Colorful favorite outline",
                                  detail: "The open favorite gets a rim in its logo’s colors instead of a plain one.",
                                  isOn: $store.settings.favoriteLogoOutline)
                SettingsCardDivider()
                // Discord #help (Abid, 8 Dec 2026), not in Arc, which stops at four (FavoritesLayout, TabSize.favoritesPerRow).
                SettingsPlainRow("Favorites per row",
                                   detail: "How many favorites can sit side by side at the top of the sidebar, from 4 to 8. Arc’s is 4. Past 4 they turn into small squares, and only as many fit as the sidebar is wide enough for, so widen it to fit more.",
                                   trailing: { SettingsPointsSlider("Favorites per row",
                                                                    value: Binding(get: { Double(store.settings.favoritesPerRow) },
                                                                                   set: { store.settings.favoritesPerRow = FavoritesLayout.clampedPerRow(Int($0.rounded())) }),
                                                                    range: Double(FavoritesLayout.perRowRange.lowerBound)...Double(FavoritesLayout.perRowRange.upperBound),
                                                                    clamp: { Double(FavoritesLayout.clampedPerRow(Int($0.rounded()))) }, unit: "") })
                SettingsCardDivider()
                // Discussions #1456, as in Zen, not in Arc: a short last row of favorites fills the width (TabSize.stretchLastFavoritesRow).
                SettingsToggleRow("Stretch the last row of favorites",
                                  detail: "When the last row of favorites isn’t full, its tiles spread across the whole width, as in Zen, so ten favorites four to a row end in two wide tiles. Off, as in Arc, they keep the other tiles’ width and leave the rest of the row empty.",
                                  isOn: $store.settings.stretchLastFavoritesRow)
                SettingsCardDivider()
                // Discussions #988 (tronic1983), not in Arc: denser favorites, pinned extensions and space dock (TabSize.narrow).
                SettingsToggleRow("Fit more in a narrow sidebar",
                                  detail: "Favorites stay four to a row as small squares, pinned extensions sit closer together, and the spaces at the bottom of the sidebar show their icons, smaller, instead of turning into dots.",
                                  isOn: $store.settings.narrowSidebar)
                SettingsCardDivider()
                // GitHub #971, not in Arc (Dia has it): open folders on cards (SidebarFolderCards).
                SettingsToggleRow("Open folders on cards",
                                  detail: "An open folder and its tabs sit on a rounded card, so you can see where the folder ends.",
                                  isOn: $store.settings.folderCards)
                SettingsCardDivider()
                // Discussions #637, not in Arc: the sidebar's rows and their titles (TabSize).
                SettingsPlainRow("Tab height",
                                 detail: "How tall tabs and folders are in the sidebar, from 28 pt to Arc’s 40 pt.",
                                 trailing: { SettingsPointsSlider("Tab height", value: $store.settings.tabHeight,
                                                                  range: TabSize.heightRange, clamp: TabSize.clampedHeight) })
                SettingsCardDivider()
                SettingsPlainRow("Text size",
                                 detail: "How large the names of tabs and folders are in the sidebar, from 11 pt to Arc’s 14 pt.",
                                 trailing: { SettingsPointsSlider("Text size", value: $store.settings.tabTextSize,
                                                                  range: TabSize.textRange, clamp: TabSize.clampedText) })
                SettingsCardDivider()
                // Arc's single-space mode ("Hide Space Header" on the space's menu), for people who
                // don't use spaces.
                SettingsToggleRow("Space header with one space",
                                  detail: "Show the space’s name at the top and its icon at the bottom of the sidebar, even while you have only one space.",
                                  isOn: $store.settings.showSpaceHeaderOnSingleSpace)
                SettingsCardDivider()
                // GitHub #1229, not in Arc (Zen's): Arc's hidden sidebar waits 0.1 s at the edge (FloatingSidebarGeometry.revealWait).
                SettingsToggleRow("Show the hidden sidebar without waiting",
                                  detail: "With the sidebar hidden, it slides out as soon as the pointer reaches the window’s edge. Off, as in Arc, it waits a tenth of a second there, so brushing past the edge doesn’t bring it out.",
                                  isOn: $store.settings.revealHiddenSidebarAtOnce)
                SettingsCardDivider()
                // GitHub #464, not in Arc: the window's layout in a mirror (SidebarSide).
                SettingsToggleRow("Sidebar on the right",
                                  detail: "The sidebar, with the window’s close, minimize and zoom buttons, sits on the right of the window.",
                                  isOn: Binding(get: { store.settings.sidebarSide == .right },
                                                set: { store.settings.sidebarSide = $0 ? .right : .left }))
                SettingsCardDivider()
                // GitHub #1277, not in Arc: opt out of the line drawn by default for #1219.
                SettingsToggleRow("Floating sidebar outline",
                                  detail: "Draw a thin white line just inside the floating sidebar’s rounded edge in dark mode, as in Arc. Off, the dark panel has no line around it.",
                                  isOn: $store.settings.floatingSidebarOutline)
                SettingsCardDivider()
                // GitHub #1317, not in Arc: the now-playing player turned off (SidebarPlayerCards).
                SettingsToggleRow("Sidebar player",
                                  detail: "Show the now-playing player at the bottom of the sidebar for tabs playing sound or video that you aren’t looking at. Off, it never shows, and sound, video and Picture in Picture play on as before.",
                                  isOn: $store.settings.sidebarPlayer)
                SettingsCardDivider()
                // Ideas #366, not in Arc: the now-playing cards in the sidebar's colour (NowPlayingTint).
                SettingsToggleRow("Player in the space’s colour",
                                  detail: "The now-playing player at the bottom of the sidebar takes your space’s colour instead of white or black.",
                                  isOn: Binding(get: { store.settings.nowPlayingTint == .theme },
                                                set: { store.settings.nowPlayingTint = $0 ? .theme : .arc }))
                SettingsCardDivider()
                // Discussion #761, not in Arc: the island player (NowPlayingStyle).
                SettingsToggleRow("Player with artwork",
                                  detail: "The now-playing player becomes a slim bar with the artwork, title and artist of what’s playing.",
                                  isOn: Binding(get: { store.settings.nowPlayingStyle == .island },
                                                set: { store.settings.nowPlayingStyle = $0 ? .island : .arc }))
            }

            SettingsHeader("Pages").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Edge to edge",
                                  detail: "Pages fill the window, with no margin.",
                                  isOn: $store.settings.edgeToEdgeContent)
                SettingsCardDivider()
                SettingsToggleRow("Rounded corners",
                                  detail: "Keep the window’s rounded corners in edge-to-edge mode.",
                                  isOn: $store.settings.edgeToEdgeRoundedCorners)
                    .disabled(!store.settings.edgeToEdgeContent)
                SettingsCardDivider()
                SettingsCardRow {
                    Text("Margin").font(.system(size: 13))
                } trailing: {
                    SettingsMarginSlider(margin: $store.settings.pageMargin, enabled: !store.settings.edgeToEdgeContent)
                }
                SettingsCardDivider()
                SettingsToggleRow("Automatic Picture in Picture",
                                  detail: "Switch away from a tab playing a video and the video keeps playing in a small floating window. A site you set in its site controls keeps its own choice.",
                                  isOn: $store.settings.autoPictureInPicture)
                // GitHub #1044, not in Arc: the video follows you to another space too.
                if store.settings.autoPictureInPicture {
                    SettingsCardDivider()
                    SettingsToggleRow("Also when you switch to another space",
                                      detail: "The video keeps playing in its floating window when you switch spaces, not only tabs.",
                                      isOn: $store.settings.autoPictureInPictureOnSpaceSwitch)
                }
            }

            SettingsHeader("Tabs and Favorites").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Haptic feedback when reordering",
                                  detail: "The trackpad taps as a dragged tab moves past another one.",
                                  isOn: $store.settings.hapticFeedbackOnReorder)
                SettingsCardDivider()
                // #154: Arc's favorites, one set per profile.
                SettingsToggleRow("Share Favorites across Spaces",
                                  detail: "Spaces on the same profile show the same Favorites, as in Arc. Turning it on combines their Favorites; turning it off gives each Space its own copy.",
                                  isOn: Binding(get: { store.settings.sharedFavorites }, set: { store.setFavoritesShared($0) }))
                SettingsCardDivider()
                // GitHub #1422, not in Arc: Arc's "Auto archived N tabs" toast always shows (AutoArchiveNotice).
                SettingsToggleRow("Show a toast when tabs are archived",
                                  detail: "After tabs you haven’t used are archived, a toast says how many, and clicking it opens the Archive. Off, tabs are still archived, without the toast. On, as in Arc.",
                                  isOn: $store.settings.autoArchiveToast)
                SettingsCardDivider()
                // GitHub #601, not in Arc: Arc's ⇧⌘T switches to the space of the tab closed last.
                SettingsToggleRow("Reopen tabs from this Space only",
                                  detail: "Restore Last Closed Tab (⇧⌘T) brings back the tab you closed last in the Space you’re in, instead of switching to another Space.",
                                  isOn: $store.settings.reopenClosedTabCurrentSpaceOnly)
                SettingsCardDivider()
                // Not in Arc: Arc's ⇧⌘T and ⌘Z select whatever they bring back (ReopenClosedTab.Decision.selects).
                SettingsToggleRow("Reopen tabs without switching to them",
                                  detail: "Restore Last Closed Tab (⇧⌘T) and ⌘Z put a tab you closed while on another tab back in its place, and you stay where you are. A tab you closed while on it opens again. Off, as in Arc, every tab they bring back opens.",
                                  isOn: $store.settings.reopenClosedTabKeepsSelection)
                SettingsCardDivider()
                // GitHub #1015, not in Arc: Arc's first click from behind another app only brings it forward (PageFirstClick).
                SettingsToggleRow("Switch tabs from behind other apps",
                                  detail: "While another app is in front, one click on a tab in the sidebar brings Cra forward and opens that tab. Off, as in Arc, that click only brings Cra forward and the next one opens the tab.",
                                  isOn: $store.settings.switchTabsFromBehind)
                SettingsCardDivider()
                // Not in Arc (asked on X, Victor 2 Dec 2026): Arc draws every pinned tab alike (UnloadedTabFade).
                SettingsToggleRow("Fade pinned tabs that aren’t loaded",
                                  detail: "A pinned tab whose page isn’t open, because it hasn’t loaded since you opened Cra or was put to sleep to free memory, shows its icon and name faded. It loads when you open it. Off, as in Arc, every pinned tab looks the same.",
                                  isOn: $store.settings.fadeUnloadedPinnedTabs)
                SettingsCardDivider()
                // Not in Arc (asked on X, Victor 5 Dec 2026): the same fade for Today's tabs (UnloadedTabFade).
                SettingsToggleRow("Fade Today tabs that aren’t loaded",
                                  detail: "A tab in Today whose page isn’t open, because it hasn’t loaded since you opened Cra or was put to sleep to free memory, shows its icon and name faded. It loads when you open it. Off, as in Arc, every tab in Today looks the same.",
                                  isOn: $store.settings.fadeUnloadedTodayTabs)
                SettingsCardDivider()
                // Not in Arc (Zen's; asked on X, Victor 5 Dec 2026): Arc keeps each pinned tab where it was (PinnedLaunchReset).
                SettingsToggleRow("Reset pinned tabs when Cra opens",
                                  detail: "Every pinned tab and Favorite starts on its pinned page each time you open Cra, wherever you had browsed to in it. Off, as in Arc, each opens on the page you left it on.",
                                  isOn: $store.settings.resetPinnedTabsOnLaunch)
                SettingsCardDivider()
                // Not in Arc (asked by a Zen user, GitHub #1283): Arc loads a pinned tab when it's first opened (PinnedLaunchLoad).
                SettingsToggleRow("Load pinned tabs when Cra opens",
                                  detail: "Every pinned tab and Favorite loads in the background as soon as you open Cra, so its page is ready when you go to it. Off, as in Arc, each loads the first time you open it.",
                                  isOn: $store.settings.loadPinnedTabsOnLaunch)
            }

            SettingsHeader("Tab cleanup").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Archive unused tabs",
                                  detail: "Today tabs you haven’t opened for a while move to the archive. Pinned tabs and Favorites stay.",
                                  isOn: $store.settings.autoArchiveEnabled) {
                    SettingsInlinePicker(label: "After", selection: $store.settings.autoArchive, enabled: store.settings.autoArchiveEnabled) {
                        ForEach(AutoArchiveThreshold.allCases) { Text($0.label).tag($0) }
                    }
                }
                SettingsCardDivider()
                // Tab sleeping (GitHub #153): Arc's 4 hours and nothing more unless you ask.
                SettingsToggleRow("Free memory from unused tabs",
                                  detail: "A tab you haven’t used for a while is forced out of memory and reloads when you open it.",
                                  isOn: $store.settings.tabSleepTimerEnabled) {
                    SettingsInlinePicker(label: "After", selection: $store.settings.tabSleepAfter, enabled: store.settings.tabSleepTimerEnabled) {
                        ForEach(TabSleepThreshold.allCases) { Text($0.label).tag($0) }
                    }
                }
                SettingsCardDivider()
                SettingsToggleRow("Free memory when the Mac runs short",
                                  detail: "While macOS is short of memory, the tabs hidden longest are forced out of it, a few at a time.",
                                  isOn: $store.settings.tabSleepOnMemoryPressure)
            }
            SettingsFootnote(tabSleepNote)
        }
    }

    /// Says which tabs stay in memory, before the user finds out.
    private var tabSleepNote: String {
        let s = store.settings
        let note = "Tabs playing sound, recording or holding text you typed stay in memory."
        guard s.tabSleepTimerEnabled, TabSleepPolicy.timer(s.tabSleepAfter).keepsRecentTabs else { return note }
        return note + (s.tabSleepOnMemoryPressure ? " So do the 10 tabs you used last, unless the Mac is short of memory." : " So do the 10 tabs you used last.")
    }
}
