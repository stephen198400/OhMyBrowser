import AppKit

/// The tab list's context menus (the SwiftUI rows' .contextMenu, item for item).
@MainActor
enum SidebarMenus {
    private static func menu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        return m
    }

    @discardableResult
    private static func add(_ menu: NSMenu, _ title: String, enabled: Bool = true, on: Bool? = nil, _ run: @escaping () -> Void) -> NSMenuItem {
        MenuItems.add(menu, title, enabled: enabled, on: on, run)
    }

    @discardableResult
    private static func add(_ menu: NSMenu, _ title: SpaceMenuTitle.Value, enabled: Bool = true, on: Bool? = nil,
                            _ run: @escaping () -> Void) -> NSMenuItem {
        MenuItems.add(menu, title, enabled: enabled, on: on, run)
    }

    /// A row for a KeyBindings command, with its shortcut (MenuItems.add(_:action:)).
    @discardableResult
    private static func add(_ menu: NSMenu, action id: String, _ title: String? = nil, enabled: Bool = true, on: Bool? = nil,
                            _ run: @escaping () -> Void) -> NSMenuItem {
        MenuItems.add(menu, action: id, title: title, enabled: enabled, on: on, run)
    }

    private static func note(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    private static func submenu(_ menu: NSMenu, _ title: String, image: NSImage? = nil) -> NSMenu {
        let sub = Self.menu()
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        if let image {
            let icon = image.copy() as! NSImage
            icon.size = NSSize(width: 16, height: 16)
            item.image = icon
        }
        item.submenu = sub
        menu.addItem(item)
        return sub
    }

    private static func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
    }

    // MARK: Tab groups

    /// Arc's Tab Group Context Menu: one item, "Remove header" (the tabs stay, loose).
    static func tabGroup(_ id: UUID, list: SpaceListView) -> NSMenu {
        let menu = menu()
        add(menu, "Remove header") { list.store.removeGroupHeader(id) }
        return menu
    }

    // MARK: Tabs

    /// Arc 1.173.1's tab menu, read live 19 Nov 2026 (#600), on Today, pinned and folder rows:
    /// Copy Link, Share ▸ | Change Icon…, Rename…, Mute, Customize Page… (the open tab), Edit Pinned
    /// Page ▸ (pinned) | Add/Open in Split View, Duplicate, Move to ▸ | Archive Tab (⌥ Archive Other
    /// Tabs), Archive Tabs Below (⌥ Archive Tabs Above) on Today, Remove Pin on a pinned tab.
    /// Cra lists Arc's Edit Pinned Page ▸ flat, right after Rename… (#76, pinnedURLItems).
    /// Cra keeps Use Site Icon and Use Page Title, which have no other way in, beside their rows, and
    /// adds Cast… after Mute on a web page (tab-menu-cast).
    static func tab(_ m: TabRowModel, list: SpaceListView) -> NSMenu {
        let store = list.store, ui = list.ui, actions = list.actions
        let id = m.id
        let menu = menu()
        if list.closeGroup(for: id).count > 1 { return picked(ui.group(for: id, in: store), clicked: id, list: list) }
        guard let item = store.item(id), let tab = item.tab else { return menu }
        if m.pinned {
            add(menu, action: "pinTab", "Unpin Tab") { store.unpinTab(id) }
        } else {
            add(menu, action: "pinTab", "Pin Tab") {
                store.pinTab(id)
            }
        }
        if store.isFavorite(id) {
            add(menu, action: "favoriteTab", "Remove from Favorites") {
                store.removeFromFavorites(id)
            }
        } else {
            add(menu, action: "favoriteTab", "Add to Favorites") { store.addToFavorites(id) }
        }
        menu.addItem(.separator())
        changeIconItems(menu, id, custom: tab.customIconKey, list: list)
        add(menu, action: "renameTab", "Rename…") { ui.renamingID = id }
        if item.title != nil { add(menu, "Use Page Title") { store.rename(id, to: nil) } }
        if m.pinned { pinnedURLItems(menu, id, navigatedAway: m.navigatedAway, store: store, actions: actions) }
        // Arc: "Add Split View" on the open tab, "Open in Split View" on any other.
        if m.selected {
            add(menu, action: "addSplitView", "Add Split View") { actions.performAction("addSplitView") }
        } else if store.selectedTabID(window: ui.windowID) != nil, store.spaceID(ofItem: id) == store.focusedSpaceID(window: ui.windowID) {
            add(menu, "Open in Split View") { actions.performAction("openInSplit:\(id.uuidString)") }
        }
        add(menu, action: "duplicateTab", "Duplicate") { store.duplicateTab(id, window: ui.windowID) }
        moveToItems(menu, [id], list: list)
        moveToFolderItems(menu, id, list: list)
        menu.addItem(.separator())
        if m.pinned {
            // Arc's Remove Pin archives the tab (StorableArchiveItems, reason manual).
            add(menu, "Remove Pin") { store.archiveTab(id, reason: .manual) }
        } else {
            let archive = add(menu, action: "closeTab", "Archive Tab") { actions.closeTab(id) }
            alternate(add(menu, "Archive Other Tabs", enabled: store.hasTodayTabs(above: id) || store.hasTodayTabs(below: id)) {
                store.archiveOtherTabs(id)
            }, of: archive)
            let below = add(menu, "Archive Tabs Below", enabled: store.hasTodayTabs(below: id)) { store.archiveTabsBelow(id) }
            alternate(add(menu, "Archive Tabs Above", enabled: store.hasTodayTabs(above: id)) { store.archiveTabsAbove(id) }, of: below)
        }
        return menu
    }

    /// Change Icon… (Arc's Emoji | Icon picker, with a picture too; #640), and Use Site Icon while it has
    /// one: Cra's way back from it beside the picker's Remove.
    static func changeIconItems(_ menu: NSMenu, _ id: UUID, custom: String?, list: SpaceListView) {
        if let custom {
            let store = list.store, favicons = list.favicons
            add(menu, "Use Site Icon") {
                store.setCustomIcon(nil, for: id)
                favicons.removeCustomIcon(custom)
            }
        }
    }

    /// Mute / Unmute. Arc dims Mute while the tab makes no sound (#600): it is on while the page
    /// plays, and Unmute while the tab is muted.
    static func muteItem(_ menu: NSMenu, _ id: UUID, _ tab: TabData, ui: SidebarUIState, store: SidebarStore, actions: SidebarActions) {
        add(menu, action: "muteTab", tab.muted ? "Unmute" : "Mute", enabled: tab.muted || ui.audibleTabIDs.contains(id)) {
            store.setMuted(id, !tab.muted)
            actions.performAction("muteTab:\(id)")
        }
    }

    /// Arc's ⌥ row: shown in place of `primary` while ⌥ is held.
    private static func alternate(_ item: NSMenuItem, of primary: NSMenuItem) {
        item.keyEquivalent = primary.keyEquivalent
        item.keyEquivalentModifierMask = primary.keyEquivalentModifierMask.union(.option)
        item.isAlternate = true
    }

    /// Arc's Move to ▸: every space, ✓ on the tab's own, ──, New Space… (which takes the tabs along).
    private static func moveToItems(_ menu: NSMenu, _ ids: [UUID], list: SpaceListView) {
        let store = list.store, ui = list.ui, actions = list.actions
        let sub = submenu(menu, "Move to")
        let own = ids.first.flatMap { store.spaceID(ofItem: $0) }
        for s in store.orderedSpaces {
            add(sub, SpaceMenuTitle.plain(s.labeled), on: s.id == own) {
                guard s.id != own else { return }
                for id in ids { store.moveTab(id, toSpace: s.id, window: ui.windowID) }
            }
        }
        sub.addItem(.separator())
        add(sub, "New Space…") { actions.newSpaceWith(ids) }
    }

    /// Move to Folder ▸ on a tab (discussion #987, Victor's call, 1 Dec 2026; Arc's tab menu only had Move to for
    /// spaces, Zen's has this): the folders of the tab's space, each nested one indented under its parent
    /// (FolderMoveTarget.menu), the one it's in ticked, then New Folder with the tab in it, named in place.
    private static func moveToFolderItems(_ menu: NSMenu, _ id: UUID, list: SpaceListView) {
        let store = list.store, ui = list.ui
        guard let space = store.spaceID(ofItem: id).flatMap(store.space) else { return }
        let sub = submenu(menu, "Move to Folder")
        let moving = store.splitContaining(id)?.id ?? id
        let current = store.item(moving)?.parentID
        for target in FolderMoveTarget.menu(in: space, children: { store.children(of: $0) }) {
            let row = add(sub, target.name, on: target.folderID == current) {
                guard target.folderID != current else { return }
                _ = store.moveTabToFolder(id, folder: target.folderID, window: ui.windowID)
            }
            row.indentationLevel = target.depth
        }
        if !sub.items.isEmpty { sub.addItem(.separator()) }
        add(sub, "New Folder") { ui.renamingID = store.createFolder(with: [moving]).id }
    }

    /// The menu on a tab that is one of several picked with ⌘/⇧-click (#356): Arc's rows for every
    /// pick at once, from PickedTabsMenu. `ids` are the picks in sidebar order, `clicked` the row.
    static func picked(_ ids: [UUID], clicked: UUID, list: SpaceListView) -> NSMenu {
        let store = list.store, ui = list.ui, actions = list.actions
        let menu = menu()
        let tabs = ids.compactMap { id in store.item(id)?.tab.map { (id, $0) } }
        let picks = PickedTabsMenu.Picks(count: ids.count, anyEasel: tabs.contains { Easel.id(fromURL: $0.1.url) != nil },
                                         clickedInToday: !store.isPinned(clicked),
                                         allMuted: !tabs.isEmpty && tabs.allSatisfy { $0.1.muted },
                                         anySound: tabs.contains { $0.1.muted || ui.audibleTabIDs.contains($0.0) },
                                         anyInSplit: ids.contains { store.splitContaining($0) != nil },
                                         paneLimit: store.splitPaneLimit)
        for (i, section) in PickedTabsMenu.shown(for: picks).enumerated() {
            if i > 0 { menu.addItem(.separator()) }
            for row in section {
                let title = PickedTabsMenu.title(row, for: picks), enabled = PickedTabsMenu.isEnabled(row, for: picks)
                switch row {
                case "copyLinks":
                    // What ⇧⌘C copies with tabs picked (#322): each link without trackers, one per line.
                    add(menu, title) {
                        copy(CleanURL.links(tabs.map { $0.1.url }))
                        actions.showToast("Copied item links")
                    }
                case "mute":
                    add(menu, title, enabled: enabled) {
                        for (id, _) in tabs {
                            store.setMuted(id, !picks.allMuted)
                            actions.performAction("muteTab:\(id)")
                        }
                    }
                case "openInSplitView":
                    add(menu, title, enabled: enabled) {
                        guard let split = store.createSplit(with: ids) else { return }
                        ui.clearPicks()
                        store.selectTab(store.paneID(for: ids[0], in: split) ?? ids[0], window: ui.windowID)
                    }
                case "duplicate":
                    add(menu, title) { for id in ids { store.duplicateTab(id, window: ui.windowID) } }
                case "moveTo":
                    // Arc: the spaces, the picks' own checked, then New Space… (which takes them along).
                    let sub = submenu(menu, title)
                    let own = store.spaceID(ofItem: ids[0])
                    for s in store.orderedSpaces {
                        add(sub, SpaceMenuTitle.plain(s.labeled), on: s.id == own) {
                            guard s.id != own else { return }
                            for id in ids { store.moveTab(id, toSpace: s.id, window: ui.windowID) }
                            ui.clearPicks()
                        }
                    }
                    sub.addItem(.separator())
                    add(sub, "New Space…") { actions.newSpaceWith(ids) }
                case "newFolder":
                    add(menu, title) {
                        ui.renamingID = store.createFolder(with: ids).id
                    }
                case "archive":
                    // Arc archives every pick, pinned ones too, without asking; a Today tab goes as ⌘W does.
                    add(menu, title) {
                        let open = store.selectedTabID(window: ui.windowID)
                        for id in ids.filter({ $0 != open }) + ids.filter({ $0 == open }) {
                            if store.isPinned(id) { store.archiveTab(id, reason: .manual) } else { actions.closeTab(id) }
                        }
                        ui.clearPicks()
                    }
                default:
                    // Change Icon… and Archive Tabs Below: dimmed, as Arc draws them for several tabs.
                    add(menu, title, enabled: enabled) {}
                }
            }
        }
        return menu
    }

    /// The pinned URL's rows on pinned tabs and favorites (#54), right after Rename… since they edit
    /// the same item. Arc has them in an Edit Pinned Page ▸ submenu; Cra lists them flat to save a
    /// click, as Anoninz asked on PR #55 (#76, and again on #600 after the Arc row-for-row menus put
    /// the submenu back; Victor's call, 22 Nov 2026). Replace is dimmed while the tab is on its
    /// pinned page, as in Arc. Locked by the pinned-url-rows scenario.
    static func pinnedURLItems(_ menu: NSMenu, _ id: UUID, navigatedAway: Bool, store: SidebarStore, actions: SidebarActions) {
        add(menu, "Edit Pinned URL…") { actions.editPinnedURL(id) }
        add(menu, "Replace Pinned URL with Current", enabled: navigatedAway) { store.setPinnedHomeToCurrent(id) }
    }

    /// Move to Folder / New Folder for this tab, or for every picked tab.
    private static func folderItems(_ menu: NSMenu, _ ids: [UUID], list: SpaceListView) {
        let store = list.store, ui = list.ui
        let folders = store.children(of: store.focusedSpace(window: ui.windowID).pinnedContainerID).filter(\.isFolder)
        if !folders.isEmpty {
            let sub = submenu(menu, ids.count > 1 ? "Move \(ids.count) Tabs to Folder" : "Move to Folder")
            for f in folders {
                add(sub, f.title ?? "Folder", enabled: !ids.allSatisfy { store.item($0)?.parentID == f.id }) {
                    store.moveItems(ids, to: f.id, index: nil)
                }
            }
        }
        add(menu, ids.count > 1 ? "New Folder with \(ids.count) Tabs" : "New Folder with Tab") {
            ui.renamingID = store.createFolder(with: ids).id
        }
    }

    // MARK: Folders

    private static func iconColor(_ menu: NSMenu, _ item: SidebarItem, list: SpaceListView) {
        let sub = submenu(menu, "Icon Color")
        let id = item.id
        for (title, style) in [("Auto", FolderIconStyle?.none), ("White", .white), ("Black", .black)] {
            add(sub, title, on: item.folderIcon == style) { list.store.setFolderIcon(style, for: id) }
        }
    }

    static func folder(_ item: SidebarItem, list: SpaceListView) -> NSMenu {
        let store = list.store, ui = list.ui
        let id = item.id
        let menu = menu()
        add(menu, "Rename…") { ui.renamingID = id }
        add(menu, "New Folder Inside") {
            let f = store.createFolder(named: "New Folder", in: id, index: 0)
            store.setExpanded(id, true)
            ui.renamingID = f.id
        }
        iconColor(menu, item, list: list)
        menu.addItem(.separator())
        add(menu, "Delete Folder (archives tabs)") { store.deleteFolder(id) }
        return menu
    }

    // MARK: Splits

    /// Arc 1.173.1's split menu, read live 19 Nov 2026 (#600): Share Split View… | Separate All Tabs,
    /// Add Tab…, Convert to Vertical/Horizontal Split View | Tab Options, a submenu per pane | Reset
    /// Name and Icon (named or with an icon), Change Icon…, Rename… | Duplicate, Move to ▸ | in Today
    /// Archive Item (⌥ Archive Other Tabs) and Archive Tabs Below (⌥ Archive Tabs Above), pinned
    /// Archive Item and Close while it's open. It is pinned with Pin Tab (⌘D) or by dragging.
    static func split(_ m: SplitRowModel, list: SpaceListView) -> NSMenu {
        split(m.id, panes: m.cells.map { ($0.id, $0.title) }, open: m.selected, store: list.store, ui: list.ui, actions: list.actions,
              window: list.window)
    }

    /// A split's menu, from its sidebar row or its favorite tile. `changeIcon` shows the icon picker
    /// where the split is drawn; a favorite tile has no such row.
    static func split(_ id: UUID, panes: [(id: UUID, title: String)], open: Bool, store: SidebarStore, ui: SidebarUIState,
                      actions: SidebarActions, window: NSWindow? = nil, changeIcon: (() -> Void)? = nil,
                      leading: (NSMenu) -> Void = { _ in }) -> NSMenu {
        let menu = menu()
        leading(menu)
        let children = panes.map(\.id)
        add(menu, "Separate All Tabs") { store.separateAll(id) }
        // Arc greys it out while the split is closed (no pane to add next to).
        add(menu, action: "addSplitView", "Add Tab…", enabled: open && children.count < store.splitPaneLimit) {
            if let first = children.first {
                actions.focusPane(first)
                actions.performAction("addSplitView")
            }
        }
        add(menu, action: "flipSplitOrientation",
            store.item(id)?.split?.orientation == .vertical ? "Convert to Horizontal Split View" : "Convert to Vertical Split View") {
            store.flipSplitOrientation(id)
        }
        menu.addItem(.separator())
        note(menu, "Tab Options")
        for c in panes {
            paneItems(submenu(menu, c.title), c.id, store: store, ui: ui, actions: actions)
        }
        menu.addItem(.separator())
        // Arc's way back to the panes from a renamed split or one with an icon.
        if store.item(id)?.title != nil || store.item(id)?.split?.icon != SpaceIcon.none {
            add(menu, "Reset Name and Icon") { store.resetSplitNameAndIcon(id) }
        }
        if let changeIcon { add(menu, "Change Icon…") { changeIcon() } }
        add(menu, "Rename…") { ui.renamingID = id }
        menu.addItem(.separator())
        add(menu, "Duplicate") { store.duplicateSplit(id, window: ui.windowID) }
        let spaces = submenu(menu, "Move to")
        for s in store.orderedSpaces {
            let current = store.isInSpace(id, s.id)
            add(spaces, SpaceMenuTitle.plain(s.labeled), on: current) {
                if !current { store.moveTab(id, toSpace: s.id, window: ui.windowID) }
            }
        }
        spaces.addItem(.separator())
        add(spaces, "New Space…") { actions.newSpaceWith([id]) }
        menu.addItem(.separator())
        let archive = add(menu, "Archive Item") { for c in children { store.archiveTab(c, reason: .manual) } }
        if store.isPinned(id) {
            if open, let pane = children.first { add(menu, "Close") { actions.closeTab(pane) } }
        } else if let pane = children.first {
            alternate(add(menu, "Archive Other Tabs", enabled: store.hasTodayTabs(above: pane) || store.hasTodayTabs(below: pane)) {
                store.archiveOtherTabs(pane)
            }, of: archive)
            let below = add(menu, "Archive Tabs Below", enabled: store.hasTodayTabs(below: pane)) { store.archiveTabsBelow(pane) }
            alternate(add(menu, "Archive Tabs Above", enabled: store.hasTodayTabs(above: pane)) { store.archiveTabsAbove(pane) }, of: below)
        }
        return menu
    }

    /// One pane's submenu under "Tab Options" (Arc: childItem(id, …)): Separate from Split View |
    /// Share ▸, Mute (dimmed while silent), Copy Link, Copy link as Markdown | Archive Item.
    private static func paneItems(_ menu: NSMenu, _ id: UUID, store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        guard let tab = store.item(id)?.tab else { return }
        // No shortcut glyphs: every pane has this submenu, and the keys act on the focused one.
        add(menu, "Separate from Split View") { store.separateFromSplit(id) }
        menu.addItem(.separator())
        if let url = URL(string: CleanURL.withoutTrackers(tab.url)), url.scheme?.hasPrefix("http") == true {
            SharePicker.addMenu(to: menu, url: url)
        }
        add(menu, tab.muted ? "Unmute" : "Mute", enabled: tab.muted || ui.audibleTabIDs.contains(id)) {
            store.setMuted(id, !tab.muted)
            actions.performAction("muteTab:\(id)")
        }
        add(menu, "Copy Link") { copy(tab.url) }
        add(menu, "Copy link as Markdown") { copy("[\(store.item(id)?.displayTitle ?? tab.savedTitle)](\(tab.url))") }
        menu.addItem(.separator())
        add(menu, "Archive Item") { store.archiveTab(id, reason: .manual) }
    }

    // MARK: The list

    static func spaceList(_ list: SpaceListView) -> NSMenu {
        let store = list.store, actions = list.actions
        let space = list.spaceID
        let menu = menu()
        // Arc's sidebar menu starts with the space's look, as the header's does (#170).
        if let s = store.space(space) {
            if SidebarStore.showsSpaceHeaderRow, let header = list.header, !store.hidesSpaceHeader(space) {
                add(menu, "Rename Space…") { [weak header] in header?.beginRename() }
            }
            add(menu, "Edit Theme Color…") { actions.editSpaceTheme(s) }
            menu.addItem(.separator())
        }
        add(menu, action: "newTab", "New Tab") { actions.openCommandBar(.newTab) }
        add(menu, action: "newFolder") { actions.performAction("newFolder") }
        menu.addItem(.separator())
        if let s = store.space(space), !store.children(of: s.todayContainerID).isEmpty {
            add(menu, action: "clearToday") { store.clearToday(space, playing: list.ui.audibleTabIDs) }
        }
        if let s = store.space(space) {
            add(menu, action: "renameSpace") { actions.renameSpace(s) }
        }
        // With the header hidden (one space), its menu items live here.
        if SidebarStore.showsSpaceHeaderRow, store.hidesSpaceHeader(space) {
            add(menu, "Show Space Header") { store.settings.showSpaceHeaderOnSingleSpace = true }
        }
        return menu
    }
}
