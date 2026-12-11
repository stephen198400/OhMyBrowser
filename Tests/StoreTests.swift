import CryptoKit
import Foundation
import Observation
import SQLite3

/// The production store, booted through AppComposition with a manual clock and a throwaway
/// data folder: timed work (auto-archive, tab sleep cadence) runs in milliseconds. The bookmark
/// import reads a made-up Chromium profile (Tests/Fixtures/Chromium).
@main
enum StoreTests {
    private static var checks = 0

    @MainActor
    static func main() throws {
        let data = FileManager.default.temporaryDirectory.appendingPathComponent("cra-store-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: data) }
        // Before AppPaths reads it: it is fixed for the process.
        setenv("CRA_DATA_DIR", data.path, 1)

        chromiumBookmarks()
        chromiumBookmarksImport()
        chromiumManifestV2Import()
        autoArchive()
        autoArchiveCounts()
        restoredWithoutSelectingOutlivesTheNextArchivePass()
        longAutoArchive()
        profileAutoArchive()
        tabSleepCadence()
        tabRestTimes()
        integrity()
        stampsUseTheClock()
        visitsRememberTheirProfile()
        littleWindowArchiveKeepsItsProfile()
        aLateTitleRetitlesTheVisit()
        historyFromBeforeProfilesTakesThemFromChromium()
        persistenceFaults()
        incognitoStaysOffDisk()
        sidebarSaveWaitsForQuiet()
        sidebarSaveHasAMaxWait()
        incognitoKeepsItsSpacesProfile()
        blankWindowKeepsItsSpacesProfile()
        mcpExcludesPrivateTabs()
        pinnedURL()
        tabFavicons()
        folderSymbols()
        moveTabToSpace()
        moveTabToFolder()
        moveFolderToSpace()
        folderPeek()
        folderPeekAfterClosing()
        collapsedPinnedPeek()
        closeSuccessor()
            { openLinkInSplitAddsAtTheEnd() },
            { syncKeepsChangesHereWhenTheOtherMacWroteFromAnOlderBundle(exchanged: true) },
            { closeSuccessorWalksFurtherBack() },
        favoritesEmptyState()
        sharedFavorites()
        selectSharedFavoriteInSpace()
        removedFavoriteComesBackOnUndo()
        profileTabsSpaceBySpace()
        newDocumentApps()
        themePreview()
        linkGroupsFormAndGo()
        pinnedLinkGroupsGather()
        littleWindowProfile()
        tabGroups()
        dropOnPinnedTabSplits()
        reopenClosedTabs()
        reopenClosedPinnedTabs()
        reopenClosedTabInThisSpaceOnly()
        reopenClosedTabWhereItWas()
        reopenClosedTabAfterTheListChanged()
        duplicateFavoritesAndSplits()
        optionDragCopiesTab()
        windowsShareTheSidebar()
        clearTodayArchivesInOnePass()
        settingsSync()
        twoUsersOfOneMacSync()
        syncKeepsASplitMadeWhileTheOtherMacLooked()
        thinSplitsGoOnLoad()
        syncLeavesBlankWindowsOnTheirMac()
        blankWindows()
        blankWindowWithoutItsWindow()
        tornOffTabMovesToABlankWindow()
        tornOffTabKeepsItsProfile()
        archiveTabsBelow()
        archiveTabsAboveAndOthers()
        splitIconAndReset()
        numberedSidebarItems()
        clearTodayKeepsSelectedAndPlaying()
        tabsMenuCountsStopEarly()
        allFoldersExpanded()
        dropIntoFolderGoesOnTop()
        dropOnCollapsedSpaceNamePins()
        revealInSidebar()
        oneWindowAtLaunch()
        openLinkInSplit()
        fullSplitTakesNoMorePanes()
        backToReferrer()
        recentTabsTakeBackgroundTabs()
        chromePagesLeaveIncognito()
        recentTabsInAllSpacesGoBack()
        recentCardsKeepSplitsWhole()
        incognitoSpaceKeepsItsContext()
        newWindowsTakeTheLastSidebarChoice()
        rerouteTabKeepsOriginSelection()
        print("Store: \(checks) checks passed")
    }

    /// From ▸ Import Bookmarks… from a Chrome-family profile (Tests/Fixtures/Chromium/Default): the
    /// bar keeps folders with web pages, drops empty folders and file: links; other and mobile
    /// bookmarks come after.
    private static func chromiumBookmarks() {
        let profile = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Chromium/Default")
        let marks = BookmarkImport.chromium(bookmarksFile: (try? Data(contentsOf: profile.appendingPathComponent("Bookmarks"))) ?? Data())
        expect(marks.bar.map(\.title) == ["Docs", "Reading"] && marks.bar[1].children?.map(\.url) == ["https://example.com/read"],
               "the bookmarks bar keeps folders with web pages, drops empty folders and file: links")
        expect(marks.other.map(\.url) == ["https://example.com/other"], "other and mobile bookmarks come after")
        expect(ExtensionImporter.disabledIDs(inProfile: profile).contains("bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb")
               && !ExtensionImporter.disabledIDs(inProfile: profile).contains("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"),
               "an extension with disable_reasons is off, one in state 1 is on")
    }

    /// Every store in this process loads what earlier tests' stores saved to the one data folder, with
    /// their clocks' times, and some ran hours ahead. A test that ranks tabs it didn't make (⌃⌥Tab lists
    /// every space) moves its clock past all of them first, so its own tabs are the newest.
    @MainActor
    private static func startAfterLoadedTabs(_ store: SidebarStore, _ clock: ManualScheduler) {
        guard let latest = store.document.items.compactMap({ $0.tab?.timeLastActiveAt }).max(), latest >= clock.now else { return }
        clock.advance(by: latest.timeIntervalSince(clock.now) + 1)
    }

    // promise: #554
    /// ⌃Tab with a split (#554): the split is one card with its panes in order, not a card per
    /// pane, and picking it goes back to the pane used last.
    @MainActor
    private static func recentCardsKeepSplitsWhole() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let sid = store.createSpace(title: "Splits", emoji: "🪟").id
        let left = store.createTab(url: "https://example.com/left", in: sid)
        clock.advance(by: 1)
        let right = store.createTab(url: "https://example.com/right", in: sid)
        clock.advance(by: 1)
        guard let split = store.createSplit(with: [left.id, right.id]) else { return expect(false, "two tabs make a split") }
        clock.advance(by: 1)
        store.selectTab(right.id)
        clock.advance(by: 1)
        let solo = store.createTab(url: "https://example.com/solo", in: sid)
        clock.advance(by: 1)
        store.selectTab(solo.id)
        let cards = store.recentCards(in: sid, limit: .max)
        expect(cards.map(\.id) == [solo.id, split.id], "the split is one card after the tab on screen")
        expect(cards.last?.panes == [left.id, right.id] && cards.last?.isSplit == true, "holding both panes in pane order")
        expect(store.recentTabs(in: sid, limit: .max) == [solo.id, right.id], "a tap goes to the pane used last")
        clock.advance(by: 1)
        store.selectTab(right.id)
        expect(store.recentCards(in: sid, limit: .max).map(\.id) == [split.id, solo.id], "on the split, the next card is the tab it came from")
    }

    /// ⌃⌥Tab (#467): every space's recent tabs, the window's own first. Picking another space's tab
    /// goes to that space, and the next tap comes back to the tab it left.
    ///
    /// It lists every space, so it also sees the ones the store loaded from what earlier tests saved,
    /// some on clocks hours ahead of this one. Whether that save had landed was a race that failed this
    /// test under load (20 of 24 parallel runs, 18 Nov 2026); a newer tab is now always on disk.
    @MainActor
    private static func recentTabsInAllSpacesGoBack() {
        let earlierClock = ManualScheduler()
        let earlier = AppComposition(clock: earlierClock).store
        let leftover = earlier.createTab(url: "https://example.com/leftover", in: earlier.focusedSpaceID)
        earlierClock.advance(by: 3600)
        earlier.selectTab(leftover.id)
        earlier.saveAll()

        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        expect(store.item(leftover.id)?.tab?.timeLastActiveAt.map { $0 > clock.now } == true,
               "the store loaded a tab last active after this test's clock starts")
        startAfterLoadedTabs(store, clock)
        let work = store.createSpace(title: "Work", emoji: "💼").id
        let workTab = store.createTab(url: "https://example.com/work", in: work)
        clock.advance(by: 1)
        let home = store.createSpace(title: "Home", emoji: "🏠").id
        let homeOld = store.createTab(url: "https://example.com/home-old", in: home)
        clock.advance(by: 1)
        let homeTab = store.createTab(url: "https://example.com/home", in: home)
        clock.advance(by: 1)
        store.selectTab(homeTab.id)
        expect(store.recentTabs(in: home, limit: .max) == [homeTab.id, homeOld.id], "⌃Tab stays in the space")
        let all = store.recentTabsInAllSpaces(limit: .max)
        expect(all.prefix(3) == [homeTab.id, homeOld.id, workTab.id][...], "⌃⌥Tab lists the other space's tabs too")
        clock.advance(by: 1)
        store.selectTab(workTab.id)
        expect(store.focusedSpaceID == work, "picking another space's tab goes to its space")
        expect(store.recentTabsInAllSpaces(limit: 2) == [workTab.id, homeTab.id], "and the next tap comes back")
        store.archiveTab(leftover.id, reason: .manual)
        store.saveAll()
    }

    // promise: #868
    /// Air Traffic Control's `rerouteTab` moves a newly opened non-pinned Today tab to the target
    /// space and follows it while keeping the originating space's prior tab (`DSA Sheet`) selected,
    /// and refuses to move pinned/favorite tabs or target standalone/missing spaces (#868).
    @MainActor
    private static func rerouteTabKeepsOriginSelection() {
        let store = AppComposition(clock: ManualScheduler()).store
        let pro = store.orderedSpaces[0].id
        let personal = store.createSpace(title: "Personal", emoji: "👤").id
        let sheet = store.createTab(url: "https://docs.google.com/sheet", in: pro, pinned: true, select: true)
        let redirected = store.createTab(url: "https://www.scaler.com/problems/1", in: pro, select: true)
        expect(store.selectedTabID(in: pro) == redirected.id, "newly opened foreground tab is selected in Pro")
        store.rerouteTab(redirected.id, toSpace: personal, window: nil)
        expect(store.spaceID(ofItem: redirected.id) == personal && store.focusedSpaceID == personal
               && store.selectedTabID(in: personal) == redirected.id,
               "rerouteTab moves the Today tab to Personal and switches focus there")
        expect(store.selectedTabID(in: pro) == sheet.id,
               "originating space Pro still has DSA Sheet selected instead of going blank")

        store.rerouteTab(sheet.id, toSpace: personal, window: nil)
        expect(store.spaceID(ofItem: sheet.id) == pro, "rerouteTab never moves a pinned tab")
        let blank = store.addBlankWindow(frame: nil).focusedSpaceID!
        store.rerouteTab(redirected.id, toSpace: blank, window: nil)
        expect(store.spaceID(ofItem: redirected.id) == personal, "rerouteTab never targets a standalone space")
    }

    // promise: #412
    /// Chrome keeps chrome://extensions, settings, history and the password manager out of
    /// incognito; Cra built the incognito page for chrome://extensions and quit (#412). From an
    /// incognito window they open in the normal window in use last, which becomes the active one;
    /// pages Chrome allows there stay.
    @MainActor
    private static func chromePagesLeaveIncognito() {
        let store = AppComposition(clock: ManualScheduler()).store
        let normal = store.activeWindowID
        let normalSpace = store.focusedSpaceID(window: normal)
        let incognito = store.addIncognitoWindow(frame: nil)
        store.activeWindowID = incognito.id
        var fronted: [UUID] = []
        store.pageLeftIncognito = { fronted.append($0) }
        let extensions = store.createTab(url: "chrome://extensions", select: true, window: incognito.id)
        expect(store.spaceID(ofItem: extensions.id) == normalSpace, "chrome://extensions from incognito opens in the normal window's space")
        expect(store.selectedTabID(window: normal) == extensions.id, "and is the tab the normal window shows")
        expect(store.selectedTabID(window: incognito.id) == nil, "the incognito window keeps none")
        expect(store.activeWindowID == normal && fronted == [normal], "and the normal window comes to the front")
        let settings = store.createTab(url: "chrome://settings/privacy", in: incognito.focusedSpaceID, select: false)
        expect(store.spaceID(ofItem: settings.id) == normalSpace, "a page asked for in the incognito space by name goes too")
        store.activeWindowID = incognito.id
        let version = store.createTab(url: "chrome://version", select: true, window: incognito.id)
        expect(store.isIncognito(item: version.id) && store.activeWindowID == incognito.id, "chrome://version stays in incognito, as in Chrome")
        let web = store.createTab(url: "https://example.com", select: true, window: incognito.id)
        expect(store.isIncognito(item: web.id), "and so does a web page")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Importing a Chrome-family browser's bookmarks fills Cra's own (BookmarkStore): its bar on the
    /// Bookmarks Bar, the rest in Other Bookmarks, and importing again adds nothing twice.
    @MainActor
    private static func chromiumBookmarksImport() {
        let userData = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Chromium")
        let marks = BookmarkImport.chromium(userData: userData, browser: "Chrome")
        expect(marks.bar.map(\.title) == ["Docs", "Reading"], "the profile's bar is found under User Data")
        let bookmarks = BookmarkStore.shared
        bookmarks.importBookmarks(bar: marks.bar, other: marks.other)
        expect(bookmarks.barItems.map(\.title) == ["Docs", "Reading"], "the bar's bookmarks land on the Bookmarks Bar")
        expect(bookmarks.isBookmarked(url: "https://example.com/read"), "a folder's bookmark is found")
        expect(bookmarks.otherItems.compactMap(\.url) == ["https://example.com/other"], "the rest go into Other Bookmarks")
        let before = bookmarks.tree
        expect(bookmarks.importBookmarks(bar: marks.bar, other: marks.other) == 0 && bookmarks.tree == before,
               "importing again adds no bookmark twice")
    }

    // promise: #228
    /// Chrome 139 and later turn every Manifest V2 extension off (disable reason 1 << 23);
    /// Cra runs them (extensions-manifest-v2.patch), so an import from Chrome brings uBlock
    /// Origin over turned on unless the person had turned it off too.
    private static func chromiumManifestV2Import() {
        let profile = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Chromium/Default")
        expect(ExtensionImporter.disabledIDs(inProfile: profile) == ["bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb", "dddddddddddddddddddddddddddddddd"],
               "off only for being Manifest V2 counts as on; off by the person as well stays off")
    }

    /// Arc archives unused Today tabs on a 30-minute pass; the selected tab stays.
    @MainActor
    private static func autoArchive() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        let store = composition.store
        store.settings.autoArchiveEnabled = true
        store.settings.autoArchive = .twelveHours
        let idle = store.createTab(url: "https://example.com/idle", select: false)
        let shown = store.createTab(url: "https://example.com/shown", select: true)
        composition.startPeriodicWork {}
        func archived(_ id: UUID) -> Bool { store.item(id) == nil }
        clock.advance(by: 12 * 3600 - 1)
        expect(!archived(idle.id), "a tab is kept until it has been unused for the whole threshold")
        // The model stamps createdAt from the real clock, a moment after this one started:
        // the pass at exactly 12 h still sees the tab as fresh, the one after archives it.
        clock.advance(by: AppComposition.autoArchiveInterval + 1)
        expect(archived(idle.id), "the next pass after the threshold archives it")
        expect(!archived(shown.id), "the selected tab is never archived")
        store.settings.autoArchiveEnabled = false
        let later = store.createTab(url: "https://example.com/later", select: false)
        clock.advance(by: 48 * 3600)
        expect(!archived(later.id), "with auto-archive off nothing is archived")
    }

    // promise: #1129
    /// Library ▸ Archived Tabs' Restore leaves the window on its tab (#1129, Arc 1.176), so the restored tab isn't shown and
    /// noteShown doesn't stamp it. It came back all the same: the next 30-minute pass must not archive it again for an
    /// age from before it was archived. Restore that selects it (⇧⌘T, the command bar) stamped it already.
    @MainActor
    private static func restoredWithoutSelectingOutlivesTheNextArchivePass() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        let store = composition.store
        store.settings.autoArchiveEnabled = true
        store.settings.autoArchive = .twelveHours
        defer { store.settings.autoArchiveEnabled = false }
        let idle = store.createTab(url: "https://example.com/idle-restored", select: false)
        _ = store.createTab(url: "https://example.com/shown-while-restoring", select: true)
        composition.startPeriodicWork {}
        clock.advance(by: 12 * 3600 + AppComposition.autoArchiveInterval + 1)
        guard store.item(idle.id) == nil, store.archive.contains(where: { $0.id == idle.id }) else {
            return expect(false, "the idle tab is auto-archived first")
        }
        guard store.restoreArchived(idle.id, select: false) != nil else { return expect(false, "Restore brings it back") }
        clock.advance(by: AppComposition.autoArchiveInterval + 1)
        expect(store.item(idle.id) != nil, "a tab restored without selecting it stays past the next archive pass")
        clock.advance(by: 12 * 3600 + AppComposition.autoArchiveInterval)
        expect(store.item(idle.id) == nil, "and is archived again once it has been unused for the whole threshold since")
    }

    /// Each pass says how many tabs it sent to the Archive, for Arc's "Auto archived N tabs" toast (X, 25 Nov 2026:
    /// tabs archived overnight looked lost). The launch's pass counts too: after a night away or an update restart it
    /// is the one that archives. An empty tab leaves nothing in the Archive and isn't counted.
    @MainActor
    private static func autoArchiveCounts() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        let store = composition.store
        store.settings.autoArchiveEnabled = true
        store.settings.autoArchive = .twelveHours
        // The tabs an earlier test left in Today would count too.
        store.archiveTabs(store.allTabs().filter { $0.parentID.map { id in store.orderedSpaces.contains { $0.todayContainerID == id } } ?? false }.map(\.id), reason: .manual)
        _ = store.createTab(url: "https://example.com/night-one", select: false)
        _ = store.createTab(url: "https://example.com/night-two", select: false)
        _ = store.createTab(url: "", select: false)
        _ = store.createTab(url: "https://example.com/shown", select: true)
        // Away all night: the next launch's pass archives them.
        clock.advance(by: 13 * 3600)
        var passes: [Int] = []
        composition.startPeriodicWork(autoArchived: { passes.append($0) }) {}
        expect(passes == [2], "the launch's pass counts the two pages, not the empty tab or the selected one: \(passes)")
        _ = store.createTab(url: "https://example.com/later", select: false)
        clock.advance(by: 12 * 3600 + AppComposition.autoArchiveInterval + 1)
        expect(passes.last == 1, "a later pass counts its own: \(passes)")
        expect(passes.dropFirst().dropLast().allSatisfy { $0 == 0 }, "passes that archive nothing say 0: \(passes)")
    }

    // promise: #278
    /// 180 days, past Arc's 30 (#278): kept until the whole threshold has passed unused, archived
    /// by the next pass after it; the selected tab and pinned tabs never are.
    @MainActor
    private static func longAutoArchive() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        let store = composition.store
        store.settings.autoArchiveEnabled = true
        store.settings.autoArchive = .oneHundredEightyDays
        let idle = store.createTab(url: "https://example.com/idle-long", select: false)
        let pinned = store.createTab(url: "https://example.com/pinned-long", pinned: true, select: false)
        let shown = store.createTab(url: "https://example.com/shown-long", select: true)
        composition.startPeriodicWork {}
        func archived(_ id: UUID) -> Bool { store.item(id) == nil }
        clock.advance(by: 179 * 86400)
        expect(!archived(idle.id), "a Today tab unused for 179 days is kept at 180")
        clock.advance(by: 86400 + AppComposition.autoArchiveInterval + 1)
        expect(archived(idle.id), "the next pass after 180 days archives it")
        expect(!archived(shown.id), "the selected tab is never archived")
        expect(!archived(pinned.id), "pinned tabs are never auto-archived")
    }

    // promise: #693
    /// Each profile's own "Archive tabs after", as in Arc: a space on a Work profile set to 7 days keeps
    /// its tabs while the Default space's go after 12 hours, and a profile set to Never keeps them all.
    @MainActor
    private static func profileAutoArchive() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        let store = composition.store
        let work = store.createProfile(name: "Work")
        let school = store.createProfile(name: "School")
        let profiles = store.profiles.map(\.id)
        store.settings.setAutoArchive(.after(.twelveHours), profileID: nil, otherProfiles: profiles)
        store.settings.setAutoArchive(.after(.sevenDays), profileID: work.id, otherProfiles: profiles)
        store.settings.setAutoArchive(.never, profileID: school.id, otherProfiles: profiles)
        let home = store.focusedSpaceID
        var workSpace = store.createSpace(title: "Work", emoji: "", focus: false)
        workSpace.profileID = work.id
        store.updateSpace(workSpace)
        var schoolSpace = store.createSpace(title: "School", emoji: "", focus: false)
        schoolSpace.profileID = school.id
        store.updateSpace(schoolSpace)
        let personal = store.createTab(url: "https://example.com/personal", in: home, select: false)
        let job = store.createTab(url: "https://example.com/job", in: workSpace.id, select: false)
        let homework = store.createTab(url: "https://example.com/homework", in: schoolSpace.id, select: false)
        composition.startPeriodicWork {}
        func archived(_ id: UUID) -> Bool { store.item(id) == nil }
        clock.advance(by: 12 * 3600 + AppComposition.autoArchiveInterval + 1)
        expect(archived(personal.id), "the Default space's tab goes after Default's 12 hours")
        expect(!archived(job.id), "the Work space's tab stays: Work archives after 7 days")
        clock.advance(by: 7 * 86400)
        expect(archived(job.id), "after 7 days the Work tab goes too")
        expect(!archived(homework.id), "School's Never keeps its tab")
    }

    // promise: #136
    /// Tab sleeping asks the windows once a minute; like Arc, it has no switch.
    @MainActor
    private static func tabSleepCadence() {
        let clock = ManualScheduler()
        let composition = AppComposition(clock: clock)
        var passes = 0
        composition.startPeriodicWork { passes += 1 }
        clock.advance(by: 59)
        expect(passes == 0, "no pass before the first minute")
        clock.advance(by: 1)
        expect(passes == 1, "a pass every minute")
        clock.advance(by: 9 * 60)
        expect(passes == 10, "ten passes in ten minutes")
        composition.startPeriodicWork { passes += 100 }
        expect(clock.pendingCount == 2, "starting again replaces the timers instead of adding to them")
    }

    // promise: #136
    /// Tabs rest on Arc 1.171's own numbers (#136): a page out of sight 30 minutes is voted to
    /// freeze, one out of sight 4 hours sleeps, and the 10 tabs used last are never touched.
    private static func tabRestTimes() {
        expect(AppComposition.tabFreezeAfter == 30 * 60, "a hidden page is voted to freeze after 30 minutes, Arc's timeToFreezeTab")
        expect(TabSleepPolicy.timer(AppSettings().tabSleepAfter).hiddenFor == 4 * 3600 && AppSettings().tabSleepTimerEnabled,
               "a hidden page sleeps after 4 hours, with no setting to turn on, Arc's timeToDiscardTab")
        expect(TabSleepPolicy.protectedRecentTabs == 10 && TabSleepPolicy.timer(AppSettings().tabSleepAfter).keepsRecentTabs,
               "the 10 tabs used last keep their pages, Arc's protectedLRUTabCount")
    }

    /// The integrity check stays quiet through ordinary changes and names a broken link.
    @MainActor
    private static func integrity() {
        let store = AppComposition(clock: ManualScheduler()).store
        expect(store.integrityProblems().isEmpty, "a fresh sidebar is sound")
        let a = store.createTab(url: "https://example.com/a")
        let b = store.createTab(url: "https://example.com/b", pinned: true)
        store.createTab(url: "https://example.com/c", select: false)
        store.archiveTab(a.id, reason: .manual)
        store.reopenLastArchived()
        expect(store.integrityProblems().isEmpty, "creating, pinning, archiving and reopening keep it sound")
        var parent = store.item(b.parentID!)!
        parent.children.removeAll { $0 == b.id }
        store.items[parent.id] = parent
        let problems = store.integrityProblems()
        expect(problems.count == 1 && problems[0].contains("not listed by its parent"), "a tab its parent lost is reported")
        parent.children.append(b.id)
        store.items[parent.id] = parent
        let today = store.focusedSpace.todayContainerID
        var other = store.item(today)!
        other.children.append(b.id)
        store.items[today] = other
        expect(store.integrityProblems().contains { $0.contains("listed by both") }, "a tab listed by two parents is reported")
        other.children.removeLast()
        store.items[today] = other
        let second = store.createSpace(title: "Second", emoji: "2", focus: false)
        store.prefs.windows[0].selectedTabPerSpace[second.id] = b.id
        expect(store.integrityProblems().contains { $0.contains("lives elsewhere") }, "a window selecting another space's tab is reported")
    }

    /// Every date the store writes comes from its clock.
    @MainActor
    private static func stampsUseTheClock() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        clock.advance(by: 86400)
        let a = store.createTab(url: "https://example.com/a"), b = store.createTab(url: "https://example.com/b")
        expect(store.item(b.id)?.tab?.timeLastActiveAt == clock.now, "selecting a tab stamps it with the clock")
        let split = store.createSplit(with: [a.id, b.id])
        expect(split?.split?.timeLastActiveAt == clock.now, "a new split is stamped with the clock")
        store.recordVisit(url: "https://example.com/a", title: "A", profile: nil)
        expect(store.history["https://example.com/a"]?.lastVisit == clock.now, "history visits use the clock")
        store.archiveLittleWindowPage(url: "https://example.com/little", title: "Little", profile: nil)
        expect(store.archive.first?.archivedAt == clock.now, "a Little Window's page is archived at the clock's time")
        let incognito = store.addIncognitoWindow(frame: nil)
        expect(incognito.focusedSpaceID.flatMap { store.spaces[$0] }?.createdAt == clock.now, "an incognito space is made at the clock's time")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #1019
    /// A Little Window's archived page keeps the profile it was on, so another profile's ⌘T doesn't suggest it; one
    /// archived before Cra kept it is still suggested everywhere. Tabs closed in a space go by that space's profile.
    @MainActor
    private static func littleWindowArchiveKeepsItsProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        store.archiveLittleWindowPage(url: "https://example.com/work-little", title: "Work little", profile: work.id)
        store.archiveLittleWindowPage(url: "https://example.com/home-little", title: "Home little", profile: nil)
        store.appendArchived(ArchivedItem(archivedAt: Date(timeIntervalSince1970: 1_700_000_000), reason: .manual, sourceSpaceID: nil,
                                          wasPinned: false, item: SidebarItem.tab("https://example.com/old-little", title: "Old", parent: nil),
                                          fromLittleWindow: true))
        func suggested(_ profile: UUID?) -> Set<String> {
            Set(store.archive.filter { CommandBarProfileScope.suggests($0, spaceProfile: { store.profileID(space: $0) }, on: profile) }
                .compactMap { $0.item.tab?.url })
        }
        expect(store.archive.first { $0.item.tab?.url == "https://example.com/work-little" }?.sourceProfile == work.id.uuidString,
               "the Little Window's profile is kept on its entry")
        expect(suggested(work.id) == ["https://example.com/work-little", "https://example.com/old-little"], "Work's bar: \(suggested(work.id))")
        expect(suggested(nil) == ["https://example.com/home-little", "https://example.com/old-little"], "Default's bar: \(suggested(nil))")
        let fresh = store.createProfile(name: "Fresh")
        expect(suggested(fresh.id) == ["https://example.com/old-little"], "a new profile gets none of the others' Little Window pages")
    }

    /// Linear loads as "Linear" and puts the issue's title in after its load ended: the visit saved with
    /// "Linear" takes the issue's (HistoryTitle), so the pinned tab's recent pages card lists the issues.
    /// A page with no visit gets none, and the visit keeps its count and date (30 Nov 2026).
    @MainActor
    private static func aLateTitleRetitlesTheVisit() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let url = "https://linear.app/cra/issue/CRA-12/command-bar-jumps"
        store.recordVisit(url: url, title: "Linear", profile: nil)
        let visited = store.history[url]
        clock.advance(by: 1)
        store.retitleVisit(url: url, title: "CRA-12 Command bar jumps")
        expect(store.history[url]?.title == "CRA-12 Command bar jumps", "the visit takes the title the page set after its load")
        expect(store.history[url]?.visitCount == visited?.visitCount && store.history[url]?.lastVisit == visited?.lastVisit,
               "and stays one visit, at the time it was made")
        store.retitleVisit(url: "https://linear.app/cra/issue/CRA-13/other", title: "CRA-13 Other")
        expect(store.history["https://linear.app/cra/issue/CRA-13/other"] == nil, "an address the page moved to is no visit")
        store.retitleVisit(url: url, title: "")
        expect(store.history[url]?.title == "CRA-12 Command bar jumps", "an empty title leaves it")
    }

    // promise: #609
    /// A page's history entry keeps the profiles it was visited in, so a space's ⌘T suggests only its
    /// own profile's pages (CommandBarProfileScope). One visited on two profiles is suggested on both.
    @MainActor
    private static func visitsRememberTheirProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        store.recordVisit(url: "https://example.com/work", title: "Work page", profile: work.id)
        store.recordVisit(url: "https://example.com/home", title: "Home page", profile: nil)
        store.recordVisit(url: "https://example.com/both", title: "Both", profile: nil)
        store.recordVisit(url: "https://example.com/both", title: "Both", profile: work.id)
        store.recordVisit(url: "https://example.com/both", title: "Both", profile: work.id)
        let suggested = { (profile: UUID?) in
            Set(store.history.values.filter { CommandBarProfileScope.suggests($0, on: profile) }.map(\.url))
        }
        expect(suggested(work.id) == ["https://example.com/work", "https://example.com/both"], "Work's bar: \(suggested(work.id))")
        expect(suggested(nil) == ["https://example.com/home", "https://example.com/both"], "Default's bar: \(suggested(nil))")
        expect(store.history["https://example.com/both"]?.profiles == ["default", work.id.uuidString], "each profile once, in visit order")
        expect(store.history["https://example.com/both"]?.visitCount == 3, "visits still count across profiles")
    }

    // promise: #729
    /// history.json from before #609 has no profiles, so every profile's ⌘T suggested it. At launch each
    /// such entry takes the profiles whose Chromium History has its page: Work's page is suggested on
    /// Work only, Default's on Default only; one no History has stays on every profile. A History that
    /// can't be read changes nothing.
    @MainActor
    private static func historyFromBeforeProfilesTakesThemFromChromium() {
        func old(_ url: String) -> HistoryEntry {
            HistoryEntry(url: url, title: "Old", lastVisit: Date(timeIntervalSince1970: 1_700_000_000), visitCount: 2)
        }
        let urls = ["https://example.com/work-only", "https://example.com/home-only", "https://example.com/expired"]
        JSONStore<[HistoryEntry]>("history.json").saveNow(urls.map(old))
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cra-chromium-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func history(_ folder: String, _ pages: [String]) {
            let dir = root.appendingPathComponent(folder, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var db: OpaquePointer?
            sqlite3_open(dir.appendingPathComponent("History").path, &db)
            sqlite3_exec(db, "CREATE TABLE urls (id INTEGER PRIMARY KEY, url LONGVARCHAR, title LONGVARCHAR)", nil, nil, nil)
            for p in pages { sqlite3_exec(db, "INSERT INTO urls (url, title) VALUES ('\(p)', '')", nil, nil, nil) }
            sqlite3_close(db)
        }
        func attribute() {
            var finished = false
            store.attributeHistoryProfiles(chromium: root) { finished = true }
            let deadline = Date().addingTimeInterval(10)
            while !finished && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
            expect(finished, "the attribution finishes")
        }
        func suggested(_ profile: UUID?) -> Set<String> {
            Set(store.history.values.filter { urls.contains($0.url) && CommandBarProfileScope.suggests($0, on: profile) }.map(\.url))
        }
        expect(urls.allSatisfy { store.history[$0]?.profiles == nil }, "entries from before #609 load with no profile")

        // Work's History is there but isn't a Chromium History: nothing changes.
        try? FileManager.default.createDirectory(at: root.appendingPathComponent(work.directoryName), withIntermediateDirectories: true)
        try? Data("not a database".utf8).write(to: root.appendingPathComponent(work.directoryName).appendingPathComponent("History"))
        history("Default", ["https://example.com/home-only"])
        attribute()
        expect(urls.allSatisfy { store.history[$0]?.profiles == nil }, "an unreadable History changes nothing")

        try? FileManager.default.removeItem(at: root.appendingPathComponent(work.directoryName))
        history(work.directoryName, ["https://example.com/work-only", "https://example.com/other"])
        attribute()
        expect(suggested(work.id) == ["https://example.com/work-only", "https://example.com/expired"], "Work's bar: \(suggested(work.id))")
        expect(suggested(nil) == ["https://example.com/home-only", "https://example.com/expired"], "Default's bar: \(suggested(nil))")
        expect(store.history["https://example.com/work-only"]?.visitCount == 2, "the entry keeps its visits")
    }

    /// A file that can't be read or written says so (a fault) instead of failing silently.
    private static func persistenceFaults() {
        let before = CraLog.faultCount
        try? Data("{ not json".utf8).write(to: AppPaths.file("broken.json"))
        let loaded = JSONStore<[String]>("broken.json").load(or: { ["fallback"] })
        expect(loaded == ["fallback"] && FileManager.default.fileExists(atPath: AppPaths.file("broken.json.corrupt").path),
               "a corrupt file is set aside and the fallback used")
        expect(CraLog.faultCount == before + 1, "and the log has a fault for it")
        JSONStore<[Double]>("nan.json").saveNow([.nan])
        expect(CraLog.faultCount == before + 2, "a value JSON can't hold is a fault, not a silent skip")
        JSONStore<[String]>("missing-folder/x.json").saveNow(["x"])
        expect(CraLog.faultCount == before + 3, "a write that fails is a fault")
    }

    @MainActor
    private static func mcpExcludesPrivateTabs() {
        let store = AppComposition(clock: ManualScheduler()).store
        let normal = store.createTab(url: "https://example.com/public")
        let privateWindow = store.addIncognitoWindow(frame: nil)
        let secret = store.createTab(url: "https://example.com/private", window: privateWindow.id)
        expect(store.mcpTab(normal.id)?.id == normal.id, "MCP accepts a normal tab")
        expect(store.mcpTab(secret.id) == nil, "MCP refuses private tabs even by known ID")
        expect(!store.allTabs().filter { store.mcpTab($0.id) != nil }.contains { $0.id == secret.id },
               "MCP discovery excludes private tabs")
        expect(store.mcpTab(UUID()) == nil, "MCP refuses unknown IDs")
        expect(store.spaces.values.allSatisfy { store.mcpTab($0.todayContainerID) == nil },
               "MCP refuses containers")
    }

    // promise: #620
    /// Each Chrome profile has its own incognito: an incognito window opened from a space with a profile of
    /// its own loads in that profile's off-the-record one, with its extensions and their "Allow in Incognito".
    /// Cra put every incognito window in Default's, so a profile's extensions found nothing to work on there.
    @MainActor
    private static func incognitoKeepsItsSpacesProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        let fromWork = store.addIncognitoWindow(frame: nil, profileID: work.id)
        let space = fromWork.focusedSpaceID!
        expect(store.isIncognito(space: space), "a window of its own, incognito")
        expect(store.profileDirectoryName(space: space) == work.directoryName, "in Work's profile, whose off-the-record one it uses")
        expect(store.profilePath(space: space) == store.profilePath(profile: work.id), "its pages load from Work's folder")
        expect(store.profileID(space: space) == work.id, "and it counts as Work's for extensions and profile choices")
        let tab = store.createTab(url: "https://example.com/private", window: fromWork.id)
        expect(store.profileDirectoryName(item: tab.id) == work.directoryName && store.isIncognito(item: tab.id), "and so do its tabs")
        let fromDefault = store.addIncognitoWindow(frame: nil)
        expect(store.profileDirectoryName(space: fromDefault.focusedSpaceID!) == "Default"
               && store.profilePath(space: fromDefault.focusedSpaceID!) == nil, "from a space on Default it is Default's, as before")
        let gone = store.addIncognitoWindow(frame: nil, profileID: UUID())
        expect(store.profileDirectoryName(space: gone.focusedSpaceID!) == "Default", "a profile that is gone falls back to Default")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #954
    /// Arc's Blank Window takes the profile of the space it was opened from (measured in Arc 1.174.3, discussion
    /// #728): from a space on Work its pages load in Work's cookies. Cra opened every Blank Window on Default.
    @MainActor
    private static func blankWindowKeepsItsSpacesProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        let fromWork = store.addBlankWindow(frame: nil, profileID: work.id)
        let space = fromWork.focusedSpaceID!
        expect(store.isBlank(space: space) && !store.isIncognito(space: space), "a Blank Window, not incognito")
        expect(store.profileDirectoryName(space: space) == work.directoryName, "in Work's profile")
        expect(store.profilePath(space: space) == store.profilePath(profile: work.id), "its pages load from Work's folder")
        let tab = store.createTab(url: "https://example.com/signed-in", window: fromWork.id)
        expect(store.profileDirectoryName(item: tab.id) == work.directoryName, "and so do its tabs")
        let fromDefault = store.addBlankWindow(frame: nil)
        expect(store.profileDirectoryName(space: fromDefault.focusedSpaceID!) == "Default", "from a space on Default it is Default's")
        let gone = store.addBlankWindow(frame: nil, profileID: UUID())
        expect(store.profileDirectoryName(space: gone.focusedSpaceID!) == "Default", "a profile that is gone falls back to Default")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Waits for every write queued on the persistence queue (it is serial).
    private static func drainWrites() { JSONStore<[String]>("drain.json").saveNow([]) }

    /// The saved sidebar.json's title for a tab, nil when the file doesn't have the tab.
    private static func savedTitle(_ id: UUID, file: String = "sidebar.json") -> String? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        let doc = try? d.decode(SidebarDocument.self, from: Data(contentsOf: AppPaths.file(file)))
        return doc?.items.first { $0.id == id }?.tab?.savedTitle
    }

    /// A page's title and address churn: the store builds sidebar.json's document once, when the
    /// 2 s quiet debounce fires, not on every change (each build walked every item on the main thread).
    @MainActor
    private static func sidebarSaveWaitsForQuiet() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let tab = store.createTab(url: "https://example.com/quiet", select: false)
        clock.advance(by: 5)
        drainWrites()
        let before = store.sidebarSnapshots
        for i in 1...50 { store.updateTab(tab.id, url: "https://example.com/quiet?\(i)", title: "Quiet \(i)") }
        store.setFaviconKey(tab.id, "quiet-icon")
        expect(store.sidebarSnapshots == before, "a burst of title and address changes builds no document yet")
        clock.advance(by: 1.9)
        drainWrites()
        expect(store.sidebarSnapshots == before && savedTitle(tab.id) != "Quiet 50", "nor writes before 2 s of quiet")
        clock.advance(by: 0.2)
        drainWrites()
        expect(store.sidebarSnapshots == before + 1, "the burst builds one document when the debounce fires")
        expect(savedTitle(tab.id) == "Quiet 50", "and that one write has the last title")
        clock.advance(by: 30)
        expect(store.sidebarSnapshots == before + 1, "nothing more is written while nothing changes")
    }

    /// A title that changes every second (a ticking clock, an unread count) used to postpone the
    /// trailing 2 s debounce forever, so a crash lost everything since it started. The write now
    /// comes at least every 10 s, and the .bak isn't re-copied by every one of them.
    @MainActor
    private static func sidebarSaveHasAMaxWait() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let tab = store.createTab(url: "https://example.com/ticking", select: false)
        clock.advance(by: 5)
        drainWrites()
        let bak = AppPaths.file("sidebar.json.bak")
        let firstBak = try? Data(contentsOf: bak)
        var stalest = 0
        for second in 1...30 {
            store.updateTab(tab.id, title: "Tick \(second)")
            clock.advance(by: 1)
            drainWrites()
            let saved = savedTitle(tab.id).flatMap { Int($0.replacingOccurrences(of: "Tick ", with: "")) } ?? 0
            stalest = max(stalest, second - saved)
        }
        expect(stalest <= 10, "a title changing every second still reaches disk within 10 s (was \(stalest) s behind)")
        expect(firstBak != nil && (try? Data(contentsOf: bak)) == firstBak,
               "the .bak keeps the copy from the first write instead of being re-copied every save")
    }

    /// Incognito tabs never reach sidebar.json (#46's review: updateTab saved every item), and
    /// what older versions left there goes on load instead of turning into a normal tab.
    @MainActor
    private static func incognitoStaysOffDisk() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let normal = store.createTab(url: "https://example.com/normal")
        let window = store.addIncognitoWindow(frame: nil)
        let secret = store.createTab(url: "https://example.com/secret", in: window.focusedSpaceID, select: false)
        store.updateTab(secret.id, url: "https://example.com/secret-later", title: "Secret")
        store.setThemeColor(secret.id, "#101010")
        expect(store.item(secret.id)?.tab?.themeColor == nil, "an incognito tab keeps no toolbar colour")
        store.setThemeColor(normal.id, "#203040")
        store.updateTab(normal.id, title: "Normal")
        // Both save on a 2 s debounce on the clock, then write on the persistence queue.
        clock.advance(by: 2.5)
        drainWrites()
        // JSONEncoder writes "/" as "\/".
        let saved = ((try? String(contentsOf: AppPaths.file("sidebar.json"), encoding: .utf8)) ?? "").replacingOccurrences(of: "\\/", with: "/")
        expect(saved.contains("https://example.com/normal") && saved.contains("#203040"), "a normal tab and its toolbar colour are saved")
        expect(!saved.contains("example.com/secret") && !saved.contains("Secret"), "nothing of the incognito tab is")
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.item(normal.id)?.tab?.themeColor == "#203040", "the toolbar colour reads back after a relaunch")

        // What 0.1.23 left behind when it crashed with an incognito window open.
        var container = SidebarItem.container(.today(spaceID: UUID()))
        let leftover = SidebarItem.tab("https://example.com/left-behind", title: "Left behind", parent: container.id)
        container.children = [leftover.id]
        store.items[container.id] = container
        store.items[leftover.id] = leftover
        store.repair()
        expect(store.item(container.id) == nil && store.item(leftover.id) == nil, "a gone space's container goes with its tabs")
        expect(!store.allTabs().contains { $0.tab?.url == "https://example.com/left-behind" }, "rather than landing in a space")
        expect(store.item(secret.id) != nil, "an open incognito window keeps its tabs")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #999
    /// Settings ▸ Links ▸ "Group links you ⌘-click" (after Dia 1.58.1): a link ⌘-clicked in a loose Today tab makes a
    /// "Group N" folder in that tab's place, open, with the tab and then the link's in it; more links from it go to
    /// its end. A move inside the group keeps it; down to one tab, it goes and that tab is back in its place. A group
    /// someone renames stays. Off, nothing is grouped (a pinned tab's links: pinnedLinkGroupsGather).
    @MainActor
    private static func linkGroupsFormAndGo() {
        let store = AppComposition(clock: ManualScheduler()).store
        let space = store.focusedSpace
        let a = store.createTab(url: "https://a.example/", select: false)
        let source = store.createTab(url: "https://source.example/", select: false)
        expect(store.linkGroupSlot(for: source.id) == nil, "off, a ⌘-clicked link isn't grouped")
        store.settings.groupCommandClickedLinks = true
        let before = store.children(of: space.todayContainerID).map(\.id)
        let at = before.firstIndex(of: source.id) ?? -1
        func click(from tab: UUID, _ url: String) -> SidebarItem? {
            guard let slot = store.linkGroupSlot(for: tab) else { return nil }
            return store.createTab(url: url, select: false, parent: slot.parent, index: slot.index, referrer: tab)
        }
        guard let l1 = click(from: source.id, "https://one.example/") else { return expect(false, "a Today tab's link is grouped") }
        let today = store.children(of: space.todayContainerID)
        guard today.indices.contains(at), let group = Optional(today[at]), group.isLinkGroup else {
            return expect(false, "the group is in the tab's place in Today")
        }
        expect(group.title == "Group 1" && store.isExpanded(group.id), "named Group 1 and open")
        expect(group.children == [source.id, l1.id], "the tab, then its link's tab")
        expect(today.contains { $0.id == a.id } && !today.contains { $0.id == source.id }, "the other tabs stay where they were")
        guard let l2 = click(from: source.id, "https://two.example/") else { return expect(false, "a second link is grouped") }
        expect(store.item(group.id)?.children == [source.id, l1.id, l2.id], "a second link goes to the group's end")
        store.moveItem(l2.id, to: group.id, index: 0)
        expect(store.item(group.id)?.children == [l2.id, source.id, l1.id], "a move inside the group keeps it")
        store.archiveTab(l1.id, reason: .manual)
        expect(store.item(group.id)?.isLinkGroup == true, "with two tabs left it stays")
        store.archiveTab(l2.id, reason: .manual)
        expect(store.item(group.id) == nil, "down to one tab, the group goes")
        expect(store.children(of: space.todayContainerID).map(\.id) == before, "and the tab is back in its place")

        // Renamed, it's a folder to keep.
        guard let l3 = click(from: source.id, "https://three.example/"), let kept = store.item(source.id)?.parentID else {
            return expect(false, "a new group forms")
        }
        expect(store.item(kept)?.title == "Group 1", "Group 1 is free again")
        store.rename(kept, to: "Research")
        store.archiveTab(l3.id, reason: .manual)
        expect(store.item(kept)?.title == "Research" && store.item(kept)?.isLinkGroup == false && store.item(kept)?.children == [source.id],
               "a renamed group stays when its links go")

        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    // promise: #999
    /// brady-sewall on #999: links ⌘-clicked in a pinned tab or a favorite (a pinned YouTube, say) group in Today the way
    /// Dia 1.58.2 does it, and the pinned tab or favorite stays where it is. The first link opens loose where new tabs go;
    /// the second makes "Group N" in its place with both; later ones go to the group's end, also after a relaunch. The
    /// group goes at one tab like any other, and the next link starts over with a loose tab. Off, nothing is grouped.
    @MainActor
    private static func pinnedLinkGroupsGather() {
        let store = AppComposition(clock: ManualScheduler()).store
        let space = store.focusedSpace
        store.settings.newTabsAtTop = true
        let loose = store.createTab(url: "https://loose.example/", select: false)
        let youtube = store.createTab(url: "https://youtube.example/", pinned: true, select: false)
        let mail = store.createTab(url: "https://mail.example/", select: false, parent: space.favoritesContainerID)
        // What BrowserManager does with a ⌘-click: the group's slot, or where new tabs go and then tell the store.
        func click(from tab: UUID, _ url: String) -> SidebarItem {
            if let slot = store.linkGroupSlot(for: tab) {
                return store.createTab(url: url, select: false, parent: slot.parent, index: slot.index, referrer: tab)
            }
            let opened = store.createTab(url: url, select: false, referrer: tab)
            store.linkOpenedUngrouped(opened.id, from: tab)
            return opened
        }
        func today() -> [UUID] { store.children(of: space.todayContainerID).map(\.id) }
        let base = today()
        expect(base.first == loose.id, "Today starts with the loose tab on top")
        let off1 = click(from: youtube.id, "https://youtube.example/off1"), off2 = click(from: youtube.id, "https://youtube.example/off2")
        expect(today() == [off2.id, off1.id] + base, "off, a pinned tab's links aren't grouped")
        store.archiveTab(off1.id, reason: .manual)
        store.archiveTab(off2.id, reason: .manual)

        store.settings.groupCommandClickedLinks = true
        let pinnedBefore = store.children(of: space.pinnedContainerID).map(\.id)
        let v1 = click(from: youtube.id, "https://youtube.example/v1")
        expect(today() == [v1.id] + base, "the first link opens loose at the top of Today")
        let v2 = click(from: youtube.id, "https://youtube.example/v2")
        guard let groupID = store.item(v1.id)?.parentID, let group = store.item(groupID), group.isLinkGroup else {
            return expect(false, "the second link gathers the first into a link group")
        }
        expect(today() == [groupID] + base, "the group is in the first link's place")
        expect(group.title == "Group 1" && store.isExpanded(groupID) && group.children == [v1.id, v2.id], "named Group 1, open, both links")
        expect(store.children(of: space.pinnedContainerID).map(\.id) == pinnedBefore, "the pinned tab stays where it was")
        let v3 = click(from: youtube.id, "https://youtube.example/v3")
        expect(store.item(groupID)?.children == [v1.id, v2.id, v3.id], "a third link joins the group's end")

        let m1 = click(from: mail.id, "https://mail.example/m1"), m2 = click(from: mail.id, "https://mail.example/m2")
        let mailGroup = store.item(m1.id)?.parentID
        expect(mailGroup != nil && mailGroup != groupID && store.item(m2.id)?.parentID == mailGroup
               && mailGroup.flatMap(store.item)?.title == "Group 2", "a favorite's links make a group of their own")
        expect(store.item(mail.id)?.parentID == space.favoritesContainerID, "the favorite stays a favorite")

        // A relaunch: the next link still finds its group.
        store.saveAll()
        let restored = AppComposition(clock: ManualScheduler()).store
        let slot = restored.linkGroupSlot(for: youtube.id)
        expect(slot?.parent == groupID && slot?.index == 3, "after a relaunch the next link joins the same group")

        let groupAt = today().firstIndex(of: groupID)
        store.archiveTab(v3.id, reason: .manual)
        store.archiveTab(v2.id, reason: .manual)
        expect(store.item(groupID) == nil && groupAt != nil && today().firstIndex(of: v1.id) == groupAt,
               "down to one tab, the group goes and that tab is back in its place")
        let v4 = click(from: youtube.id, "https://youtube.example/v4")
        expect(store.item(v4.id)?.parentID == space.todayContainerID && store.item(v1.id)?.parentID == space.todayContainerID,
               "the next link starts over loose; the tab left over isn't gathered")
        let v5 = click(from: youtube.id, "https://youtube.example/v5")
        expect(store.item(v4.id)?.parentID == store.item(v5.id)?.parentID && store.item(v5.id)?.parentID.flatMap(store.item)?.title == "Group 1",
               "and the one after gathers it into a new Group 1")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    // promise: #172
    /// A Little Window loads in the profile of the space it opens into and a Peek in its tab's
    /// (#172): the store answers both with that profile's Chromium folder, nil for Default, and
    /// the Little Window's profile chip names the page's profile from that folder.
    @MainActor
    private static func littleWindowProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.createSpace(title: "Little Home", emoji: "🏠", focus: false).id
        store.setProfile(nil, forSpace: home)
        let homeTab = store.createTab(url: "https://example.com/home", in: home, select: false)
        expect(store.profilePath(space: home) == nil && store.profilePath(item: homeTab.id) == nil && store.profileID(item: homeTab.id) == nil,
               "a space on the Default profile gives its Little Windows and Peeks no profile folder (#172)")

        let work = store.createProfile(name: "Little Work")
        let space = store.createSpace(title: "Little Work", emoji: "💼", focus: false).id
        store.setProfile(work.id, forSpace: space)
        let tab = store.createTab(url: "https://example.com/work", in: space, select: false)
        let folder = store.profilePath(space: space)
        expect(folder != nil && folder == store.profilePath(profile: work.id) && store.profilePath(item: tab.id) == folder,
               "a Little Window opened into a space and a Peek from its tab load in that space's profile folder (#172)")
        expect(store.profileID(item: tab.id) == work.id && store.profileID(path: folder) == work.id,
               "the page's profile reads back from its folder, for the Little Window's profile chip (#172)")
        expect(store.profileID(path: nil) == nil && store.profilePath(profile: UUID()) == nil,
               "Default, and a profile that is gone, have no folder (#172)")
        store.deleteSpace(space)
        store.deleteSpace(home)
        store.deleteProfile(work.id)
    }

    // promise: #375
    /// Arc's per-profile "New documents" (#375): the command bar offers the app of the focused space's
    /// profile, and deleting a profile drops its choice.
    @MainActor
    private static func newDocumentApps() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.createSpace(title: "Docs Home", emoji: "🏠", focus: false).id
        store.setProfile(nil, forSpace: home)
        let work = store.createProfile(name: "Docs Work")
        let space = store.createSpace(title: "Docs Work", emoji: "💼", focus: false).id
        store.setProfile(work.id, forSpace: space)
        store.settings.setNewDocumentApp(.notionPage, profileID: work.id)
        store.settings.setNewDocumentApp(.googleDoc, profileID: nil)
        expect(store.profileID(space: space) == work.id && store.settings.newDocumentApp(profileID: store.profileID(space: space)) == .notionPage,
               "a space on a profile makes that profile's New documents app (#375)")
        expect(store.profileID(space: home) == nil && store.settings.newDocumentApp(profileID: store.profileID(space: home)) == .googleDoc,
               "a space on Default makes Default's (#375)")
        store.deleteSpace(space)
        store.deleteProfile(work.id)
        expect(store.settings.newDocumentApps == ["Default": .googleDoc], "deleting a profile drops its New documents app (#375)")
        store.settings.setNewDocumentApp(nil, profileID: nil)
        store.deleteSpace(home)
    }

    // promise: #170
    /// The theme editor (#170): a change shows at once but goes to disk only when the editor
    /// commits; Escape or Cancel puts the stored theme back, and a save in between keeps it off disk.
    @MainActor
    private static func themePreview() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let id = store.focusedSpace.id, stored = store.focusedSpace.theme
        let red = SpaceThemeVariants.theme(key: ["#F25E6B"], intensity: 0.8, noise: 0, appearance: "light")
        func savedTheme() -> SpaceTheme? {
            store.save()
            clock.advance(by: 2.5)
            drainWrites()
            let d = JSONDecoder()
            d.dateDecodingStrategy = .iso8601
            let doc = try? d.decode(SidebarDocument.self, from: Data(contentsOf: AppPaths.file("sidebar.json")))
            return doc?.spaces.first { $0.id == id }?.theme
        }
        store.previewTheme(red, forSpace: id)
        expect(store.space(id)?.theme == red, "a previewed theme shows at once")
        store.rename(store.createTab(url: "https://example.com/during").id, to: "During")
        expect(savedTheme() == stored, "a save while the editor is open writes the stored theme")
        store.endThemePreview(forSpace: id, keep: false)
        expect(store.space(id)?.theme == stored, "Escape puts the stored theme back")
        let blue = SpaceThemeVariants.theme(key: ["#6CBAD9"], intensity: 0.8, noise: 0, appearance: "light")
        store.previewTheme(red, forSpace: id)
        store.previewTheme(blue, forSpace: id)
        store.endThemePreview(forSpace: id, keep: false)
        expect(store.space(id)?.theme == stored, "several changes undo to the theme from before the editor opened")
        store.previewTheme(blue, forSpace: id)
        store.endThemePreview(forSpace: id, keep: true)
        expect(store.space(id)?.theme == blue && savedTheme() == blue, "a commit keeps the theme and writes it")
        store.previewTheme(red, forSpace: id)
        if var s = store.space(id) { s.title = "Saved"; s.theme = red; store.updateSpace(s) }
        store.endThemePreview(forSpace: id, keep: false)
        expect(store.space(id)?.theme == red && savedTheme() == red, "Save in the sheet writes the theme and ends the preview")
    }

    /// Tabs on one host keep their own icons (GitHub #211: every AWS console or localhost tab
    /// took the icon the last one loaded).
    @MainActor
    private static func tabFavicons() {
        let store = AppComposition(clock: ManualScheduler()).store
        let rds = store.createTab(url: "https://console.aws.amazon.com/rds/home", pinned: true, select: false)
        let eks = store.createTab(url: "https://console.aws.amazon.com/eks/home", pinned: true, select: false)
        let rdsIcon = FaviconKey.key(site: "console.aws.amazon.com", tabID: rds.id)
        let eksIcon = FaviconKey.key(site: "console.aws.amazon.com", tabID: eks.id)
        store.setFaviconKey(rds.id, rdsIcon)
        store.setFaviconKey(eks.id, eksIcon)
        expect(store.item(rds.id)?.tab?.iconKey == rdsIcon && store.item(eks.id)?.tab?.iconKey == eksIcon && rdsIcon != eksIcon,
               "two tabs on one host show their own icons")
        store.updateTab(rds.id, url: "https://console.aws.amazon.com/rds/home#databases", title: "Databases")
        expect(store.item(rds.id)?.tab?.faviconKey == rdsIcon, "a page on the same host keeps the tab's icon until its own loads")
        store.updateTab(rds.id, url: "https://example.org/")
        expect(store.item(rds.id)?.tab?.faviconKey == "example.org", "another host shows that site's icon")
        expect(store.item(eks.id)?.tab?.faviconKey == eksIcon, "and the other tab never changes")
    }

    // promise: #54
    /// Edit Pinned URL… (#54, PR #55 by Anoninz): a new pinned URL keeps the item's
    /// name, icon, colour and place, and survives a relaunch.
    @MainActor
    private static func pinnedURL() {
        let store = AppComposition(clock: ManualScheduler()).store
        let folder = store.createFolder(named: "Links", in: store.focusedSpace.pinnedContainerID)
        let pinned = store.createTab(url: "https://example.com/old", title: "Old page", pinned: true, select: false, parent: folder.id)
        store.rename(pinned.id, to: "My link")
        store.setCustomIcon("custom-test", for: pinned.id)
        store.setTileColor("#123456", for: [pinned.id])
        let before = store.item(pinned.id)!
        let order = store.children(of: folder.id).map(\.id)
        expect(store.setPinnedURL(pinned.id, to: "https://example.org/new?q=1#section"), "a pinned tab takes a new pinned URL")
        let after = store.item(pinned.id)!
        expect(after.tab?.savedURL == "https://example.org/new?q=1#section" && after.tab?.url == after.tab?.savedURL,
               "a tab on its pinned page goes to the new one")
        expect(after.tab?.savedTitle == "" && after.tab?.faviconKey == "example.org", "and drops the old page's title and icon")
        expect(after.title == before.title && after.parentID == before.parentID && after.tab?.customIconKey == before.tab?.customIconKey
               && after.tab?.tileColor == before.tab?.tileColor && store.children(of: folder.id).map(\.id) == order,
               "its name, icon, colour and place stay")

        store.updateTab(pinned.id, url: "https://example.org/elsewhere", title: "Elsewhere")
        expect(store.setPinnedURL(pinned.id, to: "https://example.org/newer"), "a tab navigated away takes one too")
        expect(store.item(pinned.id)?.tab?.url == "https://example.org/elsewhere" && store.item(pinned.id)?.tab?.savedTitle == "Elsewhere",
               "and keeps the page it is on")
        expect(store.resetPinnedTab(pinned.id) == "https://example.org/newer", "Back to Pinned Page goes to the new URL")
        store.updateTab(pinned.id, url: "https://example.org/current")
        store.setPinnedHomeToCurrent(pinned.id)
        expect(store.item(pinned.id)?.tab?.savedURL == "https://example.org/current", "Replace Pinned URL with Current still works")

        let favorite = store.createTab(url: "https://example.com/favorite", select: false)
        store.addToFavorites(favorite.id)
        expect(store.setPinnedURL(favorite.id, to: "https://example.org/favorite") && store.isFavorite(favorite.id),
               "a favorite takes a new pinned URL and stays a favorite")
        let today = store.createTab(url: "https://example.com/today", select: false)
        expect(!store.setPinnedURL(today.id, to: "https://example.org/") && store.item(today.id)?.tab?.url == "https://example.com/today",
               "a Today tab has no pinned URL to edit")
        expect(!store.setPinnedURL(folder.id, to: "https://example.org/") && !store.setPinnedURL(UUID(), to: "https://example.org/"),
               "nor has a folder or a missing item")

        store.saveAll()
        let restored = AppComposition(clock: ManualScheduler()).store
        expect([pinned.id, favorite.id].allSatisfy { restored.item($0)?.tab?.savedURL == store.item($0)?.tab?.savedURL },
               "the pinned URLs read back after a relaunch")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #157
    /// Arc's "Drag to add Favorites" card (#157): its × closes it for that space's favorites only,
    /// for good, and readers see the change.
    @MainActor
    private static func favoritesEmptyState() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.focusedSpaceID
        let work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        guard let homeFavorites = store.space(home)?.favoritesContainerID,
              let workFavorites = store.space(work)?.favoritesContainerID else { return expect(false, "both spaces have favorites") }
        expect(!store.isFavoritesEmptyStateDismissed(homeFavorites), "a space starts with the card")
        final class Flag: @unchecked Sendable { var on = false }
        let changed = Flag()
        withObservationTracking { _ = store.isFavoritesEmptyStateDismissed(homeFavorites) } onChange: { changed.on = true }
        store.dismissFavoritesEmptyState(homeFavorites)
        expect(changed.on && store.isFavoritesEmptyStateDismissed(homeFavorites), "the × closes it, and the grid hears about it")
        expect(!store.isFavoritesEmptyStateDismissed(workFavorites), "another space keeps its card")
        store.saveAll()
        let restored = AppComposition(clock: ManualScheduler()).store
        expect(restored.isFavoritesEmptyStateDismissed(homeFavorites) && !restored.isFavoritesEmptyStateDismissed(workFavorites),
               "and it stays closed after a relaunch")
    }

    // promise: #617
    /// ⌘T's tabs (profileTabs) were every tab walked up to its space: most of the first keystroke at 5,000
    /// tabs. Gathered space by space now; the same tabs, in folders, groups and splits, pinned, favorites
    /// shared across spaces and another profile's, and none from a Blank Window's space.
    @MainActor
    private static func profileTabsSpaceBySpace() {
        let store = AppComposition(clock: ManualScheduler()).store
        func asBefore() -> Set<UUID> {
            Set(store.allTabs().filter { store.spaceID(ofItem: $0.id).map { !store.isStandalone(space: $0) } ?? false }.map(\.id))
        }
        func now() -> [UUID] { store.profileTabs(window: nil).map(\.id) }
        let home = store.focusedSpaceID
        let work = store.createSpace(title: "PT Work", emoji: "💼", focus: false).id
        let client = store.createProfile(name: "PT Client")
        let other = store.createSpace(title: "PT Client", emoji: "🧾", focus: false).id
        store.setProfile(client.id, forSpace: other)
        let a = store.createTab(url: "https://example.com/pt-a", in: home, select: false).id
        let b = store.createTab(url: "https://example.com/pt-b", in: home, select: false).id
        _ = store.createFolder(with: [a, b], named: "PT Folder")
        let c = store.createTab(url: "https://example.com/pt-c", in: work, select: false).id
        let d = store.createTab(url: "https://example.com/pt-d", in: work, select: false).id
        _ = store.createSplit(with: [c, d])
        let e = store.createTab(url: "https://example.com/pt-e", in: other, select: false).id
        store.addToFavorites(e, in: other)
        let f = store.createTab(url: "https://example.com/pt-f", in: home, pinned: true, select: false).id
        let g = store.createTab(url: "https://example.com/pt-g", in: home, select: false).id
        let h = store.createTab(url: "https://example.com/pt-h", in: home, select: false).id
        _ = store.createFolder(with: [g, h], named: "PT Group")  // this fork has no Tidy Tabs to make a group
        expect(Set(now()) == asBefore() && Set([a, b, c, d, e, f, g, h]).isSubset(of: Set(now())),
               "⌘T's tabs are the same, folders, splits, groups, pinned and favorites included (#617)")
        expect(now().count == Set(now()).count, "no tab twice")
        store.setFavoritesShared(true)
        expect(Set(now()) == asBefore() && now().count == Set(now()).count, "favorites shared by spaces are listed once")
        store.setFavoritesShared(false)
    }

    // promise: #806
    /// ⌘Z after Remove Favorite (#806, asked for on X): the favorite goes back where it was in the
    /// favorites, shared or a space's own, unless something closed since comes back first.
    @MainActor
    private static func removedFavoriteComesBackOnUndo() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let sid = store.createSpace(title: "Undo Favorites", emoji: "↩️").id
        let list = store.space(sid)!.favoritesContainerID
        func favorites() -> [UUID] { store.children(of: list).map(\.id) }
        func favorite(_ url: String) -> UUID {
            let t = store.createTab(url: url, in: sid, select: false)
            store.addToFavorites(t.id, in: sid)
            return t.id
        }
        let a = favorite("https://example.com/undo-a"), b = favorite("https://example.com/undo-b"), c = favorite("https://example.com/undo-c")
        let order = favorites()
        store.setTileColor("#FF0000", for: [b])
        store.selectTab(b)
        let w = store.window(nil).id

        store.removeFavorite(b)
        expect(store.item(b) == nil && store.archive.first?.id == b && store.selectedTabID(window: w) != b,
               "Remove Favorite on a space's own favorite archives it")
        expect(store.undoRemoveFavorite(in: w), "⌘Z undoes it")
        expect(favorites() == order && store.item(b)?.tab?.tileColor == "#FF0000" && !store.archive.contains { $0.id == b }
               && store.selectedTabID(window: w) == b && store.integrityProblems().isEmpty,
               "the favorite is back in its place, with its colour, out of the archive, shown again")
        expect(!store.undoRemoveFavorite(in: w), "once")

        // Arc's undo is a stack: a tab closed after the removal comes back first, then the favorite.
        store.removeFavorite(a)
        clock.advance(by: 1)
        let today = store.createTab(url: "https://example.com/undo-today", in: sid, select: false)
        store.archiveTab(today.id, reason: .manual)
        expect(!store.undoRemoveFavorite(in: w), "a tab closed since comes first")
        expect(store.reopenLastClosed(in: w) == .archived(today.id), "⇧⌘T's reopen takes it")
        expect(store.undoRemoveFavorite(in: w) && favorites() == order, "then ⌘Z brings the favorite back")

        // The Library brought it back first: nothing left to undo.
        store.removeFavorite(c)
        _ = store.restoreArchived(c)
        expect(!store.undoRemoveFavorite(in: w), "a favorite the Library restored isn't put back twice")
        store.removeFromArchive(c)
        store.moveItem(c, to: list, index: nil)

        // Share Favorites: Remove Favorite deletes it, and ⌘Z still brings it back.
        store.setFavoritesShared(true)
        let shared = store.space(sid)!.favoritesContainerID
        let sharedOrder = store.children(of: shared).map(\.id)
        let x = sharedOrder.first!
        store.removeFavorite(x)
        expect(store.item(x) == nil && !store.archive.contains { $0.id == x }, "a shared favorite is deleted, unarchived (Arc)")
        expect(store.undoRemoveFavorite(in: w) && store.children(of: shared).map(\.id) == sharedOrder && store.integrityProblems().isEmpty,
               "⌘Z puts a shared favorite back in its place")

        // A split favorite comes back whole.
        if let split = store.createSplit(with: [sharedOrder[1], sharedOrder[2]], inPlace: true) {
            let splitOrder = store.children(of: shared).map(\.id)
            let panes = store.children(of: split.id).map(\.id)
            store.removeFavorite(panes[0])
            expect(store.item(split.id) == nil && panes.allSatisfy { store.item($0) == nil }, "Remove Favorite on a shared split deletes it")
            expect(store.undoRemoveFavorite(in: w) && store.children(of: shared).map(\.id) == splitOrder
                   && store.children(of: split.id).map(\.id) == panes && store.integrityProblems().isEmpty,
                   "⌘Z puts the split back with its panes")
        } else {
            expect(false, "two favorites make a split")
        }
        store.setFavoritesShared(false)
        store.deleteSpace(sid)
    }

    // promise: #154
    /// Settings ▸ Tabs ▸ Share Favorites (#154): Arc's one favorites list per profile.
    @MainActor
    private static func sharedFavorites() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.focusedSpaceID
        // Spaces earlier tests saved would share Default's list too.
        for s in store.orderedSpaces where s.id != home { store.deleteSpace(s.id) }
        let work = store.createSpace(title: "Shared Work", emoji: "💼", focus: false).id
        let client = store.createProfile(name: "Shared Client")
        let other = store.createSpace(title: "Shared Client", emoji: "🧾", focus: false).id
        store.setProfile(client.id, forSpace: other)
        func list(_ sid: UUID) -> UUID { store.space(sid)!.favoritesContainerID }
        func favorites(_ sid: UUID) -> [UUID] { store.children(of: list(sid)).map(\.id) }
        func favorite(_ url: String, in sid: UUID) -> UUID {
            let t = store.createTab(url: url, in: sid, select: false)
            store.addToFavorites(t.id, in: sid)
            return t.id
        }
        let before = favorites(home)
        let mail = favorite("https://example.com/shared-mail", in: home)
        let music = favorite("https://example.com/shared-music", in: work)
        let mailAgain = favorite("https://example.com/shared-mail", in: work)
        let jira = favorite("https://example.com/shared-jira", in: other)
        store.selectTab(mailAgain)

        store.setFavoritesShared(true)
        expect(list(home) == list(work) && list(other) != list(home), "spaces on one profile show one list, another profile its own")
        expect(store.profileFavorites.map(\.profileID) == [nil, client.id], "one list per profile")
        expect(favorites(home) == before + [mail, music] && favorites(other) == [jira],
               "the spaces' favorites in sidebar order, a page they both had once")
        expect(store.item(mailAgain) == nil && store.focusedSpaceID == work && store.selectedTabID == mail,
               "the window that had the dropped copy open shows the kept one, in the space it was in")
        expect(store.spaceID(ofItem: mail) == work && store.isInSpace(mail, home) && store.isInSpace(mail, work) && !store.isInSpace(mail, other),
               "a shared favorite is in the window's space, and in every space of its profile")
        expect(store.integrityProblems().isEmpty, "sharing leaves the sidebar sound")

        let third = store.createSpace(title: "Shared Third", emoji: "3️⃣", focus: false).id
        expect(list(third) == list(home), "a new space shows its profile's list")
        store.moveTab(music, toSpace: home)
        expect(favorites(home) == before + [mail, music], "moving a favorite to a space that shows it changes nothing")

        store.focusSpace(third)
        store.selectTab(music)
        store.focusSpace(work)
        store.selectTab(music)
        store.archiveTab(music, reason: .manual)
        expect(store.selectedTabID(in: work) != music && store.selectedTabID(in: third) != music,
               "closing a shared favorite closes it in every space that had it open")

        let defaults = list(home)
        store.selectTab(mail)
        store.setProfile(client.id, forSpace: work)
        expect(list(work) == list(other) && favorites(work) == [jira] && favorites(home) == before + [mail],
               "a space changing profile shows its new profile's list and takes nothing along (Arc)")
        expect(store.selectedTabID(in: work) == mail && store.profileDirectoryName(item: mail) == "Default"
               && store.profileDirectoryName(item: jira) == client.directoryName && store.integrityProblems().isEmpty,
               "a favorite it had open stays open in the profile it was opened in (Arc)")
        expect(store.profileID(item: mail) == nil && store.profileID(item: jira) == client.id
               && store.profileID(path: store.profilePath(item: jira)) == client.id && store.profileID(path: nil) == nil
               && store.profilePath(profile: UUID()) == nil,
               "a page's profile reads back from its folder; Default and a missing profile have none (#172)")

        store.deleteSpace(home)
        store.setProfile(client.id, forSpace: third)
        expect(store.item(defaults) != nil && store.children(of: defaults).map(\.id) == before + [mail],
               "Default's list stays while no space uses Default (Arc)")
        expect(store.spaceIDs(ofItem: mail).isEmpty && store.spaceID(ofItem: mail) == nil, "no space shows it")
        expect(!store.profileTabs(window: nil).contains { $0.id == mail }, "and the command bar doesn't offer it")
        store.setProfile(nil, forSpace: third)
        expect(list(third) == defaults, "a space back on Default shows that list again")

        store.setFavoritesShared(false)
        expect(list(work) != list(other) && favorites(work) == [jira] && favorites(other).count == 1 && favorites(other) != [jira]
               && store.item(favorites(other)[0])?.tab?.savedURL == "https://example.com/shared-jira",
               "turning it off gives each space its own copy, the first in the sidebar keeping the favorites themselves")
        expect(favorites(third) == before + [mail] && store.profileFavorites.isEmpty, "every list was shown, so none is left")
        expect(store.integrityProblems().isEmpty, "unsharing leaves the sidebar sound")
        store.setFavoritesShared(true)
        expect(list(work) == list(other) && favorites(work) == [jira], "on again, the copies fold back into one list")
        store.setProfile(nil, forSpace: other)
        let unused = store.createProfile(name: "Shared Unused")
        store.setProfile(unused.id, forSpace: other)
        store.setProfile(client.id, forSpace: other)
        let unusedList = store.profileFavorites.first { $0.profileID == unused.id }?.containerID
        store.deleteProfile(unused.id)
        expect(unusedList.map { store.item($0) == nil } == true && !store.profileFavorites.contains { $0.profileID == unused.id },
               "deleting a profile deletes its favorites")
        let moving = favorite("https://example.com/shared-move", in: work)
        store.moveFavorite(moving, toProfile: nil)
        expect(store.profileList(ofItem: moving)?.profileID == nil && !store.isInSpace(moving, work) && store.isInSpace(moving, third),
               "Move to ▸ Profile puts a favorite on the other profile's list (Arc)")
        store.removeFromFavorites(moving)
        expect(store.item(moving) == nil && !store.archive.contains { $0.id == moving }, "Remove Favorite deletes it, unarchived (Arc)")
        store.setFavoritesShared(false)
        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(!reloaded.settings.sharedFavorites && reloaded.space(work)!.favoritesContainerID != reloaded.space(other)!.favoritesContainerID
               && reloaded.integrityProblems().isEmpty, "the lists load as they were saved")

        // A Little Window keeps the profile of the space it opens into (#172).
        let paths = store.createProfile(name: "Shared Paths")
        let pathSpace = store.createSpace(title: "Shared Paths", emoji: "🧭", focus: false).id
        store.setProfile(paths.id, forSpace: pathSpace)
        let pathTab = store.createTab(url: "https://example.com/paths", in: pathSpace, select: false)
        expect(store.profileID(item: pathTab.id) == paths.id && store.profilePath(space: pathSpace) == store.profilePath(profile: paths.id)
               && store.profileID(path: store.profilePath(space: pathSpace)) == paths.id && store.profilePath(space: pathSpace) != nil,
               "a tab in a space reads back its space's profile and folder (#172)")
        store.deleteSpace(pathSpace)
        store.deleteProfile(paths.id)
    }

    // promise: #843
    /// Selecting a shared favorite with an explicit origin space (Picture in Picture's Back to Tab,
    /// #843) focuses that space instead of staying in the current space or falling back to the
    /// first space in sidebar order, while falling back cleanly if the space no longer holds it.
    @MainActor
    private static func selectSharedFavoriteInSpace() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.focusedSpaceID
        for s in store.orderedSpaces where s.id != home { store.deleteSpace(s.id) }
        store.setProfile(nil, forSpace: home)
        let entertainment = store.createSpace(title: "Entertainment", emoji: "🎬", focus: false).id
        let workProfile = store.createProfile(name: "PiP Work")
        let work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        store.setProfile(workProfile.id, forSpace: work)
        store.setFavoritesShared(true)

        let video = store.createTab(url: "https://example.com/pip-video", in: entertainment, select: false).id
        store.addToFavorites(video, in: entertainment)

        // Baseline: without an origin space, selecting a shared favorite from another profile's
        // space lands on Home (the first space in sidebar order that shares it).
        store.focusSpace(work)
        store.selectTab(video)
        expect(store.focusedSpaceID == home && store.selectedTabID == video,
               "without an origin space, a shared favorite falls back to the first space that shares it")

        // From a space on a different profile: with `in: entertainment`, it returns to Entertainment.
        store.focusSpace(work)
        store.selectTab(video, in: entertainment)
        expect(store.focusedSpaceID == entertainment && store.selectedTabID == video,
               "selecting a shared favorite with its origin space returns there from another profile's space")

        // From another space on the same profile (Home also shares the favorite): returns to Entertainment.
        store.focusSpace(home)
        store.selectTab(video, in: entertainment)
        expect(store.focusedSpaceID == entertainment && store.selectedTabID == video,
               "selecting a shared favorite with its origin space returns there even when the current space shares it")

        // If the origin space no longer lists the favorite (different profile or deleted), fall back cleanly.
        store.focusSpace(work)
        store.selectTab(video, in: work)
        expect(store.focusedSpaceID == home && store.selectedTabID == video,
               "a space that no longer shares the favorite falls back to the default space lookup")

        store.deleteSpace(entertainment)
        store.focusSpace(work)
        store.selectTab(video, in: entertainment)
        expect(store.focusedSpaceID == home && store.selectedTabID == video,
               "a deleted origin space falls back cleanly instead of focusing a missing space")

        store.removeFromFavorites(video)
        store.setFavoritesShared(false)
        store.deleteSpace(work)
        store.deleteProfile(workProfile.id)
    }

    // promise: #1040
    /// The command bar's "Pin to <space> / <folder>" (Arc 1.174.3): the open tab goes last into the folder, nested or not;
    /// a folder in another space takes the window there with the tab still open; a pane brings its split.
    @MainActor
    private static func moveTabToFolder() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.focusedSpaceID
        let work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        let blandet = store.createFolder(named: "Blandet", in: store.space(work)!.pinnedContainerID)
        let release = store.createFolder(named: "Release", in: blandet.id)
        _ = store.createTab(url: "https://example.com/first", in: work, select: false)
        let already = store.createTab(url: "https://example.com/already", in: work, select: false)
        store.moveItem(already.id, to: release.id, index: nil)
        let local = store.createFolder(named: "Local", in: store.space(home)!.pinnedContainerID)
        let tab = store.createTab(url: "https://example.com/move")

        expect(store.moveTabToFolder(tab.id, folder: local.id) && store.item(tab.id)?.parentID == local.id,
               "a folder in the same space takes the tab")
        expect(store.focusedSpaceID == home && store.selectedTabID == tab.id, "and the tab stays open where it was")

        expect(store.moveTabToFolder(tab.id, folder: release.id), "a nested folder in another space takes it too")
        expect(store.children(of: release.id).map(\.id) == [already.id, tab.id], "last in the folder")
        expect(store.focusedSpaceID == work && store.selectedTabID == tab.id, "and the window follows it there with it open")

        let left = store.createTab(url: "https://example.com/left", in: home, select: false)
        let right = store.createTab(url: "https://example.com/right", in: home, select: false)
        let split = store.createSplit(with: [left.id, right.id])!
        store.focusSpace(home)
        store.selectTab(right.id)
        expect(store.moveTabToFolder(right.id, folder: blandet.id) && store.item(split.id)?.parentID == blandet.id
               && store.children(of: split.id).map(\.id) == [left.id, right.id], "a pane brings its whole split")

        expect(!store.moveTabToFolder(tab.id, folder: UUID()) && store.item(tab.id)?.parentID == release.id, "a folder that isn't there does nothing")
        expect(!store.moveTabToFolder(blandet.id, folder: local.id), "only tabs move this way")
    }

    // promise: #86
    /// Move Tab to Space N (#86) and the command bar's Move Tab to <space>, like Arc's "Move to
    /// Today in <space>": the tab goes to the top of the other space's Today, the window follows
    /// it there with the tab selected, and the space it left opens another tab.
    @MainActor
    private static func moveTabToSpace() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.focusedSpaceID
        let work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        _ = store.createTab(url: "https://example.com/work", in: work, select: false)
        let stay = store.createTab(url: "https://example.com/stay")
        let tab = store.createTab(url: "https://example.com/move")
        let other = store.addWindow(spaceID: home, frame: nil)
        store.selectTab(tab.id, window: other.id)
        expect(store.moveTabAndFollow(tab.id, toSpace: work), "a tab moves to another space")
        expect(store.focusedSpaceID == work && store.selectedTabID == tab.id, "the window follows it there with the tab selected")
        expect(store.children(of: store.space(work)!.todayContainerID).first?.id == tab.id, "it lands at the top of Today")
        expect(store.selectedTabID(in: home) == nil, "the window that went along leaves nothing selected in the space it left (Arc)")
        expect(store.focusedSpaceID(window: other.id) == home && store.selectedTabID(in: home, window: other.id) == stay.id,
               "another window that had it open stays in its space and opens the next tab")
        expect(!store.moveTabAndFollow(tab.id, toSpace: work) && store.focusedSpaceID == work, "moving to its own space does nothing")
        expect(!store.moveTabAndFollow(tab.id, toSpace: UUID()) && store.spaceID(ofItem: tab.id) == work, "nor does a space that isn't there")

        let pinned = store.createTab(url: "https://example.com/pinned", pinned: true)
        expect(store.moveTabAndFollow(pinned.id, toSpace: home) && store.isPinned(pinned.id) && store.spaceID(ofItem: pinned.id) == home,
               "a pinned tab stays pinned in the new space")
        expect(store.selectedTabID(in: work) != pinned.id, "and leaves no selection behind")

        let left = store.createTab(url: "https://example.com/left")
        let right = store.createTab(url: "https://example.com/right", select: false)
        let split = store.createSplit(with: [left.id, right.id])!
        store.selectTab(right.id)
        expect(store.moveTabAndFollow(right.id, toSpace: work) && store.spaceID(ofItem: split.id) == work
               && store.children(of: split.id).map(\.id) == [left.id, right.id], "a pane brings its whole split")
        expect(store.focusedSpaceID == work && store.selectedTabID == right.id, "with the same pane focused")

        store.selectTab(stay.id)
        let background = store.createTab(url: "https://example.com/background", select: false)
        store.moveTab(background.id, toSpace: work, window: nil)
        expect(store.spaceID(ofItem: background.id) == work && store.focusedSpaceID == home && store.selectedTabID == stay.id,
               "the sidebar's Move to on another tab moves it and stays")
        store.moveTab(stay.id, toSpace: work, window: nil)
        expect(store.focusedSpaceID == work && store.selectedTabID == stay.id && store.selectedTabID(in: home) != stay.id,
               "on the open tab it takes the window along, like Arc")
        store.selectTab(right.id)
        store.moveTab(split.id, toSpace: home, window: nil)
        expect(store.spaceID(ofItem: split.id) == home && store.focusedSpaceID == home && store.selectedTabID == right.id,
               "and on the open tab's split too")

        store.moveTab(split.id, toSpace: work)
        expect(store.focusedSpaceID == home && store.selectedTabID(in: home) != right.id,
               "a move that doesn't follow (a drop on a space) opens another tab in the space it left")

        // Picked tabs dropped on a space go together, each section keeping their order.
        let p1 = store.createTab(url: "https://example.com/p1", pinned: true, select: false)
        let p2 = store.createTab(url: "https://example.com/p2", pinned: true, select: false)
        let t1 = store.createTab(url: "https://example.com/t1", select: false)
        let t2 = store.createTab(url: "https://example.com/t2", select: false)
        let t3 = store.createTab(url: "https://example.com/t3")
        let picks = store.listedTabIDs(in: home).filter { [p1.id, p2.id, t1.id, t2.id, t3.id].contains($0) }
        let todayOrder = picks.filter { !store.isPinned($0) }
        store.moveTabs(picks, toSpace: work)
        expect(picks.allSatisfy { store.spaceID(ofItem: $0) == work }, "every picked tab moves to the space")
        expect(Array(store.children(of: store.space(work)!.todayContainerID).map(\.id).prefix(3)) == todayOrder,
               "Today tabs lead its Today in their order")
        expect(Array(store.children(of: store.space(work)!.pinnedContainerID).map(\.id).suffix(2)) == [p1.id, p2.id],
               "pinned tabs stay pinned, in their order")
        expect(store.focusedSpaceID == home && store.selectedTabID(in: home).map { !picks.contains($0) } ?? true,
               "the window stays, with none of the moved tabs open")

        let incognito = store.addIncognitoWindow(frame: nil)
        let secret = store.createTab(url: "https://example.com/secret", window: incognito.id)
        expect(!store.moveTabAndFollow(secret.id, toSpace: home, window: incognito.id)
               && store.isIncognito(item: secret.id) && store.focusedSpaceID(window: incognito.id) != home,
               "an incognito tab never leaves its window")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    // promise: #662
    @MainActor
    private static func moveFolderToSpace() {
        let store = AppComposition(clock: ManualScheduler()).store
        let a = store.createSpace(title: "Folder source", emoji: "🏠", focus: false)
        let b = store.createSpace(title: "Folder destination", emoji: "💼", focus: false)
        let first = store.createTab(url: "https://example.com/first", in: a.id, pinned: true, select: false)
        let folder = store.createFolder(named: "F", in: a.pinnedContainerID)
        let last = store.createTab(url: "https://example.com/last", in: a.id, pinned: true, select: false)
        let t1 = store.createTab(url: "https://example.com/t1", pinned: true, select: false, parent: folder.id)
        let nested = store.createFolder(named: "N", in: folder.id)
        let t2 = store.createTab(url: "https://example.com/t2", pinned: true, select: false, parent: nested.id)
        let t3 = store.createTab(url: "https://example.com/t3", pinned: true, select: false, parent: folder.id)
        let existing = store.createTab(url: "https://example.com/existing", in: b.id, pinned: true, select: false)
        store.setExpanded(folder.id, true)
        store.setExpanded(nested.id, false)
        let window = store.addWindow(spaceID: a.id, frame: nil)
        store.selectTab(t2.id, window: window.id)
        store.setExpanded(nested.id, false)
        let count = store.orderedSpaces.reduce(0) { $0 + store.tabs(under: $1.pinnedContainerID).count + store.tabs(under: $1.todayContainerID).count + store.tabs(under: $1.favoritesContainerID).count }
        store.moveTab(folder.id, toSpace: b.id, window: nil)
        expect(store.children(of: b.pinnedContainerID).map(\.id) == [existing.id, folder.id], "folder appends to target pinned")
        expect(store.children(of: a.pinnedContainerID).map(\.id) == [first.id, last.id], "folder leaves source pinned")
        expect(store.children(of: folder.id).map(\.id) == [t1.id, nested.id, t3.id] && store.children(of: nested.id).map(\.id) == [t2.id], "folder subtree keeps ids and order")
        expect([folder.id, nested.id, t1.id, t2.id, t3.id].allSatisfy { store.spaceID(ofItem: $0) == b.id }, "whole subtree belongs to target")
        let after = store.orderedSpaces.reduce(0) { $0 + store.tabs(under: $1.pinnedContainerID).count + store.tabs(under: $1.todayContainerID).count + store.tabs(under: $1.favoritesContainerID).count }
        expect(count == after && store.integrityProblems().isEmpty, "moving preserves tabs and sidebar integrity")
        expect(store.isExpanded(folder.id) && !store.isExpanded(nested.id), "folder expansion states survive")
        expect(store.selectedTabID(in: a.id, window: window.id).map { ![t1.id, t2.id, t3.id].contains($0) } ?? true, "source selection does not follow moved tab")
        store.moveTab(folder.id, toSpace: b.id, window: nil)
        expect(store.children(of: b.pinnedContainerID).map(\.id) == [existing.id, folder.id] && store.children(of: folder.id).map(\.id) == [t1.id, nested.id, t3.id], "moving to own space does nothing")
    }

    // promise: #105
    /// The tab shown after ⌘W (Arc 1.171, GitHub #105): the one shown before while its page is
    /// loaded, else the Today neighbour above (below at the top), else nothing; it reads as read.
    @MainActor
    private static func closeSuccessor() {
        let store = AppComposition(clock: ManualScheduler()).store
        var loaded: Set<UUID> = []
        store.hasPage = { loaded.contains($0) }
        // Earlier tests left tabs in the data folder.
        for tab in store.tabs(under: store.focusedSpace.todayContainerID) { store.archiveTab(tab.id, reason: .manual) }
        let source = store.createTab(url: "https://example.com/list", pinned: true)
        // Opened in the background from the pinned list: Today is c, b, a.
        let a = store.createTab(url: "https://example.com/a", select: false)
        let b = store.createTab(url: "https://example.com/b", select: false)
        let c = store.createTab(url: "https://example.com/c", select: false)
        loaded = [source.id, a.id, b.id, c.id]
        store.selectTab(a.id)
        store.archiveTab(a.id, reason: .manual)
        expect(store.selectedTabID == source.id, "closing a post picked from the list goes back to the list")

        store.selectTab(c.id)
        store.selectTab(b.id)
        store.archiveTab(b.id, reason: .manual)
        expect(store.selectedTabID == c.id, "back to the tab shown before, not to the tab it was opened from")

        loaded.remove(source.id)
        let d = store.createTab(url: "https://example.com/d", select: false)
        store.selectTab(source.id)
        store.selectTab(c.id)
        expect(store.item(d.id)?.isUnread == true, "a tab opened in the background is unread")
        store.archiveTab(c.id, reason: .manual)
        expect(store.selectedTabID == d.id, "a closed pinned tab isn't reloaded: the neighbour above instead")
        expect(store.item(d.id)?.isUnread == false, "the tab a close hands over to is read")

        let e = store.createTab(url: "https://example.com/e", select: false)
        store.archiveTab(d.id, reason: .manual)
        expect(store.selectedTabID == e.id, "the tab shown before has closed: the neighbour above")
        store.archiveTab(e.id, reason: .manual)
        expect(store.selectedTabID == nil, "the last tab hands over to nothing, not to a pinned tab")

        let p2 = store.createTab(url: "https://example.com/p2", pinned: true)
        loaded = [source.id, p2.id]
        store.selectTab(source.id)
        store.selectTab(p2.id)
        expect(store.closeSuccessor(ofPinned: p2.id, window: store.activeWindowID) == source.id,
               "a closed pinned tab goes back to the tab shown before")
        loaded.remove(p2.id)
        store.selectTab(source.id)
        loaded.remove(source.id)
        expect(store.closeSuccessor(ofPinned: source.id, window: store.activeWindowID) == nil,
               "and to nothing when that one was closed too")

        // A Today folder above: its tabs are the neighbour only while it's open (Arc).
        let today = store.focusedSpace.todayContainerID
        let folder = store.createFolder(named: "Folder", in: today, index: 0)
        let x = store.createTab(url: "https://example.com/x", select: false, parent: folder.id)
        let y = store.createTab(url: "https://example.com/y", select: false, parent: folder.id, index: 1)
        let f = store.createTab(url: "https://example.com/f", select: false, index: 1)
        loaded = []
        store.setExpanded(folder.id, false)
        store.selectTab(f.id)
        expect(store.shownTabs(under: today) == [f.id], "a closed folder shows none of its tabs")
        store.archiveTab(f.id, reason: .manual)
        expect(store.selectedTabID == nil, "so a close doesn't open a tab hidden in it")
        let g = store.createTab(url: "https://example.com/g", select: false, index: 1)
        store.setExpanded(folder.id, true)
        store.selectTab(g.id)
        expect(store.shownTabs(under: today) == [x.id, y.id, g.id], "an open folder shows its tabs")
        store.archiveTab(g.id, reason: .manual)
        expect(store.selectedTabID == y.id, "and the row above it, inside the folder, takes over")

        // Two windows on one space: each goes back to the tab it showed before.
        store.setExpanded(folder.id, false)
        let main = store.activeWindowID
        let second = store.addWindow(spaceID: store.focusedSpaceID, frame: nil).id
        let h = store.createTab(url: "https://example.com/h", select: false)
        let i = store.createTab(url: "https://example.com/i", select: false)
        let j = store.createTab(url: "https://example.com/j", select: false)
        let k = store.createTab(url: "https://example.com/k", select: false)
        loaded = [h.id, i.id, j.id, k.id]
        store.selectTab(h.id, window: main)
        store.selectTab(i.id, window: main)
        store.selectTab(j.id, window: second)
        store.selectTab(k.id, window: second)
        store.archiveTab(k.id, reason: .manual)
        expect(store.selectedTabID(in: store.focusedSpaceID, window: second) == j.id
               && store.selectedTabID(in: store.focusedSpaceID, window: main) == i.id, "the second window goes back to its own previous tab")
        store.archiveTab(i.id, reason: .manual)
        expect(store.selectedTabID(in: store.focusedSpaceID, window: main) == h.id, "and the first to its own")

        // Moving the open tab to another space without following it: the space it left
        // hands over as on a close, and the tab shown there is read.
        let work = store.createSpace(title: "Work", emoji: "💼", focus: false).id
        let m = store.createTab(url: "https://example.com/m", select: false, window: main)
        let n = store.createTab(url: "https://example.com/n", select: false, window: main)
        loaded.insert(m.id)
        store.selectTab(m.id, window: main)
        store.selectTab(n.id, window: main)
        store.markUnread(m.id)
        store.moveTab(n.id, toSpace: work)
        expect(store.selectedTabID(in: store.focusedSpaceID(window: main), window: main) == m.id, "moving it away goes back to the tab shown before")
        expect(store.item(m.id)?.isUnread == false, "which is read")

        // A space switch counts as showing another tab (Arc): after going away and back, the
        // tab shown before is in the other space, so a close walks past it to the tab picked before (#1443; Arc
        // goes back one step only and takes the neighbour above, y1).
        let space1 = store.focusedSpaceID(window: main)
        let w1 = store.createTab(url: "https://example.com/w1", select: false, window: main)
        let x1 = store.createTab(url: "https://example.com/x1", select: false, window: main)
        let y1 = store.createTab(url: "https://example.com/y1", select: false, window: main)
        let other = store.createTab(url: "https://example.com/other", in: work, select: false)
        loaded = [w1.id, x1.id, y1.id, other.id]
        store.selectTab(other.id, window: main)
        store.selectTab(w1.id, window: main)
        store.selectTab(x1.id, window: main)
        store.focusSpace(work, window: main)
        store.focusSpace(space1, window: main)
        expect(store.shownTabs(under: store.space(space1)!.todayContainerID).prefix(3) == [y1.id, x1.id, w1.id], "new tabs go to the top of Today")
        store.archiveTab(x1.id, reason: .manual)
        expect(store.selectedTabID(in: space1, window: main) == w1.id,
               "a round trip through another space: past the other space's tab to the one picked before (#1443)")

        // Closing a pane keeps the tab shown before the split.
        let before = store.createTab(url: "https://example.com/before", select: false, window: main)
        let l = store.createTab(url: "https://example.com/l", select: false, window: main)
        let r = store.createTab(url: "https://example.com/r", select: false, window: main)
        _ = store.createSplit(with: [l.id, r.id])
        loaded = [before.id, l.id, r.id]
        store.selectTab(before.id, window: main)
        store.selectTab(l.id, window: main)
        store.archiveTab(l.id, reason: .manual)
        expect(store.selectedTabID(in: space1, window: main) == r.id, "the other pane stays")
        store.archiveTab(r.id, reason: .manual)
        expect(store.selectedTabID(in: space1, window: main) == before.id, "then the split goes back to the tab shown before it")

        // A pinned split closing hands over to nothing, even with the tab shown before loaded.
        let pl = store.createTab(url: "https://example.com/pl", select: false, window: main)
        let pr = store.createTab(url: "https://example.com/pr", select: false, window: main)
        _ = store.createSplit(with: [pl.id, pr.id])
        store.togglePinned(pl.id)
        expect(store.isPinned(pl.id) && store.splitContaining(pl.id) != nil, "a pinned split")
        loaded = [before.id, pl.id, pr.id]
        store.selectTab(before.id, window: main)
        store.selectTab(pl.id, window: main)
        expect(store.closeSuccessor(ofPinned: pl.id, window: main) == nil, "a pinned split hands over to nothing (Arc)")
    }

    // promise: #1443
    /// Closing tab after tab walks back through the tabs the window showed, past the ones already closed, to the newest
    /// still loaded in the space (#1443, Victor 9 Dec 2026, as a Favorite's ⌘W does, #870). Arc goes back one step only
    /// (1.171, #105; 1.176.1): there the second close shows nothing for a pinned tab and the neighbour above for Today.
    @MainActor
    private static func closeSuccessorWalksFurtherBack() {
        let store = AppComposition(clock: ManualScheduler()).store
        var loaded: Set<UUID> = []
        store.hasPage = { loaded.contains($0) }
        for tab in store.tabs(under: store.focusedSpace.todayContainerID) { store.archiveTab(tab.id, reason: .manual) }

        // The report: pinned P1, then pinned P2, then a new Today tab; close it, then close P2.
        let p1 = store.createTab(url: "https://example.com/p1", pinned: true)
        let p2 = store.createTab(url: "https://example.com/p2", pinned: true)
        let t = store.createTab(url: "https://example.com/t", select: false)
        loaded = [p1.id, p2.id, t.id]
        store.selectTab(p1.id)
        store.selectTab(p2.id)
        store.selectTab(t.id)
        store.archiveTab(t.id, reason: .manual)
        expect(store.selectedTabID == p2.id, "closing the new tab goes back to the pinned tab shown before it")
        expect(store.closeSuccessor(ofPinned: p2.id, window: store.activeWindowID) == p1.id,
               "closing that pinned tab goes back past the closed tab to P1, shown before it")
        loaded.remove(p1.id)
        expect(store.closeSuccessor(ofPinned: p2.id, window: store.activeWindowID) == nil,
               "with P1 unloaded too there is nothing to go back to")

        // Today tabs V, Z, X, Y: Z → X → Y, back up to X and Z, close Z → X, close X → Y (shown before X), where
        // Arc 1.176.1 takes the neighbour above, V.
        for tab in [p1, p2] { store.archiveTab(tab.id, reason: .manual) }
        let y = store.createTab(url: "https://example.com/y", select: false)
        let x = store.createTab(url: "https://example.com/x", select: false)
        let z = store.createTab(url: "https://example.com/z", select: false)
        let v = store.createTab(url: "https://example.com/v", select: false)
        loaded = [v.id, z.id, x.id, y.id]
        expect(store.shownTabs(under: store.focusedSpace.todayContainerID) == [v.id, z.id, x.id, y.id], "Today reads V, Z, X, Y")
        for tab in [v, z, x, y, x, z] { store.selectTab(tab.id) }
        store.archiveTab(z.id, reason: .manual)
        expect(store.selectedTabID == x.id, "closing Z goes back to X")
        store.archiveTab(x.id, reason: .manual)
        expect(store.selectedTabID == y.id, "closing X goes back to Y, shown before it, not the neighbour above")
        store.archiveTab(y.id, reason: .manual)
        expect(store.selectedTabID == v.id, "and closing Y goes back to V, the first tab shown")
    }

    /// Settings ▸ General ▸ "Show loaded tabs in closed folders" (Discussion #1031): ⌘W hands over among the rows in
    /// sight, so a loaded tab a closed folder keeps in sight is the row above, and a tab that never loaded stays skipped
    /// with the folder. Off, as in Arc, the closed folder hands over to nothing.
    @MainActor
    private static func closedFolderLoadedTabsOnClose() {
        let store = AppComposition(clock: ManualScheduler()).store
        var loaded: Set<UUID> = []
        store.hasPage = { loaded.contains($0) }
        defer { store.settings.showLoadedTabsInClosedFolders = false }
        // Earlier tests left tabs in the data folder.
        for tab in store.tabs(under: store.focusedSpace.todayContainerID) { store.archiveTab(tab.id, reason: .manual) }
        // Today: the closed Folder (x loaded, y never loaded), then f, the open tab, shown after a tab with no page.
        let today = store.focusedSpace.todayContainerID
        let folder = store.createFolder(named: "Folder", in: today, index: 0)
        let x = store.createTab(url: "https://example.com/x", select: false, parent: folder.id)
        let y = store.createTab(url: "https://example.com/y", select: false, parent: folder.id, index: 1)
        let f = store.createTab(url: "https://example.com/f", select: false, index: 1)
        let g = store.createTab(url: "https://example.com/g", select: false, index: 2)
        store.setExpanded(folder.id, false)
        loaded = [x.id, f.id]

        store.settings.showLoadedTabsInClosedFolders = false
        store.selectTab(g.id)
        store.selectTab(f.id)
        expect(store.shownTabs(under: today) == [f.id, g.id], "off: the closed folder shows none of its tabs")
        store.settings.showLoadedTabsInClosedFolders = true
        expect(store.shownTabs(under: today) == [x.id, f.id, g.id],
               "on: its loaded tab is a row, as in the sidebar, and the one that never loaded is not")
        // ⌘1…⌘9 and Next/Previous Tab walk the rows the window draws (#1209): on, the loaded tab in sight under the
        // closed folder is one of them, and the one that never loaded is not; off, neither, as the sidebar hides both.
        let keys: Set = [x.id, y.id, f.id, g.id]
        expect(store.numberedTabs(in: store.focusedSpaceID).filter(keys.contains) == [x.id, f.id, g.id],
               "on: ⌘1…⌘9 reach the loaded tab the closed folder keeps in sight, in its place")
        expect(store.shortcutTabs(in: store.focusedSpaceID).filter(keys.contains) == [x.id, f.id, g.id],
               "on: and so does Next/Previous Tab")
        store.settings.showLoadedTabsInClosedFolders = false
        expect(store.numberedTabs(in: store.focusedSpaceID).filter(keys.contains) == [f.id, g.id],
               "off: ⌘1…⌘9 skip the closed folder's tabs, which the sidebar hides")
        store.settings.showLoadedTabsInClosedFolders = true
        store.archiveTab(f.id, reason: .manual)
        expect(store.selectedTabID == x.id, "so ⌘W hands over to the loaded row above, not past it to the one below")
        expect(store.peekedTabs(in: folder.id).map(\.id) == [x.id] && !store.isExpanded(folder.id),
               "which stays in sight under the closed folder")
        expect(store.item(y.id) != nil && !store.shownTabs(under: today).contains(y.id), "and the one that never loaded stays inside")

        // ⇧-click ranges and picked tabs move in the listed order: on, the loaded tab in sight under the closed folder is in
        // it, so a pick of it moves with the others; off, a closed folder adds none, as before.
        let mine: Set = [x.id, y.id, g.id]
        let listed = { store.listedTabIDs(in: store.focusedSpaceID).filter(mine.contains) }
        expect(listed() == [x.id, g.id],
               "on: the loaded tab under the closed folder is a listed row, so a pick of it moves with the others")
        store.settings.showLoadedTabsInClosedFolders = false
        expect(listed() == [g.id], "off: a closed folder adds none of its tabs")
    }

    /// Change Icon…'s search on a folder (PR #1185): any SF Symbol, saved beside Arc's glyph, one replacing the other.
    @MainActor private static func folderSystemSymbols() {
        let store = AppComposition(clock: ManualScheduler()).store
        let folder = store.createFolder(named: "Home", in: store.focusedSpace.pinnedContainerID)
        store.setFolderSymbol(.code, for: folder.id)
        store.setFolderIconPick(.system("house.fill"), for: folder.id)
        expect(store.item(folder.id)?.folderIconPick == .system("house.fill") && store.item(folder.id)?.folderSymbol == nil,
               "an SF Symbol replaces Arc's glyph")
        store.setFolderIconPick(.system("leaf"), for: store.focusedSpace.pinnedContainerID)
        expect(store.item(store.focusedSpace.pinnedContainerID)?.folderSystemSymbol == nil, "SF Symbols are only set on folders")
        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.item(folder.id)?.folderIconPick == .system("house.fill"), "a folder's SF Symbol survives a store reload")
        reloaded.setFolderSymbol(.star, for: folder.id)
        expect(reloaded.item(folder.id)?.folderIconPick == .arc(.star) && reloaded.item(folder.id)?.folderSystemSymbol == nil,
               "Arc's glyph replaces the SF Symbol")
        reloaded.setFolderIconPick(.system("house.fill"), for: folder.id)
        reloaded.setFolderIconPick(nil, for: folder.id)
        expect(reloaded.item(folder.id)?.folderIconPick == nil, "Remove Icon clears an SF Symbol")
        reloaded.saveAll()
    }

    @MainActor
    private static func folderSymbols() {
        let store = AppComposition(clock: ManualScheduler()).store
        let folder = store.createFolder(named: "Symbols", in: store.focusedSpace.pinnedContainerID)
        let nested = store.createFolder(named: "Nested", in: folder.id)
        let tab = store.createTab(url: "https://example.com", pinned: true, select: false, parent: folder.id)
        store.setFolderIcon(.white, for: folder.id)
        store.setFolderSymbol(.code, for: folder.id)
        store.setFolderSymbol(.star, for: nested.id)
        expect(store.item(folder.id)?.folderSymbol == .code && store.item(nested.id)?.folderSymbol == .star,
               "each folder keeps its own symbol")
        store.setFolderSymbol(.heart, for: tab.id)
        store.setFolderSymbol(.heart, for: store.focusedSpace.pinnedContainerID)
        store.setFolderSymbol(.heart, for: UUID())
        expect(store.item(tab.id)?.folderSymbol == nil && store.item(store.focusedSpace.pinnedContainerID)?.folderSymbol == nil,
               "symbols are only set on folders")
        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.item(folder.id)?.folderSymbol == .code && reloaded.item(nested.id)?.folderSymbol == .star,
               "folder symbols survive a store reload")
        reloaded.setFolderSymbol(nil, for: folder.id)
        expect(reloaded.item(folder.id)?.folderSymbol == nil && reloaded.item(folder.id)?.folderIcon == .white,
               "removing a symbol keeps the folder color")
        reloaded.setFolderIcon(.black, for: nested.id)
        expect(reloaded.item(nested.id)?.folderIcon == .black && reloaded.item(nested.id)?.folderSymbol == .star,
               "changing the folder color keeps its symbol")
        reloaded.setFolderIcon(nil, for: folder.id)
        expect(reloaded.item(folder.id)?.folderIcon == nil && reloaded.item(folder.id)?.folderSymbol == nil,
               "removing both choices restores the default folder")
        expect(reloaded.item(folder.id)?.children == [nested.id, tab.id], "changing the icon preserves folder contents")
        reloaded.saveAll()
    }

    // promise: #85
    /// A closed folder keeps its open tab in sight (Arc, GitHub #85): picking a tab two closed
    /// folders down lists it under the outer one without opening either.
    @MainActor
    private static func folderPeek() {
        let store = AppComposition(clock: ManualScheduler()).store
        let outer = store.createFolder(named: "Outer", in: store.focusedSpace.pinnedContainerID)
        let inner = store.createFolder(named: "Inner", in: outer.id)
        let tab = store.createTab(url: "https://example.org/", pinned: true, select: false, parent: inner.id)
        let sibling = store.createTab(url: "https://example.org/sibling", pinned: true, select: false, parent: inner.id)
        let elsewhere = store.createTab(url: "https://example.net/", select: true)
        store.setExpanded(outer.id, false)
        store.setExpanded(inner.id, false)
        expect(store.peekedTabs(in: outer.id).isEmpty, "a closed folder shows nothing to begin with")

        store.selectTab(tab.id)
        expect(!store.isExpanded(outer.id) && !store.isExpanded(inner.id), "picking the tab leaves both folders closed")
        expect(store.peekedTabs(in: outer.id).map(\.id) == [tab.id] && store.peekedTabs(in: inner.id).isEmpty,
               "and lists it under the outer one")
        store.selectTab(elsewhere.id)
        expect(store.peekedTabs(in: outer.id).map(\.id) == [tab.id], "it stays there when another tab is picked")

        store.setExpanded(outer.id, true)
        expect(store.peekedTabs(in: outer.id).isEmpty && store.prefs.peekedFolders[outer.id] == nil, "opening the folder drops the peek")
        store.selectTab(tab.id)
        expect(store.peekedTabs(in: inner.id).map(\.id) == [tab.id], "with the outer one open, the inner one hosts it")
        store.setExpanded(outer.id, false)
        expect(store.peekedTabs(in: outer.id).map(\.id) == [tab.id], "closing a folder keeps the open tab in sight")
        store.selectTab(sibling.id)
        expect(store.peekedTabs(in: outer.id).map(\.id) == [tab.id, sibling.id], "a second tab joins, in sidebar order")

        store.saveAll()
        let restored = AppComposition(clock: ManualScheduler()).store
        expect(restored.peekedTabs(in: outer.id).map(\.id) == [tab.id, sibling.id], "the peek reads back after a relaunch")

        _ = store.resetPinnedTab(sibling.id)
        expect(store.peekedTabs(in: outer.id).map(\.id) == [tab.id], "closing a tab (⌘W) takes it out")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #557
    /// The steps of #557: a tab open inside an open folder, the folder closed, another tab picked. The
    /// tab stays listed under the closed folder, as in Arc; opening the folder or ⌘W takes it out.
    @MainActor
    private static func folderPeekAfterClosing() {
        let store = AppComposition(clock: ManualScheduler()).store
        let folder = store.createFolder(named: "tools", in: store.focusedSpace.pinnedContainerID)
        let pdf = store.createTab(url: "https://example.org/pdf", pinned: true, select: false, parent: folder.id)
        let cobalt = store.createTab(url: "https://example.org/cobalt", pinned: true, select: false, parent: folder.id)
        let elsewhere = store.createTab(url: "https://example.net/", select: false)
        store.setExpanded(folder.id, true)
        store.selectTab(pdf.id)
        expect(store.peekedTabs(in: folder.id).isEmpty, "an open folder keeps nothing to peek")

        store.setExpanded(folder.id, false)
        expect(store.peekedTabs(in: folder.id).map(\.id) == [pdf.id], "closing it keeps only the open tab in sight")
        store.selectTab(elsewhere.id)
        expect(store.peekedTabs(in: folder.id).map(\.id) == [pdf.id], "picking a tab outside it keeps the tab there (Arc)")
        expect(!store.isExpanded(folder.id) && !store.peekedTabs(in: folder.id).contains { $0.id == cobalt.id },
               "the folder stays closed and its other tabs stay hidden")

        store.setExpanded(folder.id, true)
        store.setExpanded(folder.id, false)
        expect(store.peekedTabs(in: folder.id).isEmpty, "opening and closing it while another tab is open drops the peek")
        store.selectTab(pdf.id)
        store.selectTab(elsewhere.id)
        _ = store.resetPinnedTab(pdf.id)
        expect(store.peekedTabs(in: folder.id).isEmpty, "closing the tab (⌘W) takes it out")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// A collapsed pinned section keeps the pinned tab you were last on in sight once you pick a
    /// favorite or a Today tab (Arc's peekedPinnedSidebarItemID; X DM 6 Nov 2026: Reddit vanished
    /// from under the space name as soon as YouTube was picked).
    @MainActor
    private static func collapsedPinnedPeek() {
        let store = AppComposition(clock: ManualScheduler()).store
        let space = store.focusedSpace
        let favorite = store.createTab(url: "https://youtube.com/", pinned: true, select: false, parent: space.favoritesContainerID)
        let reddit = store.createTab(url: "https://reddit.com/", pinned: true, select: false, parent: space.pinnedContainerID)
        let mail = store.createTab(url: "https://mail.example/", pinned: true, select: false, parent: space.pinnedContainerID)
        let today = store.createTab(url: "https://example.net/", select: true)
        store.togglePinnedCollapsed(space.id)
        let listed = { store.listedPinnedItems(in: store.focusedSpace).map(\.id) }
        expect(listed().isEmpty, "a collapsed section on a Today tab lists nothing")

        store.selectTab(reddit.id)
        expect(listed() == [reddit.id], "picking a pinned tab lists it")
        store.selectTab(favorite.id)
        expect(listed() == [reddit.id], "it stays in sight when a favorite is picked")
        store.selectTab(today.id)
        expect(listed() == [reddit.id], "and when a Today tab is picked")
        store.selectTab(mail.id)
        store.selectTab(favorite.id)
        expect(listed() == [mail.id], "only the last pinned tab stays, not every one you were on")

        let other = store.addWindow(spaceID: space.id, frame: nil)
        expect(store.listedPinnedItems(in: store.focusedSpace, window: other.id).isEmpty, "another window keeps its own")

        store.togglePinnedCollapsed(space.id)
        store.togglePinnedCollapsed(space.id)
        expect(listed().isEmpty, "collapsing again keeps only the open tab's row, as a closed folder does")
        store.selectTab(reddit.id)
        store.selectTab(today.id)
        _ = store.resetPinnedTab(reddit.id)
        expect(listed().isEmpty, "closing it (⌘W) takes it out")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Tab groups in Today (Arc's tabGroup items, which Tidy Tabs made): an older sidebar.json keeps
    /// them, and moves and the header's actions work on them, on the production store.
    @MainActor
    private static func tabGroups() {
        let store = AppComposition(clock: ManualScheduler()).store
        // A space of its own: earlier checks leave tabs in the first one.
        let sid = store.createSpace(title: "Groups", emoji: "🧹").id
        let today = store.focusedSpace.todayContainerID
        let names = ["Mars", "Baguette", "Saturn", "Croissant", "Python", "Rust", "Mail"]
        let tabs = names.map { store.createTab(url: "https://example.org/\($0)", in: sid, select: false) }
        let byName = Dictionary(uniqueKeysWithValues: zip(names, tabs.map(\.id)))
        // What an older Cra's Tidy wrote: three groups under a loose tab.
        let members = [("Bread", ["Baguette", "Croissant"]), ("Planets", ["Saturn", "Mars"]), ("Code", ["Python", "Rust"])]
        let groupItems = members.map { name, tabNames in
            var g = SidebarItem.tabGroup(name, parent: today)
            g.children = tabNames.map { byName[$0]! }
            return g
        }
        let parentOf = Dictionary(uniqueKeysWithValues: groupItems.flatMap { g in g.children.map { ($0, g.id) } })
        var doc = store.document
        doc.items = doc.items.map { item in
            var item = item
            if item.id == today { item.children = [byName["Mail"]!] + groupItems.map(\.id) }
            if let g = parentOf[item.id] { item.parentID = g }
            return item
        } + groupItems
        store.replace(document: doc)
        let (bread, planets, code) = (groupItems[0].id, groupItems[1].id, groupItems[2].id)
        expect(groupItems.allSatisfy { store.item($0.id)?.isTabGroup == true && store.isExpanded($0.id) }, "the groups load, open")
        expect(store.item(planets)?.children == [byName["Saturn"]!, byName["Mars"]!], "with their tabs")
        expect(store.integrityProblems().isEmpty, "and the sidebar is sound")

        // Moves: groups stay at the top of Today and hold tabs.
        let pinned = store.focusedSpace.pinnedContainerID
        store.moveItem(bread, to: pinned, index: 0)
        expect(store.item(bread)?.parentID == today, "a group doesn't move into the pinned tabs")
        let folder = store.createFolder(named: "F", in: pinned)
        store.moveItem(folder.id, to: bread, index: 0)
        expect(store.item(folder.id)?.parentID == pinned, "a folder doesn't go into a group")
        store.moveItem(byName["Mail"]!, to: bread, index: 0)
        expect(store.item(bread)!.children.first == byName["Mail"], "a tab dropped on a group joins it")
        store.moveItem(byName["Mail"]!, to: today, index: 0)

        store.removeGroupHeader(bread)
        expect(store.item(bread) == nil && store.item(today)!.children.prefix(3) == [byName["Mail"]!, byName["Baguette"]!, byName["Croissant"]!],
               "Remove header leaves the tabs loose where the group was")
        let made = store.folderFromGroup(code)
        expect(made?.title == "Code" && store.item(pinned)!.children.first == made?.id && made?.children.count == 2
               && store.item(code) == nil && store.isExpanded(made!.id) && store.isPinned(byName["Python"]!),
               "Create Folder makes an open folder at the top of Pinned with the group's tabs, now pinned")

        store.archiveTab(byName["Saturn"]!, reason: .manual)
        expect(store.item(planets)?.children == [byName["Mars"]!], "closing one tab keeps the group")
        store.saveAll()
        let restored = AppComposition(clock: ManualScheduler()).store
        expect(restored.item(planets)?.isTabGroup == true && restored.item(planets)?.title == "Planets", "a group reads back after a relaunch")
        store.archiveTab(byName["Mars"]!, reason: .manual)
        expect(store.item(planets) == nil && !store.item(today)!.children.contains(planets), "its last tab takes the header with it")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #191 #180
    /// A tab dropped on the middle of a pinned tab makes a split, not a folder (#191), in the
    /// pinned tab's place, as Arc 1.172 does (#180, observed live): a Today tab becomes a pinned
    /// split with it, two pinned tabs combine where the target was, inside its folder if it has
    /// one. Both tabs move into the split (no copies), the dropped one on the side it was dropped,
    /// its pane focused.
    @MainActor
    private static func dropOnPinnedTabSplits() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Drop", emoji: "🪂").id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        let first = store.createTab(url: "https://example.com/first", title: "First", in: sid, pinned: true, select: false)
        let pinned = store.createTab(url: "https://example.com/pinned", title: "Pinned", in: sid, pinned: true, select: false)
        let last = store.createTab(url: "https://example.com/last", title: "Last", in: sid, pinned: true, select: false)
        let older = store.createTab(url: "https://example.com/older", in: sid, select: false)
        let dragged = store.createTab(url: "https://example.com/dragged", in: sid, select: false)

        // A Today tab on the left half of the pinned row: .split(with: pinned, leading: true).
        guard let split = store.combineIntoSplit(dragged.id, onto: pinned.id, leading: true) else {
            return expect(false, "the drop makes a split")
        }
        expect(store.children(of: space.pinnedContainerID).map(\.id) == [first.id, split.id, last.id],
               "the split is pinned, in the pinned tab's place")
        expect(store.children(of: space.todayContainerID).map(\.id) == [older.id], "the dropped tab left Today; nothing opened there")
        expect(store.children(of: split.id).map(\.id) == [dragged.id, pinned.id],
               "both tabs are the panes, the dropped one on the side it was dropped")
        expect(store.isPinned(dragged.id) && store.item(dragged.id)?.tab?.savedURL == "https://example.com/dragged",
               "the dropped tab is pinned, its page its home")
        expect(store.item(split.id)?.split?.focusTabID == dragged.id, "the dropped tab's pane is focused")

        // Pinned on pinned (the reporter's case), inside a folder, on the right half.
        let folder = store.createFolder(named: "F", in: space.pinnedContainerID)
        let a = store.createTab(url: "https://example.com/a", in: sid, pinned: true, select: false, parent: folder.id)
        let b = store.createTab(url: "https://example.com/b", in: sid, pinned: true, select: false, parent: folder.id)
        guard let inner = store.combineIntoSplit(last.id, onto: b.id, leading: false) else {
            return expect(false, "the second drop makes a split")
        }
        expect(store.children(of: folder.id).map(\.id) == [a.id, inner.id] && store.children(of: inner.id).map(\.id) == [b.id, last.id],
               "two pinned tabs combine in the target's folder, with no new folder and no copy")
        expect(store.children(of: space.pinnedContainerID).map(\.id) == [first.id, split.id, folder.id], "the dropped tab left its slot")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #21
    /// ⌘Z (Arc, #21) brings back the tab closed last, open, then the one closed before it, each
    /// where it was: a pinned tab closed with its ✕ comes back pinned.
    @MainActor
    private static func reopenClosedTabs() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Undo", emoji: "↩️").id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        let pinned = store.createTab(url: "https://example.com/undo-pinned", in: sid, pinned: true, select: false)
        let first = store.createTab(url: "https://example.com/undo-first", in: sid)
        let second = store.createTab(url: "https://example.com/undo-second", in: sid)
        store.archiveTab(pinned.id, reason: .manual)
        store.archiveTab(first.id, reason: .manual)
        store.archiveTab(second.id, reason: .manual)
        expect(store.reopenLastArchived()?.id == second.id && store.selectedTabID == second.id
               && store.spaceID(ofItem: second.id) == sid && !store.isPinned(second.id),
               "⌘Z brings back the tab closed last, in its space's Today, open")
        expect(store.reopenLastArchived()?.id == first.id && store.selectedTabID == first.id, "again: the one closed before it")
        expect(store.reopenLastArchived()?.id == pinned.id && store.isPinned(pinned.id)
               && store.children(of: space.pinnedContainerID).map(\.id) == [pinned.id], "a pinned tab comes back pinned")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #566
    /// ⇧⌘T after ⌘W on the open pinned tab (Close and Keep Pinned) brings the tab back at the page
    /// it was on, not at its pinned page (#566), taking turns with archived tabs by when each
    /// closed. A pinned split comes back with every pane where it was.
    @MainActor
    private static func reopenClosedPinnedTabs() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()  // what earlier tests archived (and saved) would come back first
        let sid = store.createSpace(title: "Pinned Undo", emoji: "📌").id
        let pinned = store.createTab(url: "https://example.com/pinned", title: "Home", in: sid, pinned: true, select: false)
        let today = store.createTab(url: "https://example.com/today", in: sid)

        store.archiveTab(today.id, reason: .manual)
        clock.advance(by: 60)
        store.selectTab(pinned.id)
        store.updateTab(pinned.id, url: "https://example.com/pinned/video", title: "Video")
        store.closePinnedTab(pinned.id, wasOpen: true)
        store.selectTab(nil)
        expect(store.item(pinned.id)?.tab?.url == "https://example.com/pinned",
               "⌘W puts the pinned tab back on its pinned page")

        expect(store.reopenLastClosed() != nil && store.selectedTabID == pinned.id
               && store.item(pinned.id)?.tab?.url == "https://example.com/pinned/video"
               && store.item(pinned.id)?.tab?.savedTitle == "Video",
               "⇧⌘T brings back the pinned tab closed last at the page it was on (#566)")
        expect(store.item(pinned.id)?.tab?.savedURL == "https://example.com/pinned" && store.isPinned(pinned.id),
               "and its pinned page stays what it was")
        expect(store.reopenLastClosed() == .archived(today.id) && store.selectedTabID == today.id,
               "⇧⌘T again brings back the tab archived before it")

        // A pinned tab closed from the background isn't on the stack: only the open one is.
        store.updateTab(pinned.id, url: "https://example.com/pinned/elsewhere")
        store.closePinnedTab(pinned.id, wasOpen: false)
        expect(store.reopenLastClosed() == nil, "a pinned tab closed in the background leaves nothing to reopen")

        // A pinned split closes as one and comes back with each pane on its page.
        let left = store.createTab(url: "https://example.com/left", in: sid, pinned: true, select: false)
        let right = store.createTab(url: "https://example.com/right", in: sid, pinned: true, select: false)
        guard store.createSplit(with: [left.id, right.id], inPlace: true) != nil, store.isPinned(left.id) else { return expect(false, "the split is made") }
        store.selectTab(right.id)
        store.updateTab(left.id, url: "https://example.com/left/deep")
        store.updateTab(right.id, url: "https://example.com/right/deep")
        let panes = store.closePinnedTab(right.id, wasOpen: true)
        store.selectTab(nil)
        expect(Set(panes) == [left.id, right.id] && store.item(left.id)?.tab?.url == "https://example.com/left",
               "⌘W on a pinned split takes every pane home")
        store.reopenLastClosed()
        expect(store.selectedTabID == right.id && store.item(left.id)?.tab?.url == "https://example.com/left/deep"
               && store.item(right.id)?.tab?.url == "https://example.com/right/deep",
               "⇧⌘T brings the split back with both panes where they were")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #601
    /// Settings ▸ Tabs ▸ "Reopen tabs from this Space only" (#601, not in Arc). The issue's steps:
    /// Tab 1 closed in Space A, Tab 2 in Space B, then ⇧⌘T back in Space A. Arc switches to Space B
    /// for Tab 2, and so does Cra by default; with the switch on, Tab 1 comes back in Space A.
    @MainActor
    private static func reopenClosedTabInThisSpaceOnly() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let a = store.createSpace(title: "Reopen A", emoji: "A", focus: true).id
        let b = store.createSpace(title: "Reopen B", emoji: "B", focus: false).id
        let pinnedA = store.createTab(url: "https://example.com/a-pinned", in: a, pinned: true, select: false)
        let tab1 = store.createTab(url: "https://example.com/tab1", in: a)
        store.archiveTab(tab1.id, reason: .manual)
        clock.advance(by: 60)
        store.focusSpace(b)
        let tab2 = store.createTab(url: "https://example.com/tab2", in: b)
        store.archiveTab(tab2.id, reason: .manual)
        clock.advance(by: 60)
        store.focusSpace(a)

        expect(store.reopenLastClosed() == .archived(tab2.id) && store.focusedSpaceID == b,
               "by default ⇧⌘T brings back the tab closed last, in its own Space, as in Arc")
        store.archiveTab(tab2.id, reason: .manual)
        clock.advance(by: 60)
        store.focusSpace(a)

        store.settings.reopenClosedTabCurrentSpaceOnly = true
        expect(store.reopenLastClosed() == .archived(tab1.id) && store.focusedSpaceID == a && store.selectedTabID == tab1.id,
               "with the switch on, ⇧⌘T brings back the tab closed in this Space and stays in it")

        // A pinned tab closed in B waits for B; A's own comes back first.
        store.selectTab(pinnedA.id)
        store.updateTab(pinnedA.id, url: "https://example.com/a-pinned/deep")
        store.closePinnedTab(pinnedA.id, wasOpen: true)
        clock.advance(by: 60)
        store.selectTab(nil)
        let reopened = store.reopenLastClosed()
        expect(reopened?.tabID == pinnedA.id && store.item(pinnedA.id)?.tab?.url == "https://example.com/a-pinned/deep"
               && store.focusedSpaceID == a,
               "a pinned tab closed in this Space comes back in it")
        expect(store.reopenLastClosed() == nil && store.focusedSpaceID == a,
               "with nothing left closed in this Space, ⇧⌘T stays put though Space B has a closed tab")
        store.focusSpace(b)
        expect(store.reopenLastClosed() == .archived(tab2.id) && store.focusedSpaceID == b,
               "and Space B's tab is still there for Space B")
        store.settings.reopenClosedTabCurrentSpaceOnly = false
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Settings ▸ General ▸ "Reopen tabs without switching to them" (not in Arc): a tab closed with its ✕ while another
    /// tab was selected comes back in its place, and the selected tab stays selected; a tab closed while selected (⌘W)
    /// comes back selected. Off, as in Arc, ⇧⌘T and ⌘Z select whatever they bring back.
    @MainActor
    private static func reopenClosedTabKeepingTheSelection() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let keeps = store.settings.reopenClosedTabKeepsSelection
        defer { store.settings.reopenClosedTabKeepsSelection = keeps }
        let sid = store.createSpace(title: "Reopen Keeps", emoji: "👆", focus: true).id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        let open = store.createTab(url: "https://example.com/keep-open", in: sid).id
        let hovered = store.createTab(url: "https://example.com/keep-hovered", in: sid).id
        let other = store.createTab(url: "https://example.com/keep-other", in: sid).id
        let order = store.children(of: space.todayContainerID).map(\.id)
        func close(_ id: UUID) {
            store.archiveTab(id, reason: .manual)
            clock.advance(by: 1)
        }

        store.settings.reopenClosedTabKeepsSelection = false
        store.selectTab(open)
        close(hovered)
        expect(store.selectedTabID == open, "the ✕ on a tab that isn't open leaves the open tab open")
        expect(store.reopenLastClosed() == .archived(hovered) && store.selectedTabID == hovered,
               "off, as in Arc, ⇧⌘T opens the tab it brings back")

        store.settings.reopenClosedTabKeepsSelection = true
        store.selectTab(open)
        close(hovered)
        expect(store.reopenLastClosed() == .archived(hovered) && store.selectedTabID == open
               && store.children(of: space.todayContainerID).map(\.id) == order,
               "on, it comes back in its place and the open tab stays open")
        close(open)
        expect(store.selectedTabID != open, "⌘W on the open tab opens another")
        expect(store.reopenLastClosed() == .archived(open) && store.selectedTabID == open,
               "on, a tab closed while open comes back open")

        // A mark goes with its archive entry, and none is kept while the switch is off (#1133's review).
        close(hovered)
        close(other)
        expect(store.closedWhileUnselected == [hovered, other], "on, tabs closed with another one open are marked")
        store.removeFromArchive(hovered)
        expect(store.closedWhileUnselected == [other], "Remove from the Archive takes its mark")
        store.clearArchive()
        expect(store.closedWhileUnselected.isEmpty, "Clear the Archive takes every mark")
        store.settings.reopenClosedTabKeepsSelection = false
        let later = store.createTab(url: "https://example.com/keep-later", in: sid).id
        store.selectTab(open)
        close(later)
        expect(store.closedWhileUnselected.isEmpty, "off, a background close leaves no mark")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// "Reopen tabs without switching to them": a Today tab the archive pass took comes back on ⇧⌘T without being
    /// opened, and is active from then for the archive pass, as a tab opened in the background is. With its old time, the
    /// next pass took it again. restoreArchived(select: false) stamps it for the Library's Restore (#1129,
    /// restoredWithoutSelectingOutlivesTheNextArchivePass); this pins the same stamp on ⇧⌘T's way through reopenLastClosed.
    @MainActor
    private static func reopenedUnselectedTabOutlastsTheNextArchivePass() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let keeps = store.settings.reopenClosedTabKeepsSelection
        let after = store.settings.autoArchive(profileID: nil)
        defer {
            store.settings.reopenClosedTabKeepsSelection = keeps
            store.settings.setAutoArchive(after, profileID: nil, otherProfiles: [])
        }
        store.settings.reopenClosedTabKeepsSelection = true
        store.settings.setAutoArchive(.after(.twelveHours), profileID: nil, otherProfiles: [])
        let sid = store.createSpace(title: "Reopen Idle", emoji: "💤", focus: true).id
        let open = store.createTab(url: "https://example.com/idle-open", in: sid).id
        let idle = store.createTab(url: "https://example.com/idle-closed", in: sid, select: false).id
        clock.advance(by: 12 * 3600 + 1)
        // As the pass takes it; the pass itself would also take what earlier tests left in other spaces.
        store.archiveTab(idle, reason: .auto)
        expect(store.reopenLastClosed() == .archived(idle) && store.selectedTabID == open,
               "⇧⌘T brings back the tab the pass took, and the open tab stays open")
        clock.advance(by: AppComposition.autoArchiveInterval)
        store.runAutoArchive()
        expect(store.item(idle) != nil, "the next pass leaves it: it came back just now")
        clock.advance(by: 12 * 3600)
        store.runAutoArchive()
        expect(store.item(idle) == nil && store.item(open) != nil, "12 idle hours later the pass takes it again, not the open tab")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// ⇧⌘T puts a closed tab back where it was in its list, as Arc 1.176.0 does, not at the top of Today
    /// with the new tabs: with new tabs at the top or at the bottom, three closed in turn back in their
    /// order, at the end of a list that got shorter meanwhile, at its place in Pinned, in its folder, and
    /// with "Reopen tabs from this Space only" on (#601). The Library and the command bar put a Today tab
    /// at the top of Today and a pinned tab at the end of Pinned, as Arc 1.176.0's View Archive puts a
    /// tab at the top. A tab whose folder or space is gone goes there on ⇧⌘T too.
    @MainActor
    private static func reopenClosedTabWhereItWas() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let newTabsAtTop = store.settings.newTabsAtTop
        defer { store.settings.newTabsAtTop = newTabsAtTop }
        let sid = store.createSpace(title: "Reopen Here", emoji: "📍", focus: true).id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        func list(_ container: UUID) -> [UUID] { store.children(of: container).map(\.id) }
        func close(_ id: UUID) {
            store.archiveTab(id, reason: .manual)
            clock.advance(by: 1)
        }
        let today = space.todayContainerID
        let pinned = space.pinnedContainerID

        store.settings.newTabsAtTop = true
        let a = store.createTab(url: "https://example.com/here-a", in: sid).id
        let b = store.createTab(url: "https://example.com/here-b", in: sid).id
        let c = store.createTab(url: "https://example.com/here-c", in: sid).id
        let d = store.createTab(url: "https://example.com/here-d", in: sid).id
        let order = list(today)
        expect(order == [d, c, b, a], "new tabs go on top")
        close(b)
        expect(store.reopenLastClosed() == .archived(b) && list(today) == order && store.selectedTabID == b,
               "⇧⌘T puts a Today tab back where it was, not at the top with the new tabs")

        close(c)
        close(a)
        close(d)
        let reopened = (0..<3).map { _ in store.reopenLastClosed() }
        expect(reopened == [.archived(d), .archived(a), .archived(c)] && list(today) == order,
               "three tabs closed in turn come back in their order")

        // The list got shorter meanwhile: the tab goes as near its place as the list now allows.
        close(a)
        store.moveItem(c, to: pinned, index: 0)
        store.reopenLastClosed()
        expect(list(today) == [d, b, a], "a tab from the bottom of a list that got shorter comes back at its end")
        store.moveItem(c, to: today, index: 1)

        store.settings.newTabsAtTop = false
        close(b)
        expect(store.reopenLastClosed() == .archived(b) && list(today) == order,
               "with new tabs at the bottom too, the tab comes back where it was")

        let pins = ["p", "q", "r"].map { store.createTab(url: "https://example.com/here-\($0)", in: sid, pinned: true, select: false).id }
        expect(list(pinned) == pins, "pinned tabs go at the end of Pinned")
        close(pins[1])
        expect(store.reopenLastClosed() == .archived(pins[1]) && list(pinned) == pins,
               "a pinned tab archived from the middle of Pinned comes back at its place")

        // The Library's restore, which the command bar's archive rows share, keeps the top of Today and the end of Pinned.
        close(b)
        store.restoreArchived(b)
        expect(list(today) == [b, d, c, a], "a Today tab restored from the Library goes to the top of Today, as from Arc's View Archive")
        store.moveItem(b, to: today, index: 3)
        close(pins[1])
        store.restoreArchived(pins[1])
        expect(list(pinned) == [pins[0], pins[2], pins[1]], "a pinned tab restored from the Library goes to the end of Pinned")
        store.moveItem(pins[1], to: pinned, index: 1)

        // Folders live in Pinned (createFolder(combining:with:)).
        let folder = store.createFolder(named: "Kept", in: pinned, index: 0).id
        let inFolder = ["x", "y", "z"].map { store.createTab(url: "https://example.com/here-\($0)", in: sid, parent: folder).id }
        expect(list(folder) == inFolder, "with new tabs at the bottom, a folder fills in order")
        close(inFolder[1])
        store.reopenLastClosed()
        expect(list(folder) == inFolder, "a tab closed out of a folder comes back at its place in it")
        close(inFolder[1])
        store.restoreArchived(inFolder[1])
        expect(list(folder) == inFolder, "and from the Library too")

        close(inFolder[1])
        store.moveItem(inFolder[0], to: pinned, index: nil)
        store.moveItem(inFolder[2], to: pinned, index: nil)
        store.deleteFolder(folder)
        expect(store.reopenLastClosed() == .archived(inFolder[1]) && list(pinned) == pins + [inFolder[0], inFolder[2], inFolder[1]],
               "a tab whose folder is gone comes back at the end of Pinned, not at its place in the folder")

        store.settings.reopenClosedTabCurrentSpaceOnly = true
        close(c)
        expect(store.reopenLastClosed() == .archived(c) && list(today) == order && store.focusedSpaceID == sid,
               "with \"Reopen tabs from this Space only\" on, the tab comes back where it was in this Space")
        store.settings.reopenClosedTabCurrentSpaceOnly = false

        let gone = store.createSpace(title: "Reopen Gone", emoji: "🕳️", focus: false).id
        let away = ["g", "h"].map { store.createTab(url: "https://example.com/here-\($0)", in: gone, select: false).id }
        close(away[1])
        store.moveItem(away[0], to: today, index: nil)
        store.deleteSpace(gone)
        expect(store.reopenLastClosed() == .archived(away[1]) && list(today) == [away[1]] + order + [away[0]] && store.focusedSpaceID == sid,
               "a tab whose space is gone comes back at the top of this space's Today, not at its place in the other's")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// ⇧⌘T puts a tab back at the index it was closed from, not next to the neighbours it had, as Arc 1.176.0
    /// does (measured by hand): with Today A, B, C, D, E, close C, then move E to the top or open a new tab
    /// at the top, and C comes back at index 2 either way.
    @MainActor
    private static func reopenClosedTabAfterTheListChanged() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let newTabsAtTop = store.settings.newTabsAtTop
        defer { store.settings.newTabsAtTop = newTabsAtTop }
        func list(_ container: UUID) -> [UUID] { store.children(of: container).map(\.id) }
        /// A fresh Space whose Today reads A, B, C, D, E from the top, with C closed.
        func spaceWithCClosed(_ title: String) -> (sid: UUID, today: UUID, tabs: [UUID])? {
            store.settings.newTabsAtTop = false
            let sid = store.createSpace(title: title, emoji: "📍", focus: true).id
            guard let space = store.space(sid) else { return nil }
            let tabs = ["a", "b", "c", "d", "e"].map { store.createTab(url: "https://example.com/index-\($0)", in: sid).id }
            expect(list(space.todayContainerID) == tabs, "Today reads A, B, C, D, E from the top")
            store.archiveTab(tabs[2], reason: .manual)
            clock.advance(by: 1)
            return (sid, space.todayContainerID, tabs)
        }

        guard let moved = spaceWithCClosed("Reopen Moved") else { return expect(false, "the space is made") }
        let (a, b, c, d, e) = (moved.tabs[0], moved.tabs[1], moved.tabs[2], moved.tabs[3], moved.tabs[4])
        store.moveItem(e, to: moved.today, index: 0)
        expect(list(moved.today) == [e, a, b, d], "E moved to the top of Today while C is closed")
        expect(store.reopenLastClosed() == .archived(c) && list(moved.today) == [e, a, c, b, d],
               "⇧⌘T after E moved to the top puts C back at its old index, E, A, C, B, D, as in Arc 1.176.0, not next to its old neighbours (E, A, B, C, D)")

        guard let opened = spaceWithCClosed("Reopen New") else { return expect(false, "the second space is made") }
        let (a2, b2, c2, d2, e2) = (opened.tabs[0], opened.tabs[1], opened.tabs[2], opened.tabs[3], opened.tabs[4])
        store.settings.newTabsAtTop = true
        let n = store.createTab(url: "https://example.com/index-n", in: opened.sid).id
        expect(list(opened.today) == [n, a2, b2, d2, e2], "a new tab goes to the top of Today while C is closed")
        expect(store.reopenLastClosed() == .archived(c2) && list(opened.today) == [n, a2, c2, b2, d2, e2],
               "⇧⌘T after a new tab opened at the top puts C back at its old index, N, A, C, B, D, E, as in Arc 1.176.0, not next to its old neighbours (N, A, B, C, D, E)")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// ⇧⌘T and ⌘Z after a group's header ✕ (Discussion #1104): one press brings the group back as it was, in its place,
    /// with its tabs, open or closed as it was. The ✕ (SpaceListView.closeTabGroup) keeps the record, then closes each tab
    /// as MainWindowController.closeTab does a Today tab's, the open one last: a ⌘-click group goes at one link, a Tidy
    /// Tabs group with its last tab. The tabs behind the one shown count from now for auto-archive. The Library brings a
    /// tab back alone and ends the record, and so does a page's "Leave site?" Cancel during the ✕ (Greptile on #1207).
    /// After Delete Folder on a pinned folder, as Arc 1.176.1 does (review of #1207): ⇧⌘T brings back the folder and the
    /// folder in it first, empty, then one tab per press into its folder, pinned; ⌘Z brings it back with its tabs at once,
    /// and on a folder inside it, back in that folder.
    @MainActor
    private static func reopenAndUndoBringBackAClosedGroup() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let links = store.settings.groupCommandClickedLinks, cards = store.settings.folderCards
        defer { store.settings.groupCommandClickedLinks = links; store.settings.folderCards = cards }
        store.settings.groupCommandClickedLinks = true
        let sid = store.createSpace(title: "Reopen closed groups", emoji: "🗂️", focus: true).id
        guard let space = store.space(sid) else { return expect(false, "set up: the space Reopen closed groups") }
        let today = space.todayContainerID, pinned = space.pinnedContainerID
        func list(_ container: UUID) -> [UUID] { store.children(of: container).map(\.id) }
        // AppDelegate.undoClosedTab: the last Tidy, then a removed favorite, then what ⇧⌘T reopens, with ⌘Z's own step
        // after Delete Folder.
        func commandZ() {
            if store.undoTidy() || store.undoRemoveFavorite() { return }
            store.reopenLastClosed(undo: true)
        }
        // The header's ✕ (SpaceListView.closeTabGroup): the record first, then each tab, the open one last (closeTabs).
        func pressClose(_ group: UUID) {
            store.keepClosedGroup(group)
            let open = store.selectedTabID
            let ids = store.tabs(under: group).map(\.id)
            for id in ids.filter({ $0 != open }) + ids.filter({ $0 == open }) { store.archiveTab(id, reason: .manual) }
            clock.advance(by: 1)
        }
        func tab(_ name: String, parent: UUID, at index: Int) -> UUID {
            store.createTab(url: "https://\(name).example/reopen-group", in: sid, select: false, parent: parent, index: index).id
        }

        // A ⌘-click group: Group 1, open, with source and its two links, between above and below.
        let above = tab("above", parent: today, at: 0), source = tab("source", parent: today, at: 1)
        let below = tab("below", parent: today, at: 2)
        func click(from tab: UUID, _ name: String) -> UUID? {
            guard let slot = store.linkGroupSlot(for: tab) else { return nil }
            return store.createTab(url: "https://\(name).example/reopen-group", in: sid, select: false, parent: slot.parent,
                                   index: slot.index, referrer: tab).id
        }
        guard let l1 = click(from: source, "l1"), let l2 = click(from: source, "l2"), let group = store.item(source)?.parentID,
              let before = store.item(group), before.isLinkGroup, before.children == [source, l1, l2],
              list(today) == [above, group, below], store.isExpanded(group) else {
            return expect(false, "set up: Group 1, open, with source, l1 and l2, between above and below")
        }
        store.selectTab(l1)
        func groupIsBack(_ label: String) {
            expect(store.item(group) == before && list(today) == [above, group, below] && store.isExpanded(group),
                   "\(label): Group 1 as it was, open, in its place between above and below")
            expect(!store.archive.contains { before.children.contains($0.id) } && store.selectedTabID == l1,
                   "\(label): its tabs out of the Archive, and l1, open when the ✕ was pressed, in front")
        }

        pressClose(group)
        expect(store.item(group) == nil && list(today) == [above, below] && store.archive.count == 3,
               "set up: the ✕ archives source, l1 and l2, and Group 1 goes with them")
        expect(store.reopenLastClosed() == .archived(l1), "⇧⌘T takes l1, closed last")
        groupIsBack("⇧⌘T")
        expect([source, l2].allSatisfy { store.item($0)?.tab?.timeLastActiveAt == clock.now },
               "source and l2, back behind l1, count from now for auto-archive")
        pressClose(group)
        commandZ()
        groupIsBack("⌘Z")

        pressClose(group)
        store.restoreArchived(l2, select: false)
        expect(store.item(group) == nil && list(today).first == l2, "the Library brings l2 back alone, at the top of Today")
        expect(store.reopenLastClosed() == .archived(l1) && store.item(group) == nil && store.item(l1)?.parentID == today,
               "and ends the record: the next ⇧⌘T brings l1 back alone, as before")

        // Delete Folder on a pinned folder: Project, open, with p1, Docs closed with p2, and p3, between first and last.
        let first = store.createTab(url: "https://first.example/reopen-group", in: sid, pinned: true, select: false).id
        let project = store.createFolder(named: "Project", in: pinned).id
        let last = store.createTab(url: "https://last.example/reopen-group", in: sid, pinned: true, select: false).id
        let p1 = tab("p1", parent: project, at: 0)
        let docs = store.createFolder(named: "Docs", in: project).id
        let p2 = tab("p2", parent: docs, at: 0), p3 = tab("p3", parent: project, at: 2)
        store.setFolderSymbol(.airplane, for: project)
        store.setExpanded(project, true)
        store.setExpanded(docs, false)
        guard let projectBefore = store.item(project), let docsBefore = store.item(docs), projectBefore.children == [p1, docs, p3],
              docsBefore.children == [p2], list(pinned) == [first, project, last] else {
            return expect(false, "set up: Project in Pinned between first and last, holding p1, Docs with p2, and p3")
        }
        store.deleteFolder(project)
        expect(store.item(project) == nil && store.item(docs) == nil && list(pinned) == [first, last],
               "set up: Delete Folder takes Project and Docs away")
        clock.advance(by: 1)
        var projectAlone = projectBefore, docsAlone = docsBefore
        projectAlone.children = [docs]
        docsAlone.children = []
        func archived(_ ids: [UUID]) -> Bool { ids.allSatisfy { id in store.archive.contains { $0.id == id } } }
        expect(store.reopenLastClosed() == .archived(p3) && store.item(project) == projectAlone && store.item(docs) == docsAlone
               && list(pinned) == [first, project, last] && archived([p1, p2, p3]),
               "the first ⇧⌘T: Project with Docs in it and no tab, with Project's icon, in its place in Pinned; p1, p2 and p3 stay in the Archive")
        expect(store.isExpanded(project) && !store.isExpanded(docs), "Project open and Docs closed, as they were")
        expect(store.reopenLastClosed() == .archived(p3) && store.item(project)?.children == [docs, p3] && store.isPinned(p3)
               && archived([p1, p2]), "the next ⇧⌘T: p3, archived last, back into Project after Docs, pinned")
        expect(store.reopenLastClosed() == .archived(p2) && store.item(docs)?.children == [p2] && store.isPinned(p2),
               "the next: p2 back into Docs")
        expect(store.reopenLastClosed() == .archived(p1) && store.item(project) == projectBefore && store.item(docs) == docsBefore
               && !archived([p1]) && store.isPinned(p1), "the next: p1 first in Project, which is as it was again")
        store.deleteFolder(project)
        clock.advance(by: 1)
        commandZ()
        expect(store.item(project) == projectBefore && store.item(docs) == docsBefore && list(pinned) == [first, project, last]
               && !store.archive.contains { [p1, p2, p3].contains($0.id) } && [p1, p2, p3].allSatisfy(store.isPinned),
               "⌘Z after Delete Folder: Project back with Docs and all three tabs at once, in its place, pinned")
        store.deleteFolder(docs)
        clock.advance(by: 1)
        commandZ()
        expect(store.item(docs) == docsBefore && store.item(project)?.children == [p1, docs, p3] && store.isPinned(p2),
               "⌘Z after Delete Folder on Docs puts it back in Project, in its place, p2 pinned in it")

        // A Tidy Tabs group closed on cards: the ✕ archives both tabs and the group goes; ⇧⌘T brings it back, closed.
        guard let made = tidyGroup(in: store, space: "Reopen closed Tidy"), let tidyToday = store.space(made.sid)?.todayContainerID
        else { return expect(false, "set up: Tidy makes the group Reading of two tabs") }
        store.settings.folderCards = true
        store.setExpanded(made.group, false)
        guard let readingBefore = store.item(made.group) else { return expect(false, "set up: Reading") }
        let tidyList = list(tidyToday)
        pressClose(made.group)
        expect(store.item(made.group) == nil && list(tidyToday) == tidyList.filter { $0 != made.group },
               "set up: the ✕ takes Reading away with its tabs")
        store.reopenLastClosed()
        expect(store.item(made.group) == readingBefore && list(tidyToday) == tidyList && !store.isExpanded(made.group),
               "a Tidy Tabs group comes back as one, with its tabs, in its place, closed on cards as it was")

        // The ✕ on Reading again, but one tab's page asks and Cancel keeps it (MainWindowController.askPagesBeforeClosing):
        // the other tab goes, and the record with the Cancel. Closing the kept tab later takes Reading away, and ⇧⌘T then
        // brings back that tab alone, not Reading.
        guard let kept = store.item(made.group)?.children.first else { return expect(false, "set up: Reading's first tab") }
        store.keepClosedGroup(made.group)
        for id in store.tabs(under: made.group).map(\.id) where id != kept { store.archiveTab(id, reason: .manual) }
        store.closeCanceled(kept)
        clock.advance(by: 1)
        store.archiveTab(kept, reason: .manual)
        expect(store.item(made.group) == nil, "set up: closing the kept tab later takes Reading away")
        expect(store.reopenLastClosed() == .archived(kept) && store.item(made.group) == nil && store.item(kept)?.parentID == tidyToday,
               "⇧⌘T after a canceled ✕: the kept tab back alone in Today, not Reading")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// A ⌘-click group of two goes at one tab when the other closes by its row's ✕, ⌘W or its menu (each archives a Today
    /// tab through archiveTab), and the tab left takes its place. One ⇧⌘T, or ⌘Z, builds the group again as it was, in its
    /// place, open, with both tabs in their order. The header's ✕ still brings both back on one press, and the Library
    /// brings a tab back alone and ends the record.
    @MainActor
    private static func reopenAndUndoBringBackACommandClickGroupThatWentWithItsTab() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        store.clearArchive()
        let links = store.settings.groupCommandClickedLinks
        defer { store.settings.groupCommandClickedLinks = links }
        store.settings.groupCommandClickedLinks = true
        let sid = store.createSpace(title: "Reopen a group gone with its tab", emoji: "🔗", focus: true).id
        guard let today = store.space(sid)?.todayContainerID else { return expect(false, "set up: the space") }
        func list() -> [UUID] { store.children(of: today).map(\.id) }
        // AppDelegate.undoClosedTab, as in reopenAndUndoBringBackAClosedGroup.
        func commandZ() {
            if store.undoTidy() || store.undoRemoveFavorite() { return }
            store.reopenLastClosed(undo: true)
        }
        func tab(_ name: String, at index: Int) -> UUID {
            store.createTab(url: "https://\(name).example/gone-with-its-tab", in: sid, select: false, parent: today, index: index).id
        }
        let above = tab("above", at: 0), source = tab("source", at: 1), below = tab("below", at: 2)
        guard let slot = store.linkGroupSlot(for: source) else { return expect(false, "set up: a ⌘-click in source groups") }
        let link = store.createTab(url: "https://link.example/gone-with-its-tab", in: sid, select: false, parent: slot.parent,
                                   index: slot.index, referrer: source).id
        guard let group = store.item(source)?.parentID, let before = store.item(group), before.isLinkGroup,
              before.children == [source, link], list() == [above, group, below], store.isExpanded(group) else {
            return expect(false, "set up: Group 1, open, with source and link, between above and below")
        }
        func groupIsBack(_ label: String) {
            expect(store.item(group) == before && list() == [above, group, below] && store.isExpanded(group),
                   "\(label): Group 1 as it was, open, in its place between above and below, with source and link")
            expect(!store.archive.contains { $0.id == source || $0.id == link }, "\(label): no tab of it left in the Archive")
        }
        store.selectTab(source)

        store.archiveTab(link, reason: .manual)
        expect(store.item(group) == nil && list() == [above, source, below],
               "set up: link closes, and Group 1 goes at one tab, source left in its place")
        clock.advance(by: 1)
        expect(store.reopenLastClosed() == .archived(link), "⇧⌘T takes link, closed last")
        groupIsBack("⇧⌘T")

        store.archiveTab(source, reason: .manual)
        expect(store.item(group) == nil && list() == [above, link, below],
               "set up: source closes, and Group 1 goes at one tab, link left in its place")
        clock.advance(by: 1)
        commandZ()
        groupIsBack("⌘Z")

        // The header's ✕ (SpaceListView.closeTabGroup): its record first, then each tab. Group 1 goes at the first one.
        store.keepClosedGroup(group)
        for id in [source, link] { store.archiveTab(id, reason: .manual) }
        clock.advance(by: 1)
        expect(store.reopenLastClosed() == .archived(link), "⇧⌘T after the header's ✕ takes link, closed last")
        groupIsBack("the header's ✕, then ⇧⌘T")

        store.archiveTab(link, reason: .manual)
        store.restoreArchived(link, select: false)
        expect(store.item(group) == nil && list() == [link, above, source, below],
               "the Library brings link back alone, at the top of Today, and source stays loose")
        store.archiveTab(link, reason: .manual)
        expect(store.reopenLastClosed() == .archived(link) && store.item(group) == nil && list() == [link, above, source, below],
               "and the record ended: link, closed loose, comes back alone in its place")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #1067
    /// Arc's ⌥-drag (#1067, Arc 1.175): a new tab of the dragged tab's page goes where it's let go and is the one
    /// open; the dragged tab stays where it was. Into Today between two tabs, into a folder at its top, into the
    /// pinned list (pinned there), and a favorite's copy is a plain tab where it lands.
    @MainActor
    private static func optionDragCopiesTab() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Copies", emoji: "🐑").id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        let one = store.createTab(url: "https://example.com/1", title: "One", in: sid, select: false)
        let two = store.createTab(url: "https://example.com/2", title: "Two", in: sid, select: false)
        let three = store.createTab(url: "https://example.com/3", title: "Three", in: sid)
        let today = space.todayContainerID
        let at = store.children(of: today).map(\.id).firstIndex(of: three.id)! + 1
        guard let copy = store.copyTab(two.id, to: today, index: at) else { return expect(false, "a tab copies (#1067)") }
        let rows = store.children(of: today).map(\.id)
        expect(rows.contains(two.id) && rows.firstIndex(of: copy.id) == at && copy.id != two.id,
               "the copy goes where it was let go, and the dragged tab stays where it was")
        expect(store.item(copy.id)?.tab?.url == "https://example.com/2" && store.selectedTabID == copy.id,
               "it is a new tab of the same page, and the one open, as in Arc")

        let folder = store.createFolder(named: "Folder", in: today)
        guard let inFolder = store.copyTab(one.id, to: folder.id, index: 0) else { return expect(false, "a tab copies into a folder") }
        expect(store.item(folder.id)?.children.first == inFolder.id && store.children(of: today).contains { $0.id == one.id },
               "into a folder at its top, the dragged tab staying in Today")

        guard let pinned = store.copyTab(one.id, to: space.pinnedContainerID, index: 0) else { return expect(false, "a tab copies into pinned") }
        expect(store.isPinned(pinned.id) && !store.isPinned(one.id), "into the pinned list it is pinned, and the original isn't")

        store.addToFavorites(two.id, in: sid)
        guard let fromFavorite = store.copyTab(two.id, to: today, index: 0) else { return expect(false, "a favorite copies") }
        expect(store.children(of: today).first?.id == fromFavorite.id && store.children(of: space.favoritesContainerID).contains { $0.id == two.id },
               "a favorite's copy is a tab where it lands, and the favorite stays")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #600
    /// Arc's Duplicate on a tab's, a favorite's and a split's menu (#600), checked in Arc 1.173.1:
    /// the copy goes right after the original, in the same list (a pinned tab's copy is pinned), and
    /// stays in the background. A favorite's copy is a Today tab where new tabs go, not a favorite. A
    /// split comes back whole: each pane's page in order, its orientation and sizes. Duplicate on one
    /// pane of a split puts a copy of that page below the split, not a pane more inside it. `select`
    /// opens the copy (the folder preview's Duplicate).
    @MainActor
    private static func duplicateFavoritesAndSplits() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Duplicates", emoji: "🐑").id
        guard let space = store.space(sid) else { return expect(false, "the space is made") }
        let mail = store.createTab(url: "https://example.com/mail", title: "Mail", in: sid, select: false)
        let other = store.createTab(url: "https://example.com/other", title: "Other", in: sid, select: false)
        store.addToFavorites(mail.id, in: sid)
        store.addToFavorites(other.id, in: sid)
        let open = store.createTab(url: "https://example.com/open", title: "Open", in: sid)
        guard let copy = store.duplicateTab(mail.id) else { return expect(false, "a favorite duplicates") }
        expect(store.children(of: space.favoritesContainerID).map(\.id) == [mail.id, other.id],
               "a favorite's copy is no favorite (#600)")
        expect(store.children(of: space.todayContainerID).first?.id == copy.id && copy.tab?.url == "https://example.com/mail",
               "it is a Today tab of the same page, where new tabs go, as in Arc")
        expect(store.selectedTabID == open.id, "and it stays in the background")
        expect(store.item(copy.id)?.isUnread == false && store.item(copy.id)?.tab?.timeLastActiveAt == nil,
               "saved read, with no unread dot, and not among ⌃Tab's recent tabs, as Arc saves its copies")

        guard let tabCopy = store.duplicateTab(open.id) else { return expect(false, "a tab duplicates") }
        let today = store.children(of: space.todayContainerID).map(\.id)
        expect(today.firstIndex(of: tabCopy.id) == today.firstIndex(of: open.id).map { $0 + 1 } && store.selectedTabID == open.id,
               "a Today tab's copy is right after it, and the open tab stays open")
        expect(store.item(tabCopy.id)?.isUnread == false, "with no unread dot")
        let pinned = store.createTab(url: "https://example.com/pinned", in: sid, pinned: true, select: false)
        guard let pinnedCopy = store.duplicateTab(pinned.id) else { return expect(false, "a pinned tab duplicates") }
        expect(store.children(of: space.pinnedContainerID).map(\.id).suffix(2) == [pinned.id, pinnedCopy.id] && store.isPinned(pinnedCopy.id),
               "a pinned tab's copy is pinned, right after it")
        guard let opened = store.duplicateTab(open.id, select: true) else { return expect(false, "Duplicate Tab duplicates") }
        expect(store.selectedTabID == opened.id, "select opens the copy (the folder preview's Duplicate)")

        let left = store.createTab(url: "https://example.com/left", title: "Left", in: sid)
        let right = store.createTab(url: "https://example.com/right", title: "Right", in: sid)
        guard let split = store.createSplit(with: [left.id, right.id]) else { return expect(false, "the split is made") }
        store.flipSplitOrientation(split.id)
        store.setSplitWidthFactors(split.id, [left.id: 0.7, right.id: 0.3])
        store.selectTab(right.id)
        guard let twin = store.duplicateSplit(split.id), let twinData = twin.split else { return expect(false, "a split duplicates (#600)") }
        let rows = store.children(of: space.todayContainerID).map(\.id)
        expect(rows.firstIndex(of: twin.id) == rows.firstIndex(of: split.id).map { $0 + 1 }, "the split's copy goes right after it")
        let panes = twin.children.compactMap { store.item($0)?.tab?.url }
        expect(panes == ["https://example.com/left", "https://example.com/right"] && Set(twin.children).isDisjoint(with: [left.id, right.id]),
               "with a new tab for each pane's page, in order")
        expect(twinData.orientation == .vertical && twinData.widthFactors[twin.children[0]] == 0.7 && twinData.widthFactors[twin.children[1]] == 0.3,
               "the split's orientation and sizes come along")
        expect(store.selectedTabID == right.id && store.item(split.id)?.children == [left.id, right.id],
               "the original split stays open with its panes")
        expect(twin.children.allSatisfy { store.item($0)?.isUnread == false && store.item($0)?.tab?.timeLastActiveAt == nil },
               "its panes are saved read too")

        guard let paneCopy = store.duplicateTab(left.id) else { return expect(false, "a pane duplicates") }
        let after = store.children(of: space.todayContainerID).map(\.id)
        expect(store.item(split.id)?.children == [left.id, right.id] && store.splitContaining(paneCopy.id) == nil
               && after.firstIndex(of: paneCopy.id) == after.firstIndex(of: split.id).map { $0 + 1 },
               "Duplicate on a split's pane leaves the split as it was and puts the page's copy right below it")

        let pinnedLeft = store.createTab(url: "https://example.com/pl", in: sid, pinned: true, select: false)
        let pinnedRight = store.createTab(url: "https://example.com/pr", in: sid, pinned: true, select: false)
        guard let pinnedSplit = store.createSplit(with: [pinnedLeft.id, pinnedRight.id], inPlace: true),
              let pinnedTwin = store.duplicateSplit(pinnedSplit.id) else { return expect(false, "a pinned split duplicates") }
        expect(store.children(of: space.pinnedContainerID).map(\.id).suffix(2) == [pinnedSplit.id, pinnedTwin.id]
               && pinnedTwin.children.allSatisfy(store.isPinned), "a pinned split's copy is pinned, right after it")

        store.addToFavorites(pinnedSplit.id, in: sid)
        guard store.isFavorite(pinnedSplit.id), let favoriteTwin = store.duplicateSplit(pinnedSplit.id) else { return expect(false, "a favorite split duplicates") }
        expect(store.children(of: space.todayContainerID).first?.id == favoriteTwin.id && !store.isFavorite(favoriteTwin.id),
               "a favorite split's copy is a Today split, as a favorite tab's is")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #2 #4
    /// ⌘N (#2): a new window opens on the space in use, every window lists the same tabs, and
    /// each window shows a space of its own. A tab open in two windows stays selected in both (#4).
    @MainActor
    private static func windowsShareTheSidebar() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.createSpace(title: "Windows Home", emoji: "🏠").id
        let work = store.createSpace(title: "Windows Work", emoji: "💼", focus: false).id
        let first = store.activeWindowID
        let tab = store.createTab(url: "https://example.com/both-windows", in: home, window: first)
        let second = store.addWindow(spaceID: store.focusedSpaceID(window: first), frame: nil).id
        expect(store.focusedSpaceID(window: second) == home, "a new window opens on the space in use")
        let made = store.createTab(url: "https://example.com/second-window", window: second)
        let today = store.space(home)!.todayContainerID
        expect(store.spaceID(ofItem: made.id) == home && store.tabs(under: today).map(\.id).contains(made.id),
               "a tab opened in the new window is in the space's Today, which the first window shows too")
        store.selectTab(tab.id, window: second)
        expect(store.selectedTabID(in: home, window: second) == tab.id && store.selectedTabID(in: home, window: first) == tab.id,
               "a tab opened in the second window stays selected in the first (#4)")
        store.focusSpace(work, window: second)
        expect(store.focusedSpaceID(window: second) == work && store.focusedSpaceID(window: first) == home
               && store.selectedTabID(in: home, window: first) == tab.id, "each window shows a space of its own")
        store.removeWindow(second)
        expect(store.item(tab.id) != nil && store.item(made.id) != nil, "closing a window keeps the tabs")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #614
    /// Clear Today, auto-archive, deleting a space and Archive Tabs Above/Below archived tab by tab, each
    /// with a full touch() (the document copied, empty groups pruned, a save): quadratic at 5,000 tabs.
    /// A batch is one change, with the archive in the order one-by-one archiving gave.
    @MainActor
    private static func clearTodayArchivesInOnePass() {
        let store = SidebarStore(clock: ManualScheduler())
        let sid = store.focusedSpaceID
        let ids = (0..<50).map { store.createTab(url: "https://example.com/batch/\($0)", select: false).id }
        let shown = store.createTab(url: "https://example.com/shown").id
        let before = store.revision
        store.clearToday(sid, playing: [])
        expect(store.revision == before + 1, "Clear Today on 50 tabs is one change to the sidebar (#614), was \(store.revision - before)")
        // (The store may have loaded tabs an earlier test saved; they're archived too.)
        expect(Set(store.archive.map(\.id)).isSuperset(of: ids) && ids.allSatisfy { store.item($0) == nil } && store.item(shown) != nil,
               "the 50 tabs are archived, the one on screen stays")
        // The order sequential archiving gave: each went in at the top.
        let sequential = SidebarStore(clock: ManualScheduler())
        let again = (0..<3).map { sequential.createTab(url: "https://example.com/one/\($0)", select: false).id }
        for id in again { sequential.archiveTab(id, reason: .manual) }
        let batch = SidebarStore(clock: ManualScheduler())
        let lot = (0..<3).map { batch.createTab(url: "https://example.com/lot/\($0)", select: false).id }
        batch.archiveTabs(lot, reason: .manual)
        let one = sequential.archive.prefix(3).map { again.firstIndex(of: $0.id) ?? -1 }
        let many = batch.archive.prefix(3).map { lot.firstIndex(of: $0.id) ?? -1 }
        expect(one == many && one == [2, 1, 0], "a batch archives in the order one-by-one archiving did (\(one) vs \(many))")
    }

    // promise: #1199
    /// Two users of one Mac through OneDrive (Discord #help, 4 Dec): the first pinned two tabs and turned on a setting,
    /// and wrote a bundle at every change, more than SyncHistory.limit; the second, whose folder hadn't brought any of
    /// it yet, wrote from the bundle both had before. That bundle had no base on the first Mac any more and replaced its
    /// sidebar and settings whole. Now the bundle both Macs had outlasts the limit, so the merge keeps both Macs'
    /// changes and a tab closed on the second goes on the first too (`exchanged`). With no bundle in common (the second
    /// never wrote between), nothing here is lost: the two are put together and nothing is deleted.
    @MainActor
    private static func syncKeepsChangesHereWhenTheOtherMacWroteFromAnOlderBundle(exchanged: Bool) {
        let what = "older bundle (\(exchanged ? "after an exchange" : "no bundle in common"))"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        let delayed = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder); try? FileManager.default.removeItem(at: delayed) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA)
        let shared = a.createTab(url: "https://example.com/shared", title: "Shared")
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "MacBook Pro", deviceID: "user-1")
        expect(syncA.enable(folder: folder) == .synced, "\(what): the first user writes its bundle")
        let b = SidebarStore(clock: clockB)
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook Pro", deviceID: "user-2")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "\(what): the second user finds the bundle") }
        syncB.useRemote()
        if exchanged {
            clockB.advance(by: 10)
            let fromB = b.createTab(url: "https://example.com/from-b", title: "From B")
            syncB.poll()
            clockA.advance(by: 10)
            syncA.poll()
            expect(a.item(fromB.id) != nil, "\(what): the second user's tab reaches the first")
        }
        // What the second user's folder holds from here on: OneDrive brings it nothing for hours.
        let bundle = folder.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
        try? FileManager.default.copyItem(at: bundle, to: delayed)

        clockA.advance(by: 20)
        let pins = [a.createTab(url: "https://example.com/pin-1", title: "Pin 1", pinned: true),
                    a.createTab(url: "https://example.com/pin-2", title: "Pin 2", pinned: true)]
        a.settings.fadeUnloadedPinnedTabs = true
        syncA.poll()
        var busy: [UUID] = []
        for i in 0..<(SyncHistory.limit + 4) {
            clockA.advance(by: 30)
            busy.append(a.createTab(url: "https://example.com/busy-\(i)", title: "Busy \(i)").id)
            syncA.poll()
        }

        try? FileManager.default.removeItem(at: bundle)
        try? FileManager.default.copyItem(at: delayed, to: bundle)
        clockB.advance(by: 3600)
        b.archiveTab(shared.id, reason: .manual)
        syncB.poll()
        clockA.advance(by: 3600)
        syncA.poll()
        expect(pins.allSatisfy { a.item($0.id) != nil }, "\(what): the first user's new pinned tabs stay")
        expect(a.settings.fadeUnloadedPinnedTabs, "\(what): and the setting it turned on stays on")
        expect(busy.allSatisfy { a.item($0) != nil }, "\(what): and every tab opened there since")
        if exchanged { expect(a.item(shared.id) == nil, "\(what): the tab the second user closed goes on the first too") }
        expect(a.integrityProblems().isEmpty, "\(what): the first user's sidebar is sound: \(a.integrityProblems())")
        clockB.advance(by: 60)
        syncB.poll()
        expect(pins.allSatisfy { b.item($0.id) != nil } && b.settings.fadeUnloadedPinnedTabs,
               "\(what): the pins and the setting reach the second user with the next bundle")
        syncA.disable()
        syncB.disable()
    }

    /// Two macOS users on one MacBook, each with its own Cra and the same folder synced by OneDrive (Discord #help,
    /// 30 Nov): the hardware alone named both, so each took the other's bundle for its own and wrote over it. Now the
    /// second user is asked about the first's bundle and the two keep each other's changes. A bundle an older Cra wrote
    /// here, under the hardware alone, stays this Mac's own after the update; the other user's is applied.
    @MainActor
    private static func twoUsersOfOneMacSync() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let hw = "6B29FC40-CA47-1067-B31D-00DD010662DA"
        let clockW = ManualScheduler(), clockP = ManualScheduler(now: clockW.now)
        let work = SidebarStore(clock: clockW), personal = SidebarStore(clock: clockP)
        _ = work.createSpace(title: "Work Space", emoji: "💼")
        let syncW = SettingsSyncService(store: work, clock: clockW, device: "MacBook Pro", hardware: (hw, 501))
        let syncP = SettingsSyncService(store: personal, clock: clockP, device: "MacBook Pro", hardware: (hw, 502))
        expect(syncW.deviceID != syncP.deviceID, "two users of one Mac are two devices in the folder")
        expect(syncW.enable(folder: folder) == .synced, "the first user writes its bundle")
        guard case .bundleFound = syncP.enable(folder: folder) else {
            return expect(false, "the second user of the same Mac is asked about the first's bundle, not handed it as its own")
        }
        syncP.useRemote()
        expect(personal.orderedSpaces.map(\.title).contains("Work Space"), "and takes its sidebar")
        clockW.advance(by: 10); clockP.advance(by: 10)
        _ = personal.createSpace(title: "Personal Later", emoji: "🏠", focus: false)
        syncP.poll()
        syncW.poll()
        expect(work.orderedSpaces.map(\.title).contains("Personal Later"), "a space made by the second user reaches the first")
        clockW.advance(by: 10); clockP.advance(by: 10)
        _ = work.createSpace(title: "Work Later", emoji: "🕐", focus: false)
        syncW.poll()
        syncP.poll()
        expect(personal.orderedSpaces.map(\.title).contains("Work Later"), "and one made by the first reaches the second")
        syncW.disable()
        syncP.disable()

        // After the update: a Mac's last bundle in the folder names the hardware alone.
        let upgraded = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: upgraded, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: upgraded) }
        let mac = SidebarStore(clock: clockW)
        let older = SettingsSyncService(store: mac, clock: clockW, device: "MacBook Pro",
                                        deviceID: SettingsSyncService.deviceID(seed: SettingsSync.legacyDeviceSeed(hardwareUUID: hw)))
        expect(older.enable(folder: upgraded) == .synced, "an older Cra wrote its bundle under the hardware alone")
        older.flushSaves()
        clockW.advance(by: 10)
        let updated = SettingsSyncService(store: mac, clock: clockW, device: "MacBook Pro", hardware: (hw, 501))
        let known = updated.otherDevices
        let revision = mac.revision
        updated.poll()
        expect(updated.isEnabled && updated.otherDevices == known && mac.revision == revision,
               "the updated Cra knows its own last bundle and doesn't apply it")
        older.disable()
        updated.disable()
    }

    /// Two Macs on one sync folder: the second takes the first's sidebar, a change on either reaches
    /// the other on its next look, a Mac never applies its own write, a half-synced bundle waits.
    @MainActor
    private static func settingsSync() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = AppComposition(clock: clockA).store
        _ = a.createSpace(title: "Studio Space", emoji: "🎛️")
        a.settings.searchEngine = .kagi
        a.settings.setDownloadLocation(DownloadLocation(folder: "/Volumes/Studio"), profileID: nil)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle at once")
        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        expect(FileManager.default.fileExists(atPath: bundle.appendingPathComponent(SettingsSync.manifestName).path)
               && FileManager.default.fileExists(atPath: bundle.appendingPathComponent(SettingsSync.sidebarName).path),
               "the bundle sits in a Cra folder inside the chosen one")
        expect(syncA.isEnabled && syncA.lastSync == clockA.now, "sync is on and dated by the app's clock")
        let relaunched = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(relaunched.folder?.standardizedFileURL == bundle.standardizedFileURL,
               "after a relaunch the bundle still goes to the Cra folder, never over the chosen folder's own files")
        try? FileManager.default.removeItem(at: bundle)
        syncA.poll()
        expect(FileManager.default.fileExists(atPath: bundle.appendingPathComponent(SettingsSync.manifestName).path),
               "a Cra folder deleted from the provider is written again on the next look")

        // The second Mac starts with no sidebar of its own. Both stores share this process's data folder, and the first
        // one's save lands 0.4 s after its change: on a slow CI runner that was before this store read the folder.
        a.flushSaves()
        try? FileManager.default.removeItem(at: AppPaths.file("sidebar.json"))
        let b = SidebarStore(clock: clockB)
        b.settings.setDownloadLocation(DownloadLocation(askWhereToSave: true), profileID: nil)
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        var reloads = 0
        syncB.keybindingsChanged = { reloads += 1 }
        guard case .bundleFound(let found) = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked about the bundle it finds") }
        expect(found.device == "Studio" && found.spaces == a.orderedSpaces.count, "the question names the other Mac and its spaces")
        expect(!syncB.isEnabled && !b.orderedSpaces.map(\.title).contains("Studio Space"), "nothing is applied before the answer")
        syncB.useRemote()
        expect(b.orderedSpaces.map(\.title) == a.orderedSpaces.map(\.title), "Use That Sidebar: the second Mac shows the first's spaces")
        expect(b.settings.searchEngine == .kagi, "and its settings")
        expect(b.settings.downloadLocation(profileID: nil).askWhereToSave, "but keeps its own download folder")
        expect(reloads == 1 && syncB.otherDevices == ["Studio"], "shortcuts are read again and the other Mac is listed")
        expect(b.integrityProblems().isEmpty, "the applied sidebar is sound")

        let own = SettingsSyncService(store: b, clock: clockB).deviceID
        expect(own.count == 32 && own == SettingsSyncService(store: a, clock: clockA).deviceID
               && own != SettingsSyncService.deviceID(seed: SettingsSync.legacyDeviceSeed(hardwareUUID: "6B29FC40-CA47-1067-B31D-00DD010662DA")),
               "a Mac is known in the folder by a hash of its hardware and user, the same each launch")
        // Migration Assistant gives the new Mac the old one's name: the two still sync.
        let twin = SidebarStore(clock: ManualScheduler(now: clockA.now))
        let syncTwin = SettingsSyncService(store: twin, clock: clockA, device: "Studio", deviceID: "studio-new")
        guard case .bundleFound = syncTwin.enable(folder: folder) else { return expect(false, "a Mac with the same name as the writer is asked about its bundle") }
        syncTwin.useRemote()
        expect(twin.orderedSpaces.map(\.title) == a.orderedSpaces.map(\.title), "and takes its sidebar")
        syncTwin.disable()

        // A change on the first Mac reaches the second on its next look.
        clockA.advance(by: 10)
        _ = a.createSpace(title: "Studio Later", emoji: "🕐", focus: false)
        syncA.poll()
        syncB.poll()
        expect(b.orderedSpaces.map(\.title).contains("Studio Later"), "a space made on the first Mac shows on the second")
        let manifestURL = bundle.appendingPathComponent(SettingsSync.manifestName)
        let before = try? Data(contentsOf: manifestURL)
        syncB.poll()
        expect((try? Data(contentsOf: manifestURL)) == before, "a look that finds nothing new writes nothing")

        // And back: the second Mac's setting reaches the first, which never applies its own write.
        clockB.advance(by: 20)
        b.settings.httpsOnly = true
        syncB.poll()
        syncA.poll()
        expect(a.settings.httpsOnly, "a setting changed on the second Mac reaches the first")
        expect(a.settings.downloadLocation(profileID: nil).folder == "/Volumes/Studio", "the first keeps its own download folder")
        expect(a.orderedSpaces.map(\.title).contains("Studio Later"), "its spaces are the same, so nothing was lost")
        expect(syncA.otherDevices == ["MacBook"], "the first Mac now lists the second")
        let spacesA = a.orderedSpaces.map(\.title)
        syncA.poll()
        expect(a.orderedSpaces.map(\.title) == spacesA && (try? Data(contentsOf: manifestURL)) != before, "the first Mac leaves its own bundle alone")

        // A manifest that names files not yet downloaded waits.
        clockA.advance(by: 30)
        let stale = SyncManifest(device: "Mini", deviceID: "mini", writtenAt: clockA.now, files: [SettingsSync.sidebarName: "not-there"])
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(stale).write(to: manifestURL)
        syncB.poll()
        expect(!syncB.otherDevices.contains("Mini"), "a bundle whose files have not all arrived is not applied")

        syncB.disable()
        expect(syncB.folder == nil && !syncB.isEnabled && b.settings.httpsOnly, "Stop Syncing keeps what is on the Mac")

        // replace(document:) repairs like a launch: a space on a profile the other Mac deleted goes to Default.
        var doc = a.document
        doc.profiles = nil
        let gone = UUID()
        doc.spaces[0].profileID = gone
        var replacedTold = 0
        let replacedObserver = NotificationCenter.default.addObserver(forName: SidebarStore.documentReplaced, object: b, queue: nil) { _ in replacedTold += 1 }
        b.replace(document: doc)
        NotificationCenter.default.removeObserver(replacedObserver)
        expect(b.orderedSpaces[0].profileID == nil && b.integrityProblems().isEmpty, "a space on a missing profile falls back to Default")
        expect(replacedTold == 1, "a replaced document is told once, for the pages to put their own addresses back")
    
        // Stopped before the tests below: every service here saves the one sync.json, and this
        // one's debounced save must not land in the middle of theirs.
        syncA.disable()
        iCloudSync(first: a, firstClock: clockA)
        syncGoesOnWithoutAsking()
        syncWritesSoonAfterAChange()
        syncWaitsForTheFolderOffTheMainThread()
        syncLooksWithoutEncodingWhatDidNotChange()
        syncLooksUnderOneClaim()
        syncPutsAMixedBundleRight()
        syncPutsAFileThatNeverArrivesRight()
        syncLeavesAMixToItsWriterOnANewMac()
        syncKeepsAClosedTabClosed()
        syncKeepsAClosedTabClosedAfterTwoWritesThere()
        syncKeepsASettingChangedBeforeTheOtherMacWrote()
        syncCarriesOutPinsFromThePhone()
    }

    /// Tests that run in processes of their own, at the same time as the rest (scripts/test-store.sh): each takes
    /// seconds of sync looks on a manual clock that runs for hours, and one after another they were most of this suite.
    /// Each makes its own stores and folder.
    @MainActor
    private static var apart: [(name: String, run: @MainActor () -> Void)] {
        [("syncKeepsATabSeenOnTheOtherMac", syncKeepsATabSeenOnTheOtherMac),
         ("syncKeepsATabSeenHereThatTheOtherMacArchivedFirst", syncKeepsATabSeenHereThatTheOtherMacArchivedFirst),
         ("syncEasels", syncEasels)]
    }

    /// A tab closed on one Mac came back (reported by a user, 13 Nov 2026). The other Mac still
    /// had it and wrote its own bundle (a page there changed its title) from the bundle before
    /// the close, and the first Mac took that whole sidebar. A bundle now says which bundle it was
    /// written from, and a Mac that has that one merges the two: what changed on either Mac
    /// since then is kept, and a tab closed on either stays closed.
    @MainActor
    private static func syncKeepsAClosedTabClosed() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-closed-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let doomed = a.createTab(url: "https://example.com/doomed", title: "Doomed")
        let kept = a.createTab(url: "https://example.com/kept", title: "Kept")
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()
        expect(b.item(doomed.id) != nil && b.item(kept.id) != nil, "both Macs have both tabs")

        // The first Mac closes a tab and writes. The provider is slow: the second Mac still sees the
        // bundle before the close when a page there changes its title and a tab opens, and it writes.
        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        let names = [SettingsSync.manifestName] + SettingsSync.fileNames
        let before = Dictionary(uniqueKeysWithValues: names.map { ($0, try? Data(contentsOf: bundle.appendingPathComponent($0))) })
        clockA.advance(by: 10); clockB.advance(by: 10)
        a.archiveTab(doomed.id, reason: .manual)
        syncA.poll()
        for name in names { try? before[name]??.write(to: bundle.appendingPathComponent(name)) }
        clockB.advance(by: 5)
        b.updateTab(kept.id, title: "Kept, renamed")
        let opened = b.createTab(url: "https://example.com/opened-on-macbook", title: "Opened")
        syncB.poll()
        expect(b.item(doomed.id) != nil, "the second Mac has not seen the close yet")

        // The second Mac's bundle is what the provider keeps. The first Mac merges it with its close.
        clockA.advance(by: 10)
        syncA.poll()
        expect(a.item(doomed.id) == nil, "a tab closed on the first Mac stays closed when the second wrote before it saw the close")
        expect(a.item(kept.id)?.displayTitle == "Kept, renamed", "the title changed on the second Mac reaches the first")
        expect(a.item(opened.id) != nil, "and so does the tab opened there")
        expect(a.integrityProblems().isEmpty, "the merged sidebar is sound")

        // And the second Mac takes the merge: the closed tab goes there too.
        clockB.advance(by: 10)
        syncB.poll()
        expect(b.item(doomed.id) == nil, "the close reaches the second Mac")
        expect(b.item(kept.id)?.displayTitle == "Kept, renamed" && b.item(opened.id) != nil, "and its own changes stay")
        expect(b.integrityProblems().isEmpty, "its sidebar is sound")
        syncA.disable(); syncB.disable()
    }

    /// The same close, but the second Mac wrote twice before the first looked (it writes on each
    /// look that finds a change, and iCloud hands over only the later bundle). That bundle was
    /// written from the second Mac's own earlier one, which never reached the first Mac; it also
    /// names the bundle before that, which the first Mac has, and the merge is against that one.
    @MainActor
    private static func syncKeepsAClosedTabClosedAfterTwoWritesThere() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-twice-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let doomed = a.createTab(url: "https://example.com/doomed", title: "Doomed")
        let kept = a.createTab(url: "https://example.com/kept", title: "Kept")
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()

        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        let names = [SettingsSync.manifestName] + SettingsSync.fileNames
        let before = Dictionary(uniqueKeysWithValues: names.map { ($0, try? Data(contentsOf: bundle.appendingPathComponent($0))) })
        clockA.advance(by: 10); clockB.advance(by: 10)
        a.archiveTab(doomed.id, reason: .manual)
        syncA.poll()
        for name in names { try? before[name]??.write(to: bundle.appendingPathComponent(name)) }
        clockB.advance(by: 5)
        b.updateTab(kept.id, title: "Kept, renamed")
        syncB.poll()
        clockB.advance(by: 30)
        let opened = b.createTab(url: "https://example.com/opened-on-macbook", title: "Opened")
        syncB.poll()
        expect(b.item(doomed.id) != nil, "the second Mac has not seen the close yet")

        clockA.advance(by: 60)
        syncA.poll()
        expect(a.item(doomed.id) == nil, "a tab closed on the first Mac stays closed when the second wrote twice before it looked")
        expect(a.item(kept.id)?.displayTitle == "Kept, renamed" && a.item(opened.id) != nil, "both of the second Mac's writes reach the first")
        expect(a.integrityProblems().isEmpty, "the merged sidebar is sound")
        clockB.advance(by: 60)
        syncB.poll()
        expect(b.item(doomed.id) == nil && b.item(opened.id) != nil, "the close reaches the second Mac and its tab stays")
        syncA.disable(); syncB.disable()
    }

    /// A setting changed on one Mac was lost when the other Mac, before iCloud brought it the change, wrote its bundle
    /// for a change of its own: the bundle's settings replaced this Mac's whole, while its sidebar was merged (X, Chris
    /// Coyier, 25 Nov 2026: "Archive tabs after" Never on one Mac, 12 hours on the other). Settings are merged field by
    /// field against the bundle both Macs had, as the sidebar is.
    @MainActor
    private static func syncKeepsASettingChangedBeforeTheOtherMacWrote() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-settings-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        a.settings.autoArchiveEnabled = true
        a.settings.autoArchive = .twelveHours
        a.settings.warnBeforeQuitting = false
        let tab = a.createTab(url: "https://example.com/kept", title: "Kept")
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()
        expect(b.settings.autoArchive(profileID: nil) == .after(.twelveHours), "both Macs start on 12 hours")

        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        let names = [SettingsSync.manifestName] + SettingsSync.fileNames
        let before = Dictionary(uniqueKeysWithValues: names.map { ($0, try? Data(contentsOf: bundle.appendingPathComponent($0))) })
        // The first Mac turns auto-archive off and writes; iCloud hasn't brought it to the second Mac yet.
        clockA.advance(by: 10); clockB.advance(by: 10)
        a.settings.setAutoArchive(.never, profileID: nil, otherProfiles: [])
        syncA.poll()
        for name in names { try? before[name]??.write(to: bundle.appendingPathComponent(name)) }
        // Meanwhile the second Mac renames a tab and changes a setting of its own, and writes.
        clockB.advance(by: 5)
        b.updateTab(tab.id, title: "Kept, renamed")
        b.settings.warnBeforeQuitting = true
        syncB.poll()

        clockA.advance(by: 60)
        syncA.poll()
        expect(a.settings.autoArchive(profileID: nil) == .never, "the first Mac keeps Never when the second Mac's bundle arrives")
        expect(a.settings.warnBeforeQuitting, "and takes the setting the second Mac changed")
        expect(a.item(tab.id)?.displayTitle == "Kept, renamed", "and its sidebar change")
        clockB.advance(by: 60)
        syncB.poll()
        expect(b.settings.autoArchive(profileID: nil) == .never, "Never reaches the second Mac")
        expect(b.settings.warnBeforeQuitting, "which keeps its own change")
        syncA.disable(); syncB.disable()
    }

    /// A tab looked at on one Mac is in use: the other Mac's archive pass doesn't take it, also when that pass ran before
    /// the other Mac's bundle arrived (at launch, after waking, iCloud still downloading). Its sidebar knew only the older
    /// look, archived the tab, and the close went back to the first Mac, where it was gone and in neither Archive there.
    @MainActor
    private static func syncKeepsATabSeenOnTheOtherMac() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-seen-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        a.settings.autoArchiveEnabled = true
        a.settings.autoArchive = .twelveHours
        let shown = a.createTab(url: "https://example.com/shown", title: "Shown", select: true)
        let seenAfterLook = a.createTab(url: "https://example.com/seen-after-look", title: "Seen, B looks first", select: false)
        let seenBeforeLook = a.createTab(url: "https://example.com/seen-before-look", title: "Seen, B archives first", select: false)
        let idle = a.createTab(url: "https://example.com/idle", title: "Idle on both", select: false)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()
        b.selectTab(shown.id)

        // Eleven hours on, both tabs are looked at on the first Mac, which writes.
        clockA.advance(by: 11 * 3600); clockB.advance(by: 11 * 3600)
        a.selectTab(seenAfterLook.id)
        a.selectTab(seenBeforeLook.id)
        a.selectTab(shown.id)
        syncA.poll()

        // Two hours later on the second Mac: one pass after its look, as every 30 minutes.
        clockA.advance(by: 2 * 3600); clockB.advance(by: 2 * 3600)
        syncB.poll()
        b.runAutoArchive()
        expect(b.item(seenAfterLook.id) != nil, "a pass after the look keeps a tab looked at on the other Mac")
        expect(b.item(idle.id) == nil, "a tab idle on both Macs is archived")

        // The race: a pass before the look, as at launch or waking, then the look and the other Mac's.
        a.selectTab(seenBeforeLook.id)
        a.selectTab(shown.id)
        syncA.poll()
        clockA.advance(by: 13 * 3600 - 60); clockB.advance(by: 13 * 3600 - 60)
        a.selectTab(seenAfterLook.id); a.selectTab(shown.id)
        syncA.poll()
        clockB.advance(by: 60)
        b.runAutoArchive()
        syncB.poll()
        clockA.advance(by: 60)
        syncA.poll()
        expect(b.item(seenAfterLook.id) != nil, "the second Mac's early pass is undone for a tab the other Mac had looked at")
        expect(!b.archive.contains { $0.id == seenAfterLook.id }, "and it leaves the second Mac's Archive")
        expect(a.item(seenAfterLook.id) != nil, "the first Mac keeps the tab it looked at")
        expect(a.item(seenBeforeLook.id) == nil && b.item(seenBeforeLook.id) == nil, "a tab idle past the limit on both is archived")
        syncA.disable(); syncB.disable()
    }

    /// The other way round: the second Mac's pass took the tab and its bundle went up before iCloud brought it the first
    /// Mac's look. The bundle lists its auto-archives, and the first Mac, which had looked at the tab, keeps it; the second
    /// Mac then gets it back, out of its Archive.
    @MainActor
    private static func syncKeepsATabSeenHereThatTheOtherMacArchivedFirst() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-seen-here-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        a.settings.autoArchiveEnabled = true
        a.settings.autoArchive = .twelveHours
        let shown = a.createTab(url: "https://example.com/shown-here", title: "Shown", select: true)
        let seen = a.createTab(url: "https://example.com/seen-here", title: "Seen here", select: false)
        let manual = a.createTab(url: "https://example.com/closed-there", title: "Closed there", select: false)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()
        b.selectTab(shown.id)

        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        let names = [SettingsSync.manifestName] + SettingsSync.fileNames
        let before = Dictionary(uniqueKeysWithValues: names.map { ($0, try? Data(contentsOf: bundle.appendingPathComponent($0))) })
        // Thirteen hours on, the first Mac looks at the tab and writes; iCloud hasn't brought that to the second Mac.
        clockA.advance(by: 13 * 3600); clockB.advance(by: 13 * 3600)
        a.selectTab(seen.id); a.selectTab(manual.id); a.selectTab(shown.id)
        syncA.poll()
        for name in names { try? before[name]??.write(to: bundle.appendingPathComponent(name)) }
        // Someone closes the other tab there by hand, the second Mac's pass takes this one, and it writes.
        clockB.advance(by: 60)
        b.archiveTab(manual.id, reason: .manual)
        b.runAutoArchive()
        syncB.poll()
        expect(b.item(seen.id) == nil, "the second Mac archived it, knowing only the older look")

        clockA.advance(by: 120)
        syncA.poll()
        expect(a.item(seen.id) != nil, "the first Mac keeps the tab it looked at")
        expect(a.item(manual.id) == nil, "a tab closed by hand on the other Mac still closes")
        clockB.advance(by: 120)
        syncB.poll()
        expect(b.item(seen.id) != nil, "the tab comes back on the second Mac")
        expect(!b.archive.contains { $0.id == seen.id }, "and leaves its Archive")
        syncA.disable(); syncB.disable()
    }

    /// iCloud is the same bundle in the app's container, with two differences a test folder can
    /// stand in for (CRA_SYNC_ICLOUD_DIR): the bundle goes to `Documents/Cra`, and a file iCloud
    /// has not downloaded is a placeholder, which Cra waits for instead of writing over it.
    @MainActor
    private static func iCloudSync(first a: SidebarStore, firstClock clockA: ManualScheduler) {
        let container = FileManager.default.temporaryDirectory.appendingPathComponent("cra-icloud-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: container) }
        setenv("CRA_SYNC_ICLOUD_DIR", container.path, 1)
        defer { unsetenv("CRA_SYNC_ICLOUD_DIR") }

        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.iCloudAvailable, "with a container the iCloud switch is offered")
        expect(syncA.enableICloud() == .synced && syncA.location == .iCloud, "the first Mac turns iCloud on and writes its bundle")
        let bundle = container.appendingPathComponent("Documents/Cra", isDirectory: true)
        expect(FileManager.default.fileExists(atPath: bundle.appendingPathComponent(SettingsSync.manifestName).path),
               "the bundle sits in Documents/Cra of the container, where iCloud Drive shows it")

        // iCloud delivered the manifest but not yet the sidebar: a placeholder stands in for it.
        let sidebar = bundle.appendingPathComponent(SettingsSync.sidebarName)
        let placeholder = bundle.appendingPathComponent(SettingsSync.placeholderName(for: SettingsSync.sidebarName))
        try? FileManager.default.moveItem(at: sidebar, to: placeholder)
        let clockB = ManualScheduler(now: clockA.now)
        let b = SidebarStore(clock: clockB)
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        expect(syncB.enableICloud() == .downloading && syncB.awaitingDownload && !syncB.isEnabled,
               "the second Mac waits for the download instead of writing its own sidebar over it")
        expect(FileManager.default.fileExists(atPath: placeholder.path), "nothing in the bundle was touched while waiting")
        syncB.poll()
        expect(syncB.awaitingDownload && syncB.pendingChoice == nil, "a look while the file is still a placeholder keeps waiting")
        // The download finished.
        try? FileManager.default.moveItem(at: placeholder, to: sidebar)
        syncB.poll()
        expect(!syncB.awaitingDownload && syncB.pendingChoice?.device == "Studio", "once the bundle is whole the user is asked which sidebar to keep")
        syncB.useRemote()
        expect(b.orderedSpaces.map(\.title) == a.orderedSpaces.map(\.title) && syncB.isEnabled, "Use That Sidebar: the second Mac takes the first's spaces")

        // Since macOS 14 a file iCloud has not downloaded keeps its name (a dataless file), and
        // reading it waits for the download on the main thread: Cra asks for it and looks again.
        let clockC = ManualScheduler(now: clockA.now)
        let syncC = SettingsSyncService(store: SidebarStore(clock: clockC), clock: clockC, device: "Mini", deviceID: "mini")
        var downloaded = false
        syncC.downloadStatus = { url in url.lastPathComponent == SettingsSync.sidebarName && !downloaded ? .notDownloaded : nil }
        expect(syncC.enableICloud() == .downloading && syncC.awaitingDownload, "a file iCloud has not downloaded yet is waited for, not read")
        downloaded = true
        syncC.poll()
        expect(syncC.pendingChoice?.device == "Studio", "once it is current the question comes")
        syncC.disable()

        // The three share one data folder: the first Mac's save still waiting out its delay (0.4 s, real time) would land
        // after the second's Stop Syncing and bring its location back (once on a loaded CI runner).
        syncA.flushSaves()
        syncB.disable()
        let fresh = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        expect(fresh.location == nil, "Stop Syncing is remembered across a relaunch")
        syncA.disable()
    }

    // promise: #598
    // promise: #957
    /// Another process holding the sync folder (iCloud's file provider while it syncs, a write in progress) never
    /// holds the main thread: the look waits for the folder off it, then looks. On 0.1.59 a coordinated read on the
    /// main thread waited instead, three launch hangs of up to 7.8 s (#957).
    @MainActor
    private static func syncWaitsForTheFolderOffTheMainThread() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-wait-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clock = ManualScheduler()
        let a = SidebarStore(clock: clock)
        let sync = SettingsSyncService(store: a, clock: clock, device: "Studio", deviceID: "studio")
        expect(sync.enable(folder: folder) == .synced, "sync is on, with this Mac's bundle written")
        sync.waitsForFolderOffMain = true  // as the app does (LiveScheduler)
        let manifest = folder.appendingPathComponent(SettingsSync.folderName).appendingPathComponent(SettingsSync.manifestName)
        // The manifest gone: the look writes the bundle again, so it can be seen to have run.
        try? FileManager.default.removeItem(at: manifest)
        // Another writer's claim on the manifest, held for 1.5 s.
        let claimed = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: manifest, options: [], error: nil) { _ in
                claimed.signal()
                Thread.sleep(forTimeInterval: 1.5)
            }
        }
        claimed.wait()
        let start = Date()
        var looked = false
        sync.poll { looked = true }
        let held = Date().timeIntervalSince(start)
        expect(held < 0.3, "a busy folder doesn't hold the main thread (held for \(String(format: "%.2f", held)) s)")
        let deadline = Date().addingTimeInterval(5)
        while !looked && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        expect(looked && FileManager.default.fileExists(atPath: manifest.path), "once the folder is free the look runs and writes the bundle again")
        sync.disable()
    }

    /// A change made here was written only at the next 30-second look. It goes up 3 s after the last
    /// change; a tab switch alone (last-active times) waits for the look, as before.
    @MainActor
    private static func syncWritesSoonAfterAChange() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-soon-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clock = ManualScheduler()
        let a = SidebarStore(clock: clock)
        let first = a.createTab(url: "https://example.com/one").id
        let second = a.createTab(url: "https://example.com/two").id
        let sync = SettingsSyncService(store: a, clock: clock, device: "Studio", deviceID: "studio")
        expect(sync.enable(folder: folder) == .synced, "sync is on, with this Mac's bundle written")
        let manifest = folder.appendingPathComponent(SettingsSync.folderName).appendingPathComponent(SettingsSync.manifestName)
        let written = try? Data(contentsOf: manifest)

        // A tab switch: only last-active times change. Nothing goes up before the look.
        clock.advance(by: 5)
        a.selectTab(first)
        a.selectTab(second)
        clock.advance(by: SettingsSync.writeSoonDelay + 1)
        expect((try? Data(contentsOf: manifest)) == written, "a tab switch alone waits for the 30-second look")

        // A rename: written 3 s after the last change, well before the look.
        a.rename(second, to: "Renamed here")
        clock.advance(by: 1)
        a.rename(second, to: "Renamed here, twice")
        clock.advance(by: SettingsSync.writeSoonDelay - 1)
        expect((try? Data(contentsOf: manifest)) == written, "not while changes keep coming")
        clock.advance(by: 1)
        let soon = try? Data(contentsOf: manifest)
        expect(soon != written, "the bundle is written 3 s after the last change (#598)")
        let sidebar = (try? Data(contentsOf: folder.appendingPathComponent(SettingsSync.folderName).appendingPathComponent(SettingsSync.sidebarName))) ?? Data()
        expect(String(decoding: sidebar, as: UTF8.self).contains("Renamed here, twice"), "with the change in it")
        sync.disable()
    }

    /// A look claims the bundle's four files from the file coordinator in one call: each call is a round trip to
    /// filecoordinationd, about a millisecond, a look runs every 30 seconds on each Mac, and the tests' clocks run days of them.
    @MainActor
    private static func syncLooksUnderOneClaim() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-claim-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clock = ManualScheduler()
        let a = SidebarStore(clock: clock)
        _ = a.createTab(url: "https://example.com/claimed")
        let sync = SettingsSyncService(store: a, clock: clock, device: "Studio", deviceID: "studio")
        expect(sync.enable(folder: folder) == .synced, "sync is on, with this Mac's bundle written")
        let reads = sync.coordinatedReads
        sync.poll()
        expect(sync.coordinatedReads == reads + 1, "a look claims the bundle's files in one call, not one a file (\(sync.coordinatedReads - reads))")
        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        try? FileManager.default.removeItem(at: bundle.appendingPathComponent(SettingsSync.keybindingsName))
        sync.poll()
        expect(sync.readout().hasPrefix("folder=arriving "),
               "a file missing from the claim reads as on its way, not as the bundle gone (\(sync.readout()))")
        sync.disable()
    }

    // promise: #615
    /// A look every 30 seconds sorted, encoded and hashed the whole sidebar and decoded the folder's,
    /// also when nothing had changed: with thousands of tabs, a stall on the main thread twice a
    /// minute (#615). An idle look now does neither. A title, a favicon, a setting or a shortcut
    /// changed here still goes up at the next look, encoded once and to the same bytes as before.
    @MainActor
    private static func syncLooksWithoutEncodingWhatDidNotChange() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-idle-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shortcuts = AppPaths.file(SettingsSync.keybindingsName)
        let shortcutsBefore = try? Data(contentsOf: shortcuts)
        defer {
            if let shortcutsBefore { try? shortcutsBefore.write(to: shortcuts) } else { try? FileManager.default.removeItem(at: shortcuts) }
        }
        let clock = ManualScheduler()
        let a = SidebarStore(clock: clock)
        let tabs = (0..<1_500).map { a.createTab(url: "https://example.com/\($0)").id }
        let sync = SettingsSyncService(store: a, clock: clock, device: "Studio", deviceID: "studio")
        expect(sync.enable(folder: folder) == .synced, "sync is on, with this Mac's bundle written")
        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        func files() -> [String: Data] {
            Dictionary(uniqueKeysWithValues: ([SettingsSync.manifestName] + SettingsSync.fileNames).map {
                ($0, (try? Data(contentsOf: bundle.appendingPathComponent($0))) ?? Data())
            })
        }
        func sidebarText() -> String { String(decoding: files()[SettingsSync.sidebarName] ?? Data(), as: UTF8.self) }

        // Idle: the first look reads the bundle written; later looks encode and decode nothing.
        sync.poll()
        let written = files()
        let (encodes, decodes) = (sync.localEncodes, sync.folderDecodes)
        for _ in 0..<3 {
            clock.advance(by: 30)
            sync.poll()
        }
        expect(sync.localEncodes == encodes, "an idle look encodes nothing (\(sync.localEncodes - encodes) times)")
        expect(sync.folderDecodes == decodes, "an idle look decodes nothing (\(sync.folderDecodes - decodes) times)")
        expect(files() == written, "and writes nothing")

        // A title (updateTab moves no revision): written at the next look, encoded once, in the
        // bytes the bundle always had: pretty-printed, sorted keys, items by id string.
        a.updateTab(tabs[3], title: "Retitled here")
        sync.poll()
        expect(sync.localEncodes == encodes + 1, "one change, one encode (\(sync.localEncodes - encodes))")
        expect(sidebarText().contains("Retitled here"), "the title goes up")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        var expected = a.document.forSync()
        expected.items.sort { $0.id.uuidString < $1.id.uuidString }
        expect(files()[SettingsSync.sidebarName] == (try? encoder.encode(expected)), "the same bytes as before #615")
        let afterTitle = files()
        sync.poll()
        expect(sync.localEncodes == encodes + 1 && files() == afterTitle, "and the look after it is idle again")

        // A favicon, a setting and a shortcut each go up too.
        a.setFaviconKey(tabs[5], "favicon.example")
        sync.poll()
        expect(sidebarText().contains("favicon.example"), "a favicon goes up")
        a.settings.httpsOnly.toggle()
        sync.poll()
        let settingsText = String(decoding: files()[SettingsSync.settingsName] ?? Data(), as: UTF8.self)
        expect(settingsText.contains("\"httpsOnly\" : \(a.settings.httpsOnly)"), "a setting goes up")
        try? Data(#"{"shortcuts":{"newTab":[{"key":"y","modifiers":1048576}]}}"#.utf8).write(to: shortcuts)
        sync.poll()
        expect(String(decoding: files()[SettingsSync.keybindingsName] ?? Data(), as: UTF8.self).contains("newTab"), "a shortcut goes up")
        let settled = sync.localEncodes
        sync.poll()
        expect(sync.localEncodes == settled, "idle again")
        sync.disable()
    }

    /// The question comes once, when sync is turned on. After the answer a bundle from the other
    /// Mac is applied by itself, also when iCloud delivers it in parts. Cra 0.1.38 took every
    /// later download for the first one: it asked again (only seen in Settings) and synced
    /// nothing until the answer.
    @MainActor
    private static func syncGoesOnWithoutAsking() {
        let container = FileManager.default.temporaryDirectory.appendingPathComponent("cra-icloud-later-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: container) }
        setenv("CRA_SYNC_ICLOUD_DIR", container.path, 1)
        defer { unsetenv("CRA_SYNC_ICLOUD_DIR") }
        // Every store here loads settings.json from the one data folder, as the test before this one
        // left it once its 0.4 s save landed: with HTTPS-Only on. Under load it had landed, the second
        // Mac's change below changed nothing, and the third Mac was offered the first Mac's bundle
        // (18 Nov 2026). It is on disk every time now.
        let earlier = SidebarStore(clock: ManualScheduler())
        earlier.settings.httpsOnly = true
        earlier.saveAll()
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enableICloud() == .synced, "the first Mac turns iCloud on")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enableICloud() else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()

        // The first Mac opens a tab. iCloud brings the manifest to the second Mac before the sidebar.
        clockA.advance(by: 10)
        let tab = a.createTab(url: "https://example.com/opened-on-studio")
        syncA.poll()
        var downloaded = false
        syncB.downloadStatus = { url in url.lastPathComponent == SettingsSync.sidebarName && !downloaded ? .notDownloaded : nil }
        syncB.poll()
        expect(syncB.pendingChoice == nil && b.document.items.first { $0.id == tab.id } == nil, "a bundle still downloading is not applied yet")
        downloaded = true
        syncB.poll()
        expect(syncB.pendingChoice == nil, "a later bundle from the other Mac brings no second question")
        expect(b.document.items.contains { $0.id == tab.id }, "the tab opened on the first Mac shows on the second")
        expect(syncB.isEnabled, "and sync stays on")

        // And back, with no question on the first Mac either.
        clockB.advance(by: 20)
        // A change whatever the loaded settings held: the second Mac turns HTTPS-Only the other way.
        let httpsOnly = !b.settings.httpsOnly
        b.settings.httpsOnly = httpsOnly
        syncB.poll()
        downloaded = false
        syncA.downloadStatus = { url in url.lastPathComponent == SettingsSync.settingsName && !downloaded ? .notDownloaded : nil }
        syncA.poll()
        downloaded = true
        syncA.poll()
        expect(syncA.pendingChoice == nil && a.settings.httpsOnly == httpsOnly, "a setting changed on the second Mac reaches the first without a question")

        // The first two Macs stop here, so that neither's debounced save of sync.json lands between
        // the third Mac's save and its relaunch.
        syncA.disable(); syncB.disable()

        // Cra quit while the first download was still coming in: the question is still asked.
        // The third Mac shares the first two's data folder here, and their 0.4 s saves of a sidebar
        // with the tab could land before it loads (under load, 18 Nov 2026): they are on disk now,
        // and the third Mac starts from a sidebar of its own, as it would on its own disk.
        a.saveAll(); b.saveAll()
        let clockC = ManualScheduler(now: clockB.now)
        let c = SidebarStore(clock: clockC)
        c.replace(document: .fresh())
        expect(!c.document.items.contains { $0.id == tab.id }, "the third Mac hasn't seen the tab")
        let syncC = SettingsSyncService(store: c, clock: clockC, device: "Mini", deviceID: "mini")
        syncC.downloadStatus = { url in url.lastPathComponent == SettingsSync.sidebarName ? .notDownloaded : nil }
        expect(syncC.enableICloud() == .downloading, "a third Mac turns iCloud on while the bundle downloads")
        let relaunched = SettingsSyncService(store: c, clock: clockC, device: "Mini", deviceID: "mini")
        relaunched.poll()
        expect(relaunched.pendingChoice?.device == "MacBook" && !c.document.items.contains { $0.id == tab.id },
               "after a relaunch the first bundle still waits for the answer")
        relaunched.disable()
        unsetenv("CRA_SYNC_ICLOUD_DIR")

        // The same in a folder a provider syncs (Dropbox, OneDrive): the manifest lands before a
        // file it names, then the file. No question, and the bundle is applied.
        let folder = container.appendingPathComponent("provider", isDirectory: true)
        let clockD = ManualScheduler(now: clockC.now), clockE = ManualScheduler(now: clockC.now)
        let d = SidebarStore(clock: clockD), e = SidebarStore(clock: clockE)
        let syncD = SettingsSyncService(store: d, clock: clockD, device: "Studio", deviceID: "studio")
        expect(syncD.enable(folder: folder) == .synced, "the first Mac syncs through a folder")
        let syncE = SettingsSyncService(store: e, clock: clockE, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncE.enable(folder: folder) else { return expect(false, "the second Mac is asked once about the folder's bundle") }
        syncE.useRemote()
        clockD.advance(by: 10)
        let later = d.createTab(url: "https://example.com/opened-on-studio-folder")
        let sidebarURL = folder.appendingPathComponent(SettingsSync.folderName).appendingPathComponent(SettingsSync.sidebarName)
        let old = try? Data(contentsOf: sidebarURL)
        syncD.poll()
        let arrived = try? Data(contentsOf: sidebarURL)
        try? old?.write(to: sidebarURL)
        syncE.poll()
        expect(syncE.pendingChoice == nil && !e.document.items.contains { $0.id == later.id }, "a bundle the provider has not finished is not applied yet")
        try? arrived?.write(to: sidebarURL)
        syncE.poll()
        expect(syncE.pendingChoice == nil && e.document.items.contains { $0.id == later.id } && syncE.isEnabled,
               "once the provider has delivered it, it is applied with no second question")
        syncD.disable(); syncE.disable()
    }

    // promise: #378
    /// Two writes that crossed leave the folder with one write's settings and the other's manifest
    /// (two Macs at once, or a provider that keeps one Mac's file and the other Mac's manifest).
    /// No download is coming, so after a short wait the Mac whose manifest it is writes its whole
    /// bundle again, with the tab opened meanwhile, and the other Mac applies it. Cra 0.1.40 took
    /// the mix for a download and both Macs stopped syncing for good.
    @MainActor
    private static func syncPutsAMixedBundleRight() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-mixed-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let bundle = root.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
        let manifestURL = bundle.appendingPathComponent(SettingsSync.manifestName)
        let settingsURL = bundle.appendingPathComponent(SettingsSync.settingsName)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        func manifest() -> SyncManifest? { (try? Data(contentsOf: manifestURL)).flatMap { try? decoder.decode(SyncManifest.self, from: $0) } }
        /// The files are the ones the manifest names: a whole bundle.
        func whole() -> Bool {
            guard let m = manifest() else { return false }
            let hashes = Dictionary(uniqueKeysWithValues: SettingsSync.fileNames.compactMap { name in
                (try? Data(contentsOf: bundle.appendingPathComponent(name))).map { (name, SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()) }
            })
            return SettingsSync.isComplete(m, hashes: hashes)
        }
        /// Another write's settings: valid, but not the file the manifest names.
        func mixIn(httpsOnly: Bool) {
            var other = AppSettings()
            other.httpsOnly = httpsOnly
            other.searchEngine = .duckduckgo
            try? encoder.encode(other).write(to: settingsURL)
        }

        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: root) == .synced, "the first Mac syncs through a folder")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: root) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()

        // The issue's steps: settings.json from another write, the manifest left as it was, a tab opened.
        // The stores read the shared test data folder: the mix is whichever httpsOnly this Mac doesn't have.
        let httpsOnly = a.settings.httpsOnly
        mixIn(httpsOnly: !httpsOnly)
        let mixed = try? Data(contentsOf: settingsURL)
        let tab = a.createTab(url: "https://example.com/opened-during-the-mix")
        syncA.poll()
        expect(!whole() && (try? Data(contentsOf: settingsURL)) == mixed, "the first look leaves the mix alone: it may still be arriving")
        clockA.advance(by: 30)
        expect((try? Data(contentsOf: settingsURL)) == mixed, "so does the next")
        clockA.advance(by: 30)
        clockA.advance(by: 30)
        expect(whole(), "a mix that stays put is written over with a whole bundle")
        expect(manifest()?.deviceID == "studio" && !syncA.awaitingDownload && syncA.error == nil, "by the Mac whose manifest it was, which syncs again")
        expect(a.settings.httpsOnly == httpsOnly, "the mixed-in file was never applied")
        clockB.advance(by: 90)
        expect(b.document.items.contains { $0.id == tab.id }, "the tab opened during the mix reaches the other Mac")

        // The writer is gone (asleep, Cra quit): the other Mac puts the mix right itself, later.
        syncA.disable()
        mixIn(httpsOnly: !b.settings.httpsOnly)
        let before = clockB.now
        let tabB = b.createTab(url: "https://example.com/opened-on-the-other-mac")
        while !whole() && clockB.now.timeIntervalSince(before) < 600 { clockB.advance(by: 30) }
        let waited = clockB.now.timeIntervalSince(before)
        expect(whole() && manifest()?.deviceID == "macbook" && waited > 90,
               "the other Mac writes its bundle too, after giving the writer time (\(waited) s)")
        expect(manifest()?.files[SettingsSync.sidebarName] != nil
               && (try? decoder.decode(SidebarDocument.self, from: Data(contentsOf: bundle.appendingPathComponent(SettingsSync.sidebarName))))?
                .items.contains { $0.id == tabB.id } == true, "with its own changes in it")

        // A newer Cra's bundle, which this Cra can't read, is never written over.
        let unreadable = Data(#"{"newTabsAtTop": {"a later Cra's": "shape"}}"#.utf8)
        try? unreadable.write(to: settingsURL)
        if var m = manifest() {
            m.files[SettingsSync.settingsName] = SHA256.hash(data: unreadable).map { String(format: "%02x", $0) }.joined()
            m.device = "Mini"; m.deviceID = "mini"
            try? encoder.encode(m).write(to: manifestURL)
        }
        _ = b.createTab(url: "https://example.com/opened-after-the-update")
        for _ in 0..<10 { clockB.advance(by: 30) }
        expect((try? Data(contentsOf: settingsURL)) == unreadable && manifest()?.deviceID == "mini",
               "a whole bundle this Cra can't read is left for the newer Cra")
        expect(syncB.error != nil, "and Settings says why this Mac stopped syncing")
        syncB.disable()
    }

    /// A sync folder in a temporary directory, and what its bundle holds, for the tests below.
    private struct SyncFolder {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        var bundle: URL { root.appendingPathComponent(SettingsSync.folderName, isDirectory: true) }
        func url(_ name: String) -> URL { bundle.appendingPathComponent(name) }
        func data(_ name: String) -> Data? { try? Data(contentsOf: url(name)) }
        var manifest: SyncManifest? {
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            return data(SettingsSync.manifestName).flatMap { try? decoder.decode(SyncManifest.self, from: $0) }
        }
        /// The files are the ones the manifest names: a whole bundle.
        var whole: Bool {
            guard let m = manifest else { return false }
            let hashes = Dictionary(uniqueKeysWithValues: SettingsSync.fileNames.compactMap { name in
                data(name).map { (name, SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined()) }
            })
            return SettingsSync.isComplete(m, hashes: hashes)
        }
        func sidebarHas(_ id: UUID) -> Bool {
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            return data(SettingsSync.sidebarName).flatMap { try? decoder.decode(SidebarDocument.self, from: $0) }?
                .items.contains { $0.id == id } == true
        }
    }

    // promise: #378
    /// A file the manifest names that is gone from the folder, with no iCloud placeholder for it
    /// (deleted, or left out by a provider), never arrives. The Mac that wrote the manifest writes
    /// its bundle again after a minute; another Mac waits ten, since a provider that only shows a
    /// file once it has downloaded may still be delivering it. ebce13c1 waited on it for ever.
    @MainActor
    private static func syncPutsAFileThatNeverArrivesRight() {
        let folder = SyncFolder()
        try? FileManager.default.createDirectory(at: folder.root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder.root) == .synced, "the first Mac syncs through a folder")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder.root) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()

        try? FileManager.default.removeItem(at: folder.url(SettingsSync.settingsName))
        let tab = a.createTab(url: "https://example.com/opened-with-a-file-gone")
        syncA.poll()
        expect(!folder.whole && syncA.awaitingDownload, "the first look waits: the file may be on its way")
        for _ in 0..<3 { clockA.advance(by: 30) }
        expect(folder.whole && folder.manifest?.deviceID == "studio" && !syncA.awaitingDownload,
               "the Mac whose manifest names it writes its whole bundle again")
        clockB.advance(by: 90)
        expect(b.document.items.contains { $0.id == tab.id }, "and the other Mac receives it")

        // The writer is away: the other Mac puts it right itself, after waiting longer than for a mix.
        syncA.disable()
        try? FileManager.default.removeItem(at: folder.url(SettingsSync.sidebarName))
        let before = clockB.now
        let tabB = b.createTab(url: "https://example.com/opened-on-the-other-mac")
        while !folder.whole && clockB.now.timeIntervalSince(before) < 1200 { clockB.advance(by: 30) }
        let waited = clockB.now.timeIntervalSince(before)
        expect(folder.whole && folder.manifest?.deviceID == "macbook" && waited >= 600,
               "the other Mac writes its bundle after ten minutes (\(waited) s)")
        expect(folder.sidebarHas(tabB.id), "with its own changes in it")
        syncB.disable()
    }

    // promise: #378
    /// A Mac that turns sync on against another Mac's mix has not been asked yet which sidebar to
    /// keep, so it never writes over the mix: written over, its bundle would replace the other
    /// Mac's sidebar with no question. It waits for the writer, then asks as usual.
    @MainActor
    private static func syncLeavesAMixToItsWriterOnANewMac() {
        let folder = SyncFolder()
        try? FileManager.default.createDirectory(at: folder.root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let clockA = ManualScheduler(), clockC = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), c = SidebarStore(clock: clockC)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder.root) == .synced, "the first Mac syncs through a folder")

        // A mix the first Mac has not seen yet (asleep): a valid settings.json from another write.
        var other = AppSettings()
        other.httpsOnly = !a.settings.httpsOnly
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(other).write(to: folder.url(SettingsSync.settingsName))
        let mixed = folder.data(SettingsSync.settingsName)

        let syncC = SettingsSyncService(store: c, clock: clockC, device: "Mini", deviceID: "mini")
        expect(syncC.enable(folder: folder.root) == .downloading, "the new Mac waits on the mix")
        for _ in 0..<40 { clockC.advance(by: 30) }
        expect(folder.manifest?.deviceID == "studio" && folder.data(SettingsSync.settingsName) == mixed && syncC.pendingChoice == nil,
               "twenty minutes on, the new Mac has still not written over the first Mac's bundle")

        for _ in 0..<3 { clockA.advance(by: 30) }
        expect(folder.whole && folder.manifest?.deviceID == "studio", "the first Mac puts it right when it is back")
        clockC.advance(by: 30)
        expect(syncC.pendingChoice?.device == "Studio", "and the new Mac asks which sidebar to keep, as when sync is turned on")
        syncC.useLocal()
        syncA.disable(); syncC.disable()
    }

    // MARK: Easels in the sync bundle

    /// Two Macs syncing through one folder, each with its own easel folder: the services in this
    /// process share one data folder, so each gets its own `easels:`.
    @MainActor
    private final class EaselMacs {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-easels-\(UUID().uuidString)", isDirectory: true)
        let root: URL, bundle: URL, easelsA: URL, easelsB: URL
        let clockA = ManualScheduler(), clockB: ManualScheduler
        let a: SidebarStore, b: SidebarStore
        let syncA: SettingsSyncService, syncB: SettingsSyncService

        /// Both Macs synced: the first turns sync on with `easels` saved, the second uses its sidebar.
        /// `olderSecond`: the second took that bundle on a Cra without easel sync, then updated.
        init(_ easels: [(Easel, [String: Data])] = [], olderSecond: Bool = false) {
            root = dir.appendingPathComponent("sync", isDirectory: true)
            bundle = root.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
            easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true)
            easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
            clockB = ManualScheduler(now: clockA.now)
            a = SidebarStore(clock: clockA)
            b = SidebarStore(clock: clockB)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            for (easel, pictures) in easels { StoreTests.saveEasel(easel, pictures: pictures, in: easelsA) }
            syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio", easels: easelsA)
            syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook", easels: easelsB)
            syncA.runPictures = StoreTests.picturesInPlace
            syncB.runPictures = StoreTests.picturesInPlace
            StoreTests.expect(syncA.enable(folder: root) == .synced, "the first Mac syncs through a folder")
            let written = manifest
            if olderSecond, var unknown = written {
                unknown.easels = nil
                write(unknown)
            }
            guard case .bundleFound = syncB.enable(folder: root) else { StoreTests.expect(false, "the second Mac is asked once"); return }
            syncB.useRemote()
            if olderSecond, let written { write(written) }
        }

        var manifest: SyncManifest? {
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            return (try? Data(contentsOf: bundle.appendingPathComponent(SettingsSync.manifestName))).flatMap { try? decoder.decode(SyncManifest.self, from: $0) }
        }

        func write(_ manifest: SyncManifest) {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
            try? encoder.encode(manifest).write(to: bundle.appendingPathComponent(SettingsSync.manifestName))
        }

        /// A change on the first Mac, then a look on each.
        func syncAToB() {
            clockA.advance(by: 10); syncA.poll()
            clockB.advance(by: 10); syncB.poll()
        }

        func done() {
            syncA.disable(); syncB.disable()
            try? FileManager.default.removeItem(at: dir)
        }
    }

    /// Runs a picture task where it is handed over: a look is done when `poll()` returns.
    @MainActor
    private static func picturesInPlace(_ work: SettingsSyncService.PictureWork,
                                        _ done: @escaping @MainActor @Sendable (SettingsSyncService.PictureWork.Result) -> Void) {
        done(work.run())
    }

    /// What Export… or Import… answers when its picture tasks run in place; nil when it hasn't answered.
    @MainActor
    private static func answer(_ start: (@escaping @MainActor (String?) -> Void) -> Void) -> String?? {
        var said: String?? = nil
        start { said = .some($0) }
        return said
    }

    /// Picture tasks handed over and not run yet: a test runs them when it chooses, as the thread they go to would.
    @MainActor
    private final class HeldPictures {
        var tasks: [() -> Void] = []

        func hold(_ sync: SettingsSyncService) {
            sync.runPictures = { [unowned self] work, done in tasks.append { done(work.run()) } }
        }

        func runAll() {
            let run = tasks
            tasks = []
            for task in run { task() }
        }
    }

    /// Saves an easel the way the canvas does: its JSON, and its pictures in the folder of its id.
    private static func saveEasel(_ easel: Easel, pictures: [String: Data] = [:], in folder: URL) {
        let pictureFolder = folder.appendingPathComponent(easel.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: pictureFolder, withIntermediateDirectories: true)
        for (name, data) in pictures { try? data.write(to: pictureFolder.appendingPathComponent(name)) }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(easel).write(to: folder.appendingPathComponent(easel.id.uuidString + ".json"), options: .atomic)
    }

    private static func loadEasel(_ id: UUID, in folder: URL) -> Easel? {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        return (try? Data(contentsOf: folder.appendingPathComponent(id.uuidString + ".json"))).flatMap { try? decoder.decode(Easel.self, from: $0) }
    }

    /// An easel with one picture card, and that picture's bytes by name.
    private static func pictured(_ title: String) -> (Easel, [String: Data]) {
        let name = UUID().uuidString + ".png"
        let card = Easel.Item(kind: .image(file: name), frame: .init(x: 120, y: 160, width: 200, height: 100))
        return (Easel(title: title, items: [card]), [name: Data("the picture \(name)".utf8)])
    }

    // promise: #829
    /// Arc Search's "Pin to Space:": a phone's `phone-pins-<device>.json` beside the bundle. The Mac that looks first pins
    /// the page at the end of the Space's pinned tabs (or in its folder), archives the tab the phone unpinned, and lists
    /// both in its manifest; the other Mac gets the tab with the bundle and carries out nothing twice; a pin unpinned on
    /// the Mac never comes back while the phone's file still holds it.
    @MainActor
    private static func syncCarriesOutPinsFromThePhone() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = SidebarStore(clock: clockA), b = SidebarStore(clock: clockB)
        let space = a.orderedSpaces[0]
        let old = a.createTab(url: "https://old.example/", in: space.id, pinned: true, select: false)
        let reading = a.createFolder(named: "Reading", in: space.pinnedContainerID)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "the second Mac finds it") }
        syncB.useRemote()
        expect(a.isPinned(old.id) && b.isPinned(old.id), "both Macs have the pinned tab")

        let bundle = folder.appendingPathComponent(SettingsSync.folderName)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let pin = PhonePins.Request.pin(url: "https://phone.example/later", title: "Later", spaceID: space.id, at: clockA.now)
        let filed = PhonePins.Request.pin(url: "https://phone.example/filed", title: "Filed", spaceID: space.id, folderID: reading.id,
                                          at: clockA.now.addingTimeInterval(1))
        let unpin = PhonePins.Request.unpin(tabID: old.id, at: clockA.now.addingTimeInterval(2))
        let phone = PhonePins(requests: [pin, filed, unpin])
        try? encoder.encode(phone).write(to: bundle.appendingPathComponent(PhonePins.fileName(device: "PHONE-1")))
        // A second phone's file iCloud hasn't brought down, and a name that isn't a phone's: neither is read.
        try? Data("{}".utf8).write(to: bundle.appendingPathComponent(".phone-pins-PHONE-2.json.icloud"))
        try? encoder.encode(PhonePins(requests: [.pin(url: "https://no.example/", title: "No", spaceID: space.id, at: clockA.now)]))
            .write(to: bundle.appendingPathComponent("phone-pins-../x.json".replacingOccurrences(of: "/", with: "_")))

        clockA.advance(by: 10)
        syncA.poll()
        let pinned = a.children(of: space.pinnedContainerID).map(\.id)
        expect(pinned.last == pin.id && a.item(pin.id)?.tab?.url == "https://phone.example/later" && a.item(pin.id)?.tab?.savedTitle == "Later",
               "the phone's pin is the last pinned tab, with the request's id (\(pinned))")
        expect(a.children(of: reading.id).map(\.id) == [filed.id], "a pin to a folder lands in it")
        expect(a.item(old.id) == nil && a.archive.first?.id == old.id && a.archive.first?.wasPinned == true,
               "the tab the phone unpinned is archived")
        expect(!a.allTabs().contains { $0.tab?.url == "https://no.example/" }, "only a phone's own file name is read")
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let manifestURL = bundle.appendingPathComponent(SettingsSync.manifestName)
        let listed = (try? Data(contentsOf: manifestURL)).flatMap { try? decoder.decode(SyncManifest.self, from: $0) }?.phonePinsHandled ?? [:]
        expect(Set(listed.keys) == [pin.id, filed.id, unpin.id], "the manifest lists what was handled, for the phone to drop")
        expect(a.integrityProblems().isEmpty, "the sidebar is sound")

        clockB.advance(by: 20)
        syncB.poll()
        expect(b.children(of: space.pinnedContainerID).map(\.id) == pinned && b.children(of: reading.id).map(\.id) == [filed.id],
               "the second Mac gets the pins with the bundle, once")
        expect(b.item(old.id) == nil, "and the unpin")
        let manifest = try? Data(contentsOf: manifestURL)
        syncB.poll()
        expect((try? Data(contentsOf: manifestURL)) == manifest, "nothing is carried out twice: a look writes nothing new")

        // Unpinned on the Mac while the phone's file still holds the request: it stays unpinned on both.
        clockA.advance(by: 30)
        a.archiveTab(pin.id, reason: .manual)
        syncA.poll()
        clockB.advance(by: 40)
        syncB.poll()
        syncA.poll()
        expect(a.item(pin.id) == nil && b.item(pin.id) == nil, "a request handled once never pins again")

        // A Mac relaunched remembers what it handled, and so does one that turned sync off and on again. (The two Macs
        // share one sync.json here: the second stops first, and the first's waiting save is written before the relaunch.)
        syncB.disable()
        syncA.flushSaves()
        let again = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        again.start()
        clockA.advance(by: 50)
        again.poll()
        expect(a.item(pin.id) == nil, "and so after a relaunch")
        again.disable()
        expect(again.enable(folder: folder) == .synced || again.pendingChoice != nil, "sync on again")
        again.useLocal()
        again.poll()
        expect(a.item(pin.id) == nil, "and after Stop Syncing and syncing again")
        again.disable()
        syncA.disable()
    }

    @MainActor
    private static func syncEasels() {
        syncCarriesAnEaselAndItsPicture()
        syncMergesEaselEditsFromBothMacs()
        syncDeletesAnEaselDeletedOnTheOtherMac()
        syncPrunesADeletedEaselFromTheBundle()
        syncLeavesEaselsAloneForAnOlderCrasBundle()
        syncHoldsABundleWhileAnEaselArrives()
        importNeverDeletesAnEasel()
        syncNeverTouchesABadEaselPath()
        syncWritesSoonAfterAnEaselChange()
        syncLooksWithoutReadingAnIdleEasel()
        syncChangesAnOpenEaselOnItsCanvas()
        syncKeepsTheEaselsOfTheMacThatUpdatedFirst()
        syncTakesTheRealEaselOverABlankCopy()
        importKeepsARealEaselOverABlankCopy()
        syncPutsBackAnEaselFileGoneFromTheFolder()
        syncNeverSendsAnUnreadableEaselAsDeleted()
        syncSaysWhenAnEaselCannotBeSaved()
        syncKeepsTheEaselsOfTheMacThatUpdatedFirstAfterTheOtherWroteOnAnOlderCra()
        syncNeverSendsAnUnreadableEaselAsDeletedAfterARelaunch()
        syncHoldsItsBundleWhileAnUnreadableEaselHasNoCopyToSend()
        useThatSidebarThatFailsAsksAgainOnlyForANewBundle()
        syncNeverFollowsALinkedEaselsFolder()
        syncWritesNoPictureThroughALinkedEaselFolder()
        syncNeverCopiesInALinkedPicture()
        syncNeverSendsAnEaselFolderItCannotListAsEmpty()
        syncSaysWhenItCannotListTheEaselFolder()
        syncWritesWithNoEaselFolder()
        syncClosesAnOpenEaselDeletedThereAfterAFailedTry()
        syncCopiesAPictureTheOtherMacGotBack()
        syncRewritesADamagedPictureInTheFolder()
        syncTakesNoBundleWhileItCannotListTheEaselFolder()
        syncStartsNoPictureTaskAgainForAPictureItCannotRead()
        flushWritesASaveThatWaitsOutItsDelay()
        easelFolderWatcherReportsASave()
        syncTakesAnEaselRewrittenBetweenItsLookAndItsApplyAtTheNextLook()
        syncWritesNoEaselBeforeItsPicturesAreInTheFolder()
        syncAppliesNothingBeforeThePicturesItLacksAreCopied()
        syncStartsNoSecondPictureTaskWhileOneRuns()
        syncAppliesNothingWhenAPictureCopyFails()
        syncLooksWithoutReadingAPictureOnTheMainThread()
        syncTakesABundleWrittenWhileItsPicturesCopy()
        syncWritesNoPictureThroughAFolderLinkedWhileTheTaskWaits()
        syncSendsAPictureOnceItCanBeReadAgain()
        exportCopiesItsPicturesOffTheMainThread()
        importCopiesThePicturesItLacksOffTheMainThread()
        settingsTurnsExportBackOnOnceItAnswers()
        exportKeepsThePicturesOfAnEaselDeletedWhileItCopies()
        exportKeepsAnEaselDeletedBeforeItsPictureCopied()
        exportKeepsTheFileOfAnEaselRowDeletedWhileItCopies()
        bundleWriteFollowsNoLinkSwappedInOnceItMayWrite()
        bundleDirectoryWritesThroughNoLinkAtAnyLevel()
        exportNamesAPictureItCouldNotWrite()
        syncSendsAPictureOnceTheBundleTakesItAgain()
        syncWritesThroughACraLinkTheUserMade()
        syncWritesThroughACraLinkSetUpOnAnOlderCra()
        syncPrunesATempFileAWriteLeftBehind()
        syncReadsNoPictureThroughALinkSwappedInWhileTheTaskWaits()
        syncReadsNoFIFOSwappedInWhileTheTaskWaits()
        syncReadsNoFIFONamedAsAnEaselFile()
        bundleReadWaitsOnNoFIFOSwappedInAfterItsCheck()
        bundleReadFollowsNoLinkSwappedInAfterItsCheck()
        exportWritesTheSidebarOfTheEaselsItListed()
        useThatSidebarHashesAPictureOffTheMainThread()
        importNamesAPictureGoneBeforeItApplies()
    }

    // MARK: Picture work off the main thread (#4)

    /// The other Mac writes its easels before its manifest, so a look can find a whole bundle and the apply a moment later
    /// an easel file the next manifest names (seen with two copies of Cra on one folder, PR #894 review). That is the
    /// bundle still being written: no fault and no "could not be saved" in Settings, and the next look applies it.
    @MainActor
    private static func syncTakesAnEaselRewrittenBetweenItsLookAndItsApplyAtTheNextLook() {
        let macs = EaselMacs()
        defer { macs.done() }
        let id = UUID()
        saveEasel(Easel(id: id, title: "First"), in: macs.easelsA)
        macs.syncAToB()
        expect(loadEasel(id, in: macs.easelsB)?.title == "First", "the second Mac has the easel")
        // The first Mac writes a second bundle; the second Mac looks at it, and before it applies it the first Mac
        // writes its third, easel file first.
        saveEasel(Easel(id: id, title: "Second"), in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        macs.syncB.lookedAtBundle = {
            saveEasel(Easel(id: id, title: "Third"), in: macs.easelsA)
            macs.clockA.advance(by: 10); macs.syncA.poll()
        }
        macs.clockB.advance(by: 10); macs.syncB.poll()
        macs.syncB.lookedAtBundle = {}
        expect(macs.syncB.error == nil, "a bundle still being written is no error in Settings: \(macs.syncB.error ?? "")")
        // The next look finds the third bundle whole and applies it.
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(loadEasel(id, in: macs.easelsB)?.title == "Third", "the next look applies the easel")
        expect(macs.syncB.error == nil, "and Settings shows no error")
    }

    /// A write copies its pictures on a picture task: the easels, the files and the manifest wait for it.
    @MainActor
    private static func syncWritesNoEaselBeforeItsPicturesAreInTheFolder() {
        let macs = EaselMacs()
        defer { macs.done() }
        let held = HeldPictures()
        held.hold(macs.syncA)
        let (easel, pictures) = pictured("Its picture copied first")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        expect(!held.tasks.isEmpty && macs.manifest?.easels?["Easels/\(easel.id.uuidString).json"] == nil,
               "the bundle doesn't name the easel while its picture is being copied")
        held.runAll()
        expect(macs.manifest?.easels?["Easels/\(easel.id.uuidString)/\(pictures.keys.first!)"] != nil,
               "once the copy is done, the write names the easel and its picture")
    }

    /// An apply copies the pictures this Mac lacks on a picture task: the easels and the sidebar wait for it.
    @MainActor
    private static func syncAppliesNothingBeforeThePicturesItLacksAreCopied() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Copied in first")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        let tab = macs.a.createTab(url: "https://example.com/beside-the-easel")
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let held = HeldPictures()
        held.hold(macs.syncB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        // The look hashes the folder's picture first; the apply then copies it.
        held.runAll()
        expect(!held.tasks.isEmpty && !macs.b.document.items.contains { $0.id == tab.id } && loadEasel(easel.id, in: macs.easelsB) == nil,
               "neither the sidebar nor the easel is applied while the picture is being copied")
        held.runAll()
        expect(macs.b.document.items.contains { $0.id == tab.id } && loadEasel(easel.id, in: macs.easelsB) == easel,
               "once it is here, both are")
    }

    @MainActor
    private static func syncStartsNoSecondPictureTaskWhileOneRuns() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Being copied")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        let held = HeldPictures()
        held.hold(macs.syncA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        macs.syncA.poll()
        macs.clockA.advance(by: 30)
        expect(held.tasks.count == 1, "a look while a picture task runs waits for it (\(held.tasks.count) tasks)")
    }

    /// A picture copy that fails leaves the sidebar and the easels as they were, and Settings says why.
    @MainActor
    private static func syncAppliesNothingWhenAPictureCopyFails() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Its copy fails")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        let tab = macs.a.createTab(url: "https://example.com/beside-a-failed-copy")
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let held = HeldPictures()
        held.hold(macs.syncB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        held.runAll()
        // Between the look and the copy, the folder's picture changes.
        try? Data("other bytes".utf8).write(to: macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(pictures.keys.first!)"))
        held.runAll()
        expect(!macs.b.document.items.contains { $0.id == tab.id } && loadEasel(easel.id, in: macs.easelsB) == nil && macs.syncB.error != nil,
               "nothing else is applied, and Settings says the easels couldn't be saved")
    }

    /// A look hashes a picture it hasn't seen on a picture task, not on the main thread.
    @MainActor
    private static func syncLooksWithoutReadingAPictureOnTheMainThread() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Hashed off the main thread")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let held = HeldPictures()
        held.hold(macs.syncB)
        let reads = macs.syncB.easelReads
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(held.tasks.count == 1 && macs.syncB.easelReads == reads + 1,
               "the look reads only the easel's JSON, and hands the picture to a task (\(macs.syncB.easelReads - reads) reads)")
    }

    /// Another Mac wrote while this one copied its pictures, and the write that followed went over that bundle unseen.
    @MainActor
    private static func syncTakesABundleWrittenWhileItsPicturesCopy() {
        let macs = EaselMacs()
        defer { macs.done() }
        let held = HeldPictures()
        held.hold(macs.syncA)
        let (easel, pictures) = pictured("Copied while the other Mac writes")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let tab = macs.b.createTab(url: "https://example.com/written-meanwhile")
        macs.clockB.advance(by: 10); macs.syncB.poll()
        held.runAll()
        expect(macs.a.document.items.contains { $0.id == tab.id }, "once its pictures are copied, the first Mac takes the bundle written meanwhile")
    }

    /// A peer put a link in place of an easel's picture folder while the picture task waited: the copy went through it.
    @MainActor
    private static func syncWritesNoPictureThroughAFolderLinkedWhileTheTaskWaits() {
        let macs = EaselMacs()
        defer { macs.done() }
        let outside = outsideFolder(in: macs)
        let held = HeldPictures()
        held.hold(macs.syncA)
        let (easel, pictures) = pictured("Relinked while its copy waits")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let pictureFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)")
        try? FileManager.default.createDirectory(at: pictureFolder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.createSymbolicLink(at: pictureFolder, withDestinationURL: outside)
        held.runAll()
        let left = (try? FileManager.default.subpathsOfDirectory(atPath: outside.path))?.sorted()
        expect(left == ["keep.txt", "sub", "sub/x.txt"], "the folder the link points at gets no picture (\(left ?? []))")
    }

    /// A picture this Mac couldn't read stayed out of the bundle once its permissions were fixed, which change
    /// neither its size nor its date.
    @MainActor
    private static func syncSendsAPictureOnceItCanBeReadAgain() {
        let macs = EaselMacs()
        let (easel, pictures) = pictured("Readable again")
        let name = pictures.keys.first!
        let picture = macs.easelsA.appendingPathComponent("\(easel.id.uuidString)/\(name)")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: picture.path)
            macs.done()
        }
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        try? FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: picture.path)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: picture.path)
        macs.clockA.advance(by: 30)
        expect(macs.manifest?.easels?["\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(name)"] != nil,
               "the next look sends the picture it can read again")
    }

    /// Export… read, hashed and copied its pictures on the main thread, and Settings hung until they were done.
    @MainActor
    private static func exportCopiesItsPicturesOffTheMainThread() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-export-off-main-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easels = dir.appendingPathComponent("Easels", isDirectory: true)
        let (easel, pictures) = pictured("Exported off the main thread")
        saveEasel(easel, pictures: pictures, in: easels)
        let clock = ManualScheduler()
        let sync = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easels)
        let held = HeldPictures()
        held.hold(sync)
        sync.export(to: dir.appendingPathComponent("export", isDirectory: true)) { _ in }
        expect(held.tasks.count == 1, "Export… hands its picture copy to a task (\(held.tasks.count) tasks)")
    }

    /// What Export… leaves in its folder when the user deletes an easel, which has a row, while its picture copy waits;
    /// `exportedBefore`: the folder holds its pictures from an earlier Export…, and a second easel's picture is copied.
    @MainActor
    private static func exportAfterDeletingAnEaselWhileItsCopyWaits(exportedBefore: Bool)
        -> (easel: Easel, manifest: SyncManifest?, sidebar: String?, folder: URL, dir: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-export-deleted-\(UUID().uuidString)", isDirectory: true)
        let easels = dir.appendingPathComponent("Easels", isDirectory: true), exported = dir.appendingPathComponent("export", isDirectory: true)
        let (easel, pictures) = pictured("Deleted while Export… copies")
        saveEasel(easel, pictures: pictures, in: easels)
        let clock = ManualScheduler()
        let store = SidebarStore(clock: clock)
        _ = store.createTab(url: easel.url)
        let sync = SettingsSyncService(store: store, clock: clock, device: "Studio", deviceID: "studio", easels: easels)
        if exportedBefore {
            sync.runPictures = picturesInPlace
            expect(answer { sync.export(to: exported, done: $0) } == .some(nil), "the first Export… writes the easel and its picture")
            let (other, otherPictures) = pictured("Copied by the second Export…")
            saveEasel(other, pictures: otherPictures, in: easels)
        }
        let held = HeldPictures()
        held.hold(sync)
        var said: String?? = nil
        sync.export(to: exported) { said = .some($0) }
        EaselFolder.remove(easel.id, in: easels)
        held.runAll()
        expect(said == .some(nil), "Export… answers that it exported (\(String(describing: said)))")
        let folder = exported.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let manifest = (try? Data(contentsOf: folder.appendingPathComponent(SettingsSync.manifestName)))
            .flatMap { try? decoder.decode(SyncManifest.self, from: $0) }
        let sidebar = (try? Data(contentsOf: folder.appendingPathComponent(SettingsSync.sidebarName))).map { String(decoding: $0, as: UTF8.self) }
        return (easel, manifest, sidebar, folder, dir)
    }

    /// Whether the export names the easel's JSON, and holds every file its manifest names.
    private static func exportHoldsTheEaselAndWhatItNames(_ easel: Easel, _ manifest: SyncManifest?, in folder: URL) -> Bool {
        guard let named = manifest?.easels else { return false }
        let held = named.keys.allSatisfy { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
        return held && named["\(SettingsSync.easelsName)/\(easel.id.uuidString).json"] != nil
    }

    /// An easel deleted while Export… copied another's picture kept its JSON in the export and lost the pictures an
    /// earlier Export… had put there (Greptile, PR #894).
    @MainActor
    private static func exportKeepsThePicturesOfAnEaselDeletedWhileItCopies() {
        let (easel, manifest, _, folder, dir) = exportAfterDeletingAnEaselWhileItsCopyWaits(exportedBefore: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        expect(exportHoldsTheEaselAndWhatItNames(easel, manifest, in: folder),
               "the export holds the deleted easel and every picture it names (\(manifest?.easels?.keys.sorted() ?? []))")
    }

    /// An easel deleted while Export… waited to copy its picture went into the export naming a picture it didn't hold.
    @MainActor
    private static func exportKeepsAnEaselDeletedBeforeItsPictureCopied() {
        let (easel, manifest, _, folder, dir) = exportAfterDeletingAnEaselWhileItsCopyWaits(exportedBefore: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        expect(exportHoldsTheEaselAndWhatItNames(easel, manifest, in: folder),
               "the export holds the deleted easel and every picture it names (\(manifest?.easels?.keys.sorted() ?? []))")
    }

    /// An easel deleted while Export… copied left its row in the exported sidebar without its file: Import of that export
    /// opened the row as a blank easel.
    @MainActor
    private static func exportKeepsTheFileOfAnEaselRowDeletedWhileItCopies() {
        let (easel, manifest, sidebar, _, dir) = exportAfterDeletingAnEaselWhileItsCopyWaits(exportedBefore: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let row = sidebar?.contains(easel.id.uuidString) == true
        let file = manifest?.easels?["\(SettingsSync.easelsName)/\(easel.id.uuidString).json"] != nil
        expect(row == file, "the export holds the deleted easel's row with its file, or neither (row: \(row), file: \(file))")
    }

    /// A peer swapped an easel's picture folder in the bundle for a link once the coordinator let the write go, after
    /// any check: the write followed the link out of the bundle.
    @MainActor
    private static func bundleWriteFollowsNoLinkSwappedInOnceItMayWrite() {
        let macs = EaselMacs()
        defer { macs.done() }
        let outside = outsideFolder(in: macs)
        let id = UUID().uuidString
        let pictureFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: pictureFolder, withIntermediateDirectories: true)
        try? SettingsSyncService.coordinatedWrite(Data("a picture".utf8), to: "\(SettingsSync.easelsName)/\(id)/p.png", in: macs.bundle) {
            try? FileManager.default.removeItem(at: pictureFolder)
            try? FileManager.default.createSymbolicLink(at: pictureFolder, withDestinationURL: outside)
        }
        let left = (try? FileManager.default.subpathsOfDirectory(atPath: outside.path))?.sorted()
        expect(left == ["keep.txt", "sub", "sub/x.txt"], "the folder the link points at gets no picture (\(left ?? []))")
    }

    /// A peer's link in place of `Easels`, an easel's picture folder or the picture: a bundle write puts nothing outside
    /// the bundle, and replaces a linked picture rather than writing through it.
    @MainActor
    private static func bundleDirectoryWritesThroughNoLinkAtAnyLevel() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-bundle-links-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID().uuidString
        for (level, name) in [(1, "Easels"), (2, "the picture folder"), (3, "the picture")] {
            let root = dir.appendingPathComponent("\(level)", isDirectory: true)
            let outside = root.appendingPathComponent("outside", isDirectory: true), keep = outside.appendingPathComponent("keep.txt")
            try? FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
            try? Data("keep".utf8).write(to: keep)
            let folder = root.appendingPathComponent("sync/\(SettingsSync.folderName)", isDirectory: true)
            let path = "\(SettingsSync.easelsName)/\(id)/p.png"
            let parts = [folder] + (1...3).map { folder.appendingPathComponent(path.split(separator: "/").prefix($0).joined(separator: "/")) }
            try? FileManager.default.createDirectory(at: parts[level].deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.createSymbolicLink(at: parts[level], withDestinationURL: level == 3 ? keep : outside)
            try? BundleDirectory.write(Data("a picture".utf8), to: path, in: folder)
            let left = (try? FileManager.default.contentsOfDirectory(atPath: outside.path))?.sorted()
            let kept = (try? Data(contentsOf: keep)) == Data("keep".utf8)
            let replaced = level < 3 || (try? Data(contentsOf: parts[3])) == Data("a picture".utf8)
            expect(left == ["keep.txt"] && kept && replaced, "a link in place of \(name) takes no write out of the bundle (\(left ?? []))")
        }
    }

    /// A picture Export… couldn't write left its easel out of the export, and Export… said it had exported.
    @MainActor
    private static func exportNamesAPictureItCouldNotWrite() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-export-unwritable-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easels = dir.appendingPathComponent("Easels", isDirectory: true), exported = dir.appendingPathComponent("export", isDirectory: true)
        let (easel, pictures) = pictured("Its picture can't be exported")
        saveEasel(easel, pictures: pictures, in: easels)
        // A file where the easel's picture folder goes: the picture can't be written.
        let inTheWay = exported.appendingPathComponent("\(SettingsSync.folderName)/\(SettingsSync.easelsName)/\(easel.id.uuidString)")
        try? FileManager.default.createDirectory(at: inTheWay.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("in the way".utf8).write(to: inTheWay)
        let clock = ManualScheduler()
        let sync = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easels)
        sync.runPictures = picturesInPlace
        let said = answer { sync.export(to: exported, done: $0) }
        expect(said??.contains(pictures.keys.first!) == true, "Export… names the picture it couldn't write (\(String(describing: said)))")
    }

    /// A picture sync couldn't write into the bundle stayed out of every later bundle, with no error, until a relaunch.
    @MainActor
    private static func syncSendsAPictureOnceTheBundleTakesItAgain() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Sent once the way is clear")
        let inTheWay = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)")
        try? FileManager.default.createDirectory(at: inTheWay.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("in the way".utf8).write(to: inTheWay)
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let said = macs.syncA.error
        try? FileManager.default.removeItem(at: inTheWay)
        macs.clockA.advance(by: 30)
        let sent = macs.manifest?.easels?["\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(pictures.keys.first!)"] != nil
        expect(said != nil && sent, "sync says it couldn't write the picture, and sends it at the next look (\(said ?? "no error"), sent: \(sent))")
    }

    /// Whether sync, set up by `setUp` with the folder `<dir>/Sync` whose `Cra` links to `target`, writes its bundle into `target`.
    @MainActor
    private static func syncWritesIntoTheLinkedFolder(_ target: String, setUp: (SettingsSyncService, _ picked: URL) -> Void) -> Bool {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-linked-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let real = dir.appendingPathComponent(target, isDirectory: true), picked = dir.appendingPathComponent("Sync", isDirectory: true)
        try? FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: picked, withIntermediateDirectories: true)
        try? FileManager.default.createSymbolicLink(at: picked.appendingPathComponent(SettingsSync.folderName), withDestinationURL: real)
        let clock = ManualScheduler()
        let sync = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio",
                                       easels: dir.appendingPathComponent("Easels", isDirectory: true))
        sync.runPictures = picturesInPlace
        defer { sync.disable() }
        setUp(sync, picked)
        return FileManager.default.fileExists(atPath: real.appendingPathComponent(SettingsSync.manifestName).path)
    }

    /// The user picked a folder whose `Cra` links to a folder named otherwise, or picked that link itself: every bundle
    /// write failed, or went to a new `Cra` inside the target.
    @MainActor
    private static func syncWritesThroughACraLinkTheUserMade() {
        let throughFolder = syncWritesIntoTheLinkedFolder("Dropbox/Settings") { sync, picked in _ = sync.enable(folder: picked) }
        let throughLink = syncWritesIntoTheLinkedFolder("Dropbox/Settings") { sync, picked in
            _ = sync.enable(folder: picked.appendingPathComponent(SettingsSync.folderName))
        }
        expect(throughFolder && throughLink, "sync writes into the folder the Cra link points at (picked its folder: \(throughFolder), the link: \(throughLink))")
    }

    /// Sync set up on v0.1.58 with a folder whose `Cra` is a link: after the update, every bundle write failed.
    @MainActor
    private static func syncWritesThroughACraLinkSetUpOnAnOlderCra() {
        let written = syncWritesIntoTheLinkedFolder("Dropbox/\(SettingsSync.folderName)") { sync, picked in
            sync.disable()
            // sync.json as v0.1.58 saved it: the picked folder, links unresolved.
            let json = #"{"devices":[],"location":{"folder":{"_0":"\#(picked.path)"}}}"#
            try? Data(json.utf8).write(to: AppPaths.file("sync.json"))
            let clock = ManualScheduler()
            let relaunched = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio",
                                                 easels: picked.deletingLastPathComponent().appendingPathComponent("Easels", isDirectory: true))
            relaunched.runPictures = picturesInPlace
            relaunched.poll()
            relaunched.disable()
        }
        expect(written, "sync set up on an older Cra writes into the folder its Cra link points at")
    }

    /// Temp files a bundle write left at the bundle's root and in an easel's picture folder, when Cra stopped before
    /// their rename, go at the next write.
    @MainActor
    private static func syncPrunesATempFileAWriteLeftBehind() {
        let (easel, pictures) = pictured("A write stopped beside it")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let left = [macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)/.\(pictures.keys.first!).\(UUID().uuidString).tmp"),
                    macs.bundle.appendingPathComponent(".\(SettingsSync.manifestName).\(UUID().uuidString).tmp")]
        for file in left { try? Data("half a file".utf8).write(to: file) }
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let kept = left.filter { FileManager.default.fileExists(atPath: $0.path) }.map(\.lastPathComponent)
        expect(kept.isEmpty, "the next write removes the temp files left behind (\(kept))")
    }

    /// Settings turns Export… and Import… off while one runs, and back on once it answers.
    @MainActor
    private static func settingsTurnsExportBackOnOnceItAnswers() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-export-answers-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easels = dir.appendingPathComponent("Easels", isDirectory: true)
        let (easel, pictures) = pictured("Exported while Settings waits")
        saveEasel(easel, pictures: pictures, in: easels)
        let clock = ManualScheduler()
        let sync = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easels)
        let held = HeldPictures()
        held.hold(sync)
        var said: String?? = nil
        sync.export(to: dir.appendingPathComponent("export", isDirectory: true)) { said = .some($0) }
        let waiting = sync.transferring && said == nil
        held.runAll()
        expect(waiting && !sync.transferring && said == .some(nil), "Export… stays off until it answers that it exported")
    }

    /// Import… hashed the bundle's pictures and copied the ones this Mac lacks on the main thread.
    @MainActor
    private static func importCopiesThePicturesItLacksOffTheMainThread() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-import-off-main-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let exported = dir.appendingPathComponent("export", isDirectory: true)
        let (easel, pictures) = pictured("Imported off the main thread")
        saveEasel(easel, pictures: pictures, in: easelsA)
        let clock = ManualScheduler()
        let syncA = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easelsA)
        syncA.runPictures = picturesInPlace
        syncA.export(to: exported) { _ in }
        let syncB = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "MacBook", deviceID: "macbook", easels: easelsB)
        let held = HeldPictures()
        held.hold(syncB)
        syncB.importBundle(from: exported) { _ in }
        expect(held.tasks.count == 1, "Import… hands its picture reads to a task (\(held.tasks.count) tasks)")
    }

    /// How many files the second Mac's picture task reads when `swap` replaces the folder's picture while the task waits.
    @MainActor
    private static func readsAfterSwappingThePicture(_ swap: (_ picture: URL, _ bytes: Data, _ dir: URL) -> Void) -> Int {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Swapped while its task waits")
        let (name, bytes) = pictures.first!
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let held = HeldPictures()
        held.hold(macs.syncB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        let reads = macs.syncB.easelReads
        let inFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(name)")
        try? FileManager.default.removeItem(at: inFolder)
        swap(inFolder, bytes, macs.dir)
        held.runAll()
        return macs.syncB.easelReads - reads
    }

    /// A peer swapped a bundle picture for a link to a file elsewhere while the picture task waited: the task read through it.
    @MainActor
    private static func syncReadsNoPictureThroughALinkSwappedInWhileTheTaskWaits() {
        let reads = readsAfterSwappingThePicture { picture, bytes, dir in
            let elsewhere = dir.appendingPathComponent("elsewhere.png")
            try? bytes.write(to: elsewhere)
            try? FileManager.default.createSymbolicLink(at: picture, withDestinationURL: elsewhere)
        }
        expect(reads == 0, "the task reads nothing through the link (\(reads) reads)")
    }

    /// A FIFO in place of a bundle picture is never read: the read would wait for a writer for ever.
    @MainActor
    private static func syncReadsNoFIFOSwappedInWhileTheTaskWaits() {
        let reads = readsAfterSwappingThePicture { picture, _, _ in _ = mkfifo(picture.path, 0o644) }
        expect(reads == 0, "the task leaves the FIFO alone (\(reads) reads)")
    }

    /// A peer's FIFO named as an easel file in the bundle: opening it on the main thread waited for a writer for ever.
    /// The test holds it open for writing, so a read tried returns and is counted rather than hanging the suite.
    @MainActor
    private static func syncReadsNoFIFONamedAsAnEaselFile() {
        let easel = Easel(title: "Its file turned into a FIFO")
        let macs = EaselMacs([(easel, [:])])
        defer { macs.done() }
        let file = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString).json")
        try? FileManager.default.removeItem(at: file)
        _ = mkfifo(file.path, 0o644)
        let writer = open(file.path, O_RDWR)
        defer { close(writer) }
        let reads = macs.syncB.easelReads
        macs.clockB.advance(by: 30)
        expect(macs.syncB.easelReads == reads, "the look leaves the FIFO alone (\(macs.syncB.easelReads - reads) reads)")
    }

    /// A peer swapped an easel file for a FIFO after its check: the file coordinator opened it before the read and waited
    /// for a writer for ever, on the main thread. A read that waits stops the suite here.
    @MainActor
    private static func bundleReadWaitsOnNoFIFOSwappedInAfterItsCheck() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-bundle-fifo-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = "\(SettingsSync.easelsName)/\(UUID().uuidString).json", file = dir.appendingPathComponent(path)
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data("an easel".utf8).write(to: file)
        let read = SettingsSyncService.coordinatedRead(path, in: dir) {
            try? FileManager.default.removeItem(at: file)
            _ = mkfifo(file.path, 0o644)
        }
        expect(read == nil, "the read takes nothing from the FIFO")
    }

    /// A peer swapped an easel's picture folder in the bundle for a link after the read's check: the read took a file
    /// from outside the bundle.
    @MainActor
    private static func bundleReadFollowsNoLinkSwappedInAfterItsCheck() {
        let macs = EaselMacs()
        defer { macs.done() }
        let outside = outsideFolder(in: macs)
        try? Data("outside".utf8).write(to: outside.appendingPathComponent("p.png"))
        let id = UUID().uuidString
        let pictureFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: pictureFolder, withIntermediateDirectories: true)
        try? Data("a picture".utf8).write(to: pictureFolder.appendingPathComponent("p.png"))
        let read = SettingsSyncService.coordinatedRead("\(SettingsSync.easelsName)/\(id)/p.png", in: macs.bundle) {
            try? FileManager.default.removeItem(at: pictureFolder)
            try? FileManager.default.createSymbolicLink(at: pictureFolder, withDestinationURL: outside)
        }
        expect(read == nil, "the read takes nothing through the link (\(read.map { String(decoding: $0, as: UTF8.self) } ?? "nothing"))")
    }

    /// An easel made while Export… copied a picture went into the exported sidebar without its file: Import of that
    /// export opened its row as a blank easel (Greptile, PR #894).
    @MainActor
    private static func exportWritesTheSidebarOfTheEaselsItListed() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-export-snapshot-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easels = dir.appendingPathComponent("Easels", isDirectory: true), exported = dir.appendingPathComponent("export", isDirectory: true)
        let (easel, pictures) = pictured("Exported while another is made")
        saveEasel(easel, pictures: pictures, in: easels)
        let clock = ManualScheduler()
        let store = SidebarStore(clock: clock)
        let sync = SettingsSyncService(store: store, clock: clock, device: "Studio", deviceID: "studio", easels: easels)
        let held = HeldPictures()
        held.hold(sync)
        var said: String?? = nil
        sync.export(to: exported) { said = .some($0) }
        let made = Easel(title: "Made while Export… copies")
        saveEasel(made, in: easels)
        _ = store.createTab(url: made.url)
        held.runAll()
        let folder = exported.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
        let sidebar = (try? Data(contentsOf: folder.appendingPathComponent(SettingsSync.sidebarName))).map { String(decoding: $0, as: UTF8.self) }
        let inSidebar = sidebar?.contains(made.id.uuidString) == true
        let file = FileManager.default.fileExists(atPath: folder.appendingPathComponent("\(SettingsSync.easelsName)/\(made.id.uuidString).json").path)
        expect(said == .some(nil) && inSidebar == file, "the export holds the new easel's row with its file, or neither (row: \(inSidebar), file: \(file))")
    }

    /// Use That Sidebar hashed a picture that changed since the question on the main thread.
    @MainActor
    private static func useThatSidebarHashesAPictureOffTheMainThread() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-use-remote-off-main-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let root = dir.appendingPathComponent("sync", isDirectory: true)
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let (easel, pictures) = pictured("Hashed again after the question")
        saveEasel(easel, pictures: pictures, in: easelsA)
        let syncA = SettingsSyncService(store: SidebarStore(clock: clockA), clock: clockA, device: "Studio", deviceID: "studio", easels: easelsA)
        let syncB = SettingsSyncService(store: SidebarStore(clock: clockB), clock: clockB, device: "MacBook", deviceID: "macbook", easels: easelsB)
        syncA.runPictures = picturesInPlace
        let held = HeldPictures()
        held.hold(syncB)
        defer { syncA.disable(); syncB.disable() }
        expect(syncA.enable(folder: root) == .synced, "the first Mac syncs through a folder")
        _ = syncB.enable(folder: root)
        held.runAll()
        expect(syncB.pendingChoice != nil, "the second Mac is asked once its look hashed the picture")
        // The picture's date moves after the question: its hash is unknown again.
        let inFolder = root.appendingPathComponent("\(SettingsSync.folderName)/\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(pictures.keys.first!)")
        try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: inFolder.path)
        let reads = syncB.easelReads
        syncB.useRemote()
        expect(syncB.easelReads == reads && held.tasks.count == 1,
               "Use That Sidebar hands the picture to a task (\(syncB.easelReads - reads) reads, \(held.tasks.count) tasks)")
    }

    /// A picture Import copied went from this Mac before the import applied, and Settings said only "The file doesn't exist."
    @MainActor
    private static func importNamesAPictureGoneBeforeItApplies() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-import-gone-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let exported = dir.appendingPathComponent("export", isDirectory: true)
        let (easel, pictures) = pictured("Its picture goes during the import")
        let name = pictures.keys.first!
        saveEasel(easel, pictures: pictures, in: easelsA)
        let clock = ManualScheduler()
        let syncA = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easelsA)
        syncA.runPictures = picturesInPlace
        _ = answer { syncA.export(to: exported, done: $0) }
        let syncB = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "MacBook", deviceID: "macbook", easels: easelsB)
        // Each task's copy is gone again by the time its answer reaches the main thread.
        syncB.runPictures = { work, done in
            let result = work.run()
            try? FileManager.default.removeItem(at: easelsB.appendingPathComponent("\(easel.id.uuidString)/\(name)"))
            done(result)
        }
        let said = answer { syncB.importBundle(from: exported, done: $0) }
        expect(said??.contains(name) == true, "Import… names the picture that went (\(String(describing: said)))")
    }

    /// A test that reads a saved file next (a relaunch) flushes the save instead of sleeping past its delay.
    @MainActor
    private static func flushWritesASaveThatWaitsOutItsDelay() {
        let file = JSONStore<[String]>("flush-\(UUID().uuidString).json")
        defer { for url in [file.url, file.url.appendingPathExtension("bak")] { try? FileManager.default.removeItem(at: url) } }
        file.save(["waiting"])
        file.flush()
        expect((try? Data(contentsOf: file.url)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } == ["waiting"],
               "a flushed save is on disk when flush returns")
    }

    /// An easel folder, unlisted since (a later date, as after a relaunch) and no longer listable.
    private static func makeEaselFolderUnlistable(_ folder: URL) {
        let fm = FileManager.default
        try? fm.setAttributes([.modificationDate: Date(timeIntervalSinceReferenceDate: 0)], ofItemAtPath: folder.path)
        try? fm.setAttributes([.posixPermissions: 0o311], ofItemAtPath: folder.path)
    }

    /// The easel folder couldn't be listed after a relaunch, and the bundle went up with no easels: the other
    /// Mac deleted every one.
    @MainActor
    private static func syncNeverSendsAnEaselFolderItCannotListAsEmpty() {
        let (easel, pictures) = pictured("In a folder this Mac can't list")
        let macs = EaselMacs([(easel, pictures)])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macs.easelsA.path)
            macs.done()
        }
        makeEaselFolderUnlistable(macs.easelsA)
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.syncAToB()
        expect(loadEasel(easel.id, in: macs.easelsB) == easel, "the other Mac keeps the easel")
    }

    @MainActor
    private static func syncSaysWhenItCannotListTheEaselFolder() {
        let macs = EaselMacs([pictured("In a folder this Mac can't list")])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macs.easelsA.path)
            macs.done()
        }
        makeEaselFolderUnlistable(macs.easelsA)
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.clockA.advance(by: 10); macs.syncA.poll()
        expect(macs.syncA.error?.contains(SettingsSync.easelsName) == true, "Settings says this Mac can't read its Easels folder")
    }

    /// A bundle applied while this Mac's easel folder couldn't be listed skipped the other Mac's edits, and was
    /// remembered: the next write sent the old copies back as the newer ones.
    @MainActor
    private static func syncTakesNoBundleWhileItCannotListTheEaselFolder() {
        let (easel, pictures) = pictured("Edited while the other folder can't be listed")
        let macs = EaselMacs([(easel, pictures)])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macs.easelsB.path)
            macs.done()
        }
        var renamed = easel
        renamed.title = "Renamed on the first Mac"
        saveEasel(renamed, in: macs.easelsA)
        makeEaselFolderUnlistable(macs.easelsB)
        macs.syncAToB()
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macs.easelsB.path)
        macs.clockB.advance(by: 30)
        expect(loadEasel(easel.id, in: macs.easelsB)?.title == renamed.title, "once the folder lists again, the second Mac takes the edit")
    }

    /// A picture this Mac hashed that turns unreadable at the same size and date (its permissions changed) started
    /// picture tasks without end, and no look ran meanwhile.
    @MainActor
    private static func syncStartsNoPictureTaskAgainForAPictureItCannotRead() {
        let (easel, pictures) = pictured("Unreadable at the same size and date")
        let macs = EaselMacs([(easel, pictures)])
        let name = pictures.keys.first!
        let picture = macs.easelsA.appendingPathComponent("\(easel.id.uuidString)/\(name)")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: picture.path)
            macs.done()
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: picture.path)
        try? FileManager.default.removeItem(at: macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(name)"))
        let held = HeldPictures()
        held.hold(macs.syncA)
        // The writing Mac finds the picture gone from its bundle and writes it again after a minute.
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        for _ in 0..<4 { macs.clockA.advance(by: 30) }
        held.runAll()
        expect(held.tasks.isEmpty, "the task that couldn't read the picture is not handed over again (\(held.tasks.count) waiting)")
    }

    /// No easel made yet, so no folder: that is no easels, and the bundle still goes up.
    @MainActor
    private static func syncWritesWithNoEaselFolder() {
        let macs = EaselMacs()
        defer { macs.done() }
        try? FileManager.default.removeItem(at: macs.easelsA)
        let tab = macs.a.createTab(url: "https://example.com/written-without-an-easel-folder")
        macs.syncAToB()
        expect(macs.b.document.items.contains { $0.id == tab.id }, "the other Mac takes the bundle")
    }

    /// The other Mac deleted an easel open here, and a later easel failed to save: the try that followed
    /// found the easel already gone and never closed its windows.
    @MainActor
    private static func syncClosesAnOpenEaselDeletedThereAfterAFailedTry() {
        let open = Easel(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, title: "Open here, deleted there")
        let macs = EaselMacs([(open, [:])])
        defer { macs.done() }
        var canvas: Easel? = open
        macs.syncB.changeOpenEasel = { id, change in
            guard id == open.id, let here = canvas else { return false }
            canvas = change(here)
            if canvas == nil { EaselFolder.remove(id, in: macs.easelsB) }
            return true
        }
        var removed: Set<UUID> = []
        macs.syncB.easelsChanged = { removed.formUnion($0) }
        // An easel sorted after it that the second Mac can't save: a folder has its file's name.
        let blocked = Easel(id: UUID(uuidString: "FFFFFFFF-FFFF-4FFF-8FFF-FFFFFFFFFFFF")!, title: "Can't be saved")
        try? FileManager.default.createDirectory(at: macs.easelsB.appendingPathComponent(blocked.id.uuidString + ".json/taken"),
                                                 withIntermediateDirectories: true)
        EaselFolder.remove(open.id, in: macs.easelsA)
        saveEasel(blocked, in: macs.easelsA)
        macs.syncAToB()
        EaselFolder.remove(blocked.id, in: macs.easelsB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(removed.contains(open.id), "the try after the failed one still closes the deleted easel's windows")
    }

    /// The first Mac lacked a picture, then got it back without its easel changing: the second never copied it.
    @MainActor
    private static func syncCopiesAPictureTheOtherMacGotBack() {
        let (easel, pictures) = pictured("Its picture back")
        let macs = EaselMacs([(easel, [:])])
        defer { macs.done() }
        let (name, bytes) = pictures.first!
        try? bytes.write(to: macs.easelsA.appendingPathComponent("\(easel.id.uuidString)/\(name)"))
        // The same easel saved again, as its canvas does.
        saveEasel(easel, in: macs.easelsA)
        macs.syncAToB()
        expect((try? Data(contentsOf: macs.easelsB.appendingPathComponent("\(easel.id.uuidString)/\(name)"))) == bytes,
               "the second Mac copies the picture the first one got back")
    }

    /// A damaged copy of a picture in the sync folder was kept by every later write, so no Mac could take the bundle.
    @MainActor
    private static func syncRewritesADamagedPictureInTheFolder() {
        let (easel, pictures) = pictured("Its picture damaged in the folder")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let (name, bytes) = pictures.first!
        let inFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)/\(name)")
        try? Data("half a pic".utf8).write(to: inFolder)
        // The writing Mac finds its bundle damaged and writes it again after a minute.
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        for _ in 0..<4 { macs.clockA.advance(by: 30) }
        expect((try? Data(contentsOf: inFolder)) == bytes, "the write puts the picture's own bytes back")
    }

    /// Sync carried an easel's sidebar row but not the easel: on the other Mac it opened empty.
    @MainActor
    private static func syncCarriesAnEaselAndItsPicture() {
        let (easel, pictures) = pictured("Moodboard")
        var lacking = Easel(title: "Names a picture this Mac lacks")
        lacking.items = [Easel.Item(kind: .image(file: "gone.png"), frame: .init(x: 0, y: 0, width: 10, height: 10))]
        let macs = EaselMacs([(easel, pictures), (lacking, [:])])
        defer { macs.done() }
        let (name, bytes) = pictures.first!
        expect(loadEasel(easel.id, in: macs.easelsB) == easel, "an easel made on the first Mac is on the second")
        expect((try? Data(contentsOf: macs.easelsB.appendingPathComponent(easel.id.uuidString).appendingPathComponent(name))) == bytes,
               "with the picture its card shows")
        expect(Set(macs.manifest.map { Array($0.files.keys) } ?? []) == Set(SettingsSync.fileNames), "the manifest's files stay the three an older Cra reads")
        expect(macs.manifest?.easels?["Easels/\(lacking.id.uuidString)/gone.png"] == nil && loadEasel(lacking.id, in: macs.easelsB) == lacking,
               "a picture the writing Mac lacks is left out of the manifest, and its easel arrives without waiting for it")
    }

    @MainActor
    private static func syncMergesEaselEditsFromBothMacs() {
        let (easel, pictures) = pictured("Plans")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        // The first Mac renames it and writes; the second adds a card before its next look.
        var onA = easel
        onA.title = "Plans, renamed"
        saveEasel(onA, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        var onB = easel
        onB.items.append(Easel.Item(kind: .rectangle, frame: .init(x: 400, y: 400, width: 50, height: 50)))
        saveEasel(onB, in: macs.easelsB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        let merged = loadEasel(easel.id, in: macs.easelsB)
        expect(merged?.title == "Plans, renamed" && merged?.items.map(\.id) == onB.items.map(\.id),
               "the second Mac takes the first's title and keeps its own card")
        macs.clockA.advance(by: 10); macs.syncA.poll()
        expect(merged != nil && loadEasel(easel.id, in: macs.easelsA) == merged, "and the first Mac takes the merge")
    }

    @MainActor
    private static func syncDeletesAnEaselDeletedOnTheOtherMac() {
        let (easel, pictures) = pictured("Doomed")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        var removed: Set<UUID> = []
        macs.syncB.easelsChanged = { removed = $0 }
        EaselFolder.remove(easel.id, in: macs.easelsA)
        macs.syncAToB()
        let fm = FileManager.default
        expect(!fm.fileExists(atPath: macs.easelsB.appendingPathComponent(easel.id.uuidString + ".json").path)
               && !fm.fileExists(atPath: macs.easelsB.appendingPathComponent(easel.id.uuidString).path),
               "an easel deleted in Library on the first Mac is gone from the second, pictures and all")
        expect(removed == [easel.id], "and the app hears which easel went, to close its tabs")
    }

    @MainActor
    private static func syncPrunesADeletedEaselFromTheBundle() {
        let (easel, pictures) = pictured("Pruned")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        EaselFolder.remove(easel.id, in: macs.easelsA)
        macs.clockA.advance(by: 10); macs.syncA.poll()
        let easels = macs.bundle.appendingPathComponent(SettingsSync.easelsName)
        expect(!FileManager.default.fileExists(atPath: easels.appendingPathComponent(easel.id.uuidString + ".json").path)
               && !FileManager.default.fileExists(atPath: easels.appendingPathComponent(easel.id.uuidString).path),
               "the next bundle leaves a deleted easel's file and pictures out of the sync folder")
    }

    /// An older Cra writes a manifest without `easels`: its easels are unknown, not deleted.
    @MainActor
    private static func syncLeavesEaselsAloneForAnOlderCrasBundle() {
        let (easel, pictures) = pictured("Kept")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let file = macs.easelsB.appendingPathComponent(easel.id.uuidString + ".json")
        let before = try? Data(contentsOf: file)
        guard var old = macs.manifest else { return expect(false, "the first Mac wrote a manifest") }
        old.easels = nil
        old.device = "Old"; old.deviceID = "old"; old.id = UUID()
        old.writtenAt = macs.clockB.now.addingTimeInterval(5)
        macs.write(old)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(macs.syncB.otherDevices.contains("Old"), "the older Cra's bundle is applied")
        expect(before != nil && (try? Data(contentsOf: file)) == before, "and leaves this Mac's easels as they were")
        expect(macs.manifest?.easels?["Easels/\(easel.id.uuidString).json"] != nil, "this Mac's next bundle puts its easels back")
    }

    /// A bundle applies whole: a sidebar row `easel://<id>` never arrives before its easel.
    @MainActor
    private static func syncHoldsABundleWhileAnEaselArrives() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Arriving")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        let tab = macs.a.createTab(url: easel.url, title: easel.title)
        let picture = pictures.keys.first!
        macs.syncB.downloadStatus = { $0.lastPathComponent == picture ? .notDownloaded : nil }
        macs.syncAToB()
        expect(!macs.b.document.items.contains { $0.id == tab.id } && loadEasel(easel.id, in: macs.easelsB) == nil,
               "while a picture is still downloading, neither the easel nor the sidebar is applied")
        macs.syncB.downloadStatus = { _ in nil }
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(macs.b.document.items.contains { $0.id == tab.id } && loadEasel(easel.id, in: macs.easelsB) == easel,
               "once it has arrived, both are")
    }

    /// Import… adds and overwrites easels, and removes none: the export may come from a Mac that never had them.
    @MainActor
    private static func importNeverDeletesAnEasel() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-import-easels-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let exported = dir.appendingPathComponent("export", isDirectory: true)
        let clock = ManualScheduler()
        let (easel, pictures) = pictured("Exported")
        saveEasel(easel, pictures: pictures, in: easelsA)
        let syncA = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easelsA)
        syncA.runPictures = picturesInPlace
        expect(answer { syncA.export(to: exported, done: $0) } == .some(nil), "the first Mac exports")
        let onlyHere = Easel(title: "Only on this Mac")
        saveEasel(onlyHere, in: easelsB)
        var older = easel
        older.title = "An older copy"
        saveEasel(older, in: easelsB)
        let syncB = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "MacBook", deviceID: "macbook", easels: easelsB)
        syncB.runPictures = picturesInPlace
        expect(answer { syncB.importBundle(from: exported, done: $0) } == .some(nil), "the second Mac imports it")
        expect(loadEasel(easel.id, in: easelsB) == easel, "Import… takes the exported easel over this Mac's copy")
        expect(loadEasel(onlyHere.id, in: easelsB) == onlyHere, "and keeps an easel the export lacks")
        let bak = (try? Data(contentsOf: easelsB.appendingPathComponent(easel.id.uuidString + ".json.bak")))
            .flatMap { try? JSONDecoder().decode(Easel.self, from: $0) }
        expect(bak == older, "and keeps the copy it replaced as .bak, as a save does")
    }

    /// The Mac that updated Cra second took the first Mac's bundle on a Cra without easel sync. Its first look
    /// wrote a bundle without them, and the first Mac read that as every easel deleted.
    @MainActor
    private static func syncKeepsTheEaselsOfTheMacThatUpdatedFirst() {
        let (easel, pictures) = pictured("Made on the Mac updated first")
        let macs = EaselMacs([(easel, pictures)], olderSecond: true)
        defer { macs.done() }
        macs.clockB.advance(by: 10); macs.syncB.poll()
        macs.clockA.advance(by: 20); macs.syncA.poll()
        expect(loadEasel(easel.id, in: macs.easelsA) == easel, "the first Mac keeps its easel when the second updates")
    }

    /// An older Cra that opens a synced `easel://` row saves a blank easel under its id. After the update,
    /// the other Mac's real easel replaces it, never the other way round.
    @MainActor
    private static func syncTakesTheRealEaselOverABlankCopy() {
        let (easel, pictures) = pictured("The real one")
        let macs = EaselMacs([(easel, pictures)], olderSecond: true)
        defer { macs.done() }
        saveEasel(Easel(id: easel.id), in: macs.easelsB)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        macs.syncAToB()
        expect(loadEasel(easel.id, in: macs.easelsB) == easel, "the second Mac's blank copy gives way to the real easel")
    }

    /// With no history to merge against (Import, Use That Sidebar, a bundle an older Cra wrote last), a blank
    /// copy of an easel never replaces the real one here.
    @MainActor
    private static func importKeepsARealEaselOverABlankCopy() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-import-blank-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let exported = dir.appendingPathComponent("export", isDirectory: true)
        let clock = ManualScheduler()
        let (easel, pictures) = pictured("Real on this Mac")
        saveEasel(Easel(id: easel.id), in: easelsA)
        saveEasel(easel, pictures: pictures, in: easelsB)
        let syncA = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "Studio", deviceID: "studio", easels: easelsA)
        syncA.runPictures = picturesInPlace
        expect(answer { syncA.export(to: exported, done: $0) } == .some(nil), "the first Mac exports its blank copy")
        let syncB = SettingsSyncService(store: SidebarStore(clock: clock), clock: clock, device: "MacBook", deviceID: "macbook", easels: easelsB)
        syncB.runPictures = picturesInPlace
        _ = answer { syncB.importBundle(from: exported, done: $0) }
        expect(loadEasel(easel.id, in: easelsB) == easel, "Import… leaves the real easel in place of the blank copy")
    }

    /// A file the writer's own manifest names goes from the folder after it looked: it writes it again after a minute.
    @MainActor
    private static func syncPutsBackAnEaselFileGoneFromTheFolder() {
        let (easel, pictures) = pictured("Gone from the folder")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        macs.clockA.advance(by: 1); macs.syncA.poll()
        let file = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString).json")
        try? FileManager.default.removeItem(at: file)
        for _ in 0..<4 { macs.clockA.advance(by: 30) }
        expect(FileManager.default.fileExists(atPath: file.path), "the writing Mac puts the easel's file back")
    }

    /// An easel file this Mac can't read at the moment (a save landing mid-read, or bytes it can't decode) is
    /// not left out of the bundle: the other Mac would delete it.
    @MainActor
    private static func syncNeverSendsAnUnreadableEaselAsDeleted() {
        let (easel, pictures) = pictured("Read mid-save")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        try? Data("{ half a save".utf8).write(to: macs.easelsA.appendingPathComponent(easel.id.uuidString + ".json"), options: .atomic)
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.syncAToB()
        expect(loadEasel(easel.id, in: macs.easelsB) == easel, "the other Mac keeps the easel")
    }

    /// The second Mac, still on an older Cra, took the first Mac's bundle and wrote one of its own while the first
    /// slept, then updated. Its bundle names no parent it had easels for, so the first Mac deletes nothing.
    @MainActor
    private static func syncKeepsTheEaselsOfTheMacThatUpdatedFirstAfterTheOtherWroteOnAnOlderCra() {
        let (easel, pictures) = pictured("Made on the Mac updated first")
        let macs = EaselMacs([(easel, pictures)], olderSecond: true)
        defer { macs.done() }
        guard var older = macs.manifest, let first = older.id else { return expect(false, "the first Mac wrote a manifest") }
        older.easels = nil
        older.device = "MacBook"; older.deviceID = "macbook"; older.id = UUID(); older.parentIDs = [first]
        older.writtenAt = older.writtenAt.addingTimeInterval(5)
        macs.write(older)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        macs.clockA.advance(by: 20); macs.syncA.poll()
        expect(loadEasel(easel.id, in: macs.easelsA) == easel, "the first Mac keeps its easel")
    }

    /// An easel file this Mac can't decode at launch still goes up as the copy the folder has, which the
    /// other Mac's base has too: it is never sent as deleted.
    @MainActor
    private static func syncNeverSendsAnUnreadableEaselAsDeletedAfterARelaunch() {
        let (easel, pictures) = pictured("Undecodable after a relaunch")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let relaunched = relaunchWithAnUnreadableEasel(easel, macs)
        defer { relaunched.disable() }
        macs.clockB.advance(by: 30); macs.syncB.poll()
        expect(loadEasel(easel.id, in: macs.easelsB) == easel, "the other Mac keeps the easel")
    }

    /// No copy to send in its place: the Mac writes nothing and Settings names the file.
    @MainActor
    private static func syncHoldsItsBundleWhileAnUnreadableEaselHasNoCopyToSend() {
        let (easel, pictures) = pictured("Undecodable, and gone from the folder")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let relaunched = relaunchWithAnUnreadableEasel(easel, macs, keepFolderCopy: false)
        defer { relaunched.disable() }
        macs.clockA.advance(by: 90)
        expect(relaunched.error?.contains(easel.id.uuidString + ".json") == true, "Settings names the easel file it can't read")
        expect(macs.manifest?.deviceID == "studio" && macs.manifest?.easels?["Easels/\(easel.id.uuidString).json"] != nil,
               "and the folder's bundle still names the easel")
    }

    // MARK: Links a peer plants in a shared sync folder

    /// A folder outside the sync folder, with a file and a subfolder in it, that a peer's link points at.
    private static func outsideFolder(in macs: EaselMacs) -> URL {
        let outside = macs.dir.appendingPathComponent("outside", isDirectory: true)
        try? FileManager.default.createDirectory(at: outside.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try? Data("keep".utf8).write(to: outside.appendingPathComponent("keep.txt"))
        try? Data("x".utf8).write(to: outside.appendingPathComponent("sub/x.txt"))
        return outside
    }

    /// A peer replaces the bundle's `Easels` with a link to a folder elsewhere: writes and prune never reach it.
    @MainActor
    private static func syncNeverFollowsALinkedEaselsFolder() {
        let macs = EaselMacs([pictured("Synced")])
        defer { macs.done() }
        let outside = outsideFolder(in: macs)
        let easels = macs.bundle.appendingPathComponent(SettingsSync.easelsName)
        try? FileManager.default.removeItem(at: easels)
        try? FileManager.default.createSymbolicLink(at: easels, withDestinationURL: outside)
        // The folder now lacks what the manifest names: the writing Mac writes its bundle again after a minute.
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.clockA.advance(by: 120)
        let left = (try? FileManager.default.subpathsOfDirectory(atPath: outside.path))?.sorted()
        expect(left == ["keep.txt", "sub", "sub/x.txt"], "the folder the link points at keeps its files and gets none (\(left ?? []))")
    }

    /// A peer replaces an easel's picture folder in the bundle with a link: no picture is written through it.
    @MainActor
    private static func syncWritesNoPictureThroughALinkedEaselFolder() {
        let (easel, pictures) = pictured("Its pictures relinked")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        let outside = outsideFolder(in: macs)
        let pictureFolder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(easel.id.uuidString)")
        try? FileManager.default.removeItem(at: pictureFolder)
        try? FileManager.default.createSymbolicLink(at: pictureFolder, withDestinationURL: outside)
        // The folder now lacks what the manifest names: the writing Mac writes its bundle again after a minute.
        _ = macs.a.createTab(url: "https://example.com/a-change-to-write")
        macs.clockA.advance(by: 120)
        let left = (try? FileManager.default.subpathsOfDirectory(atPath: outside.path))?.sorted()
        expect(left == ["keep.txt", "sub", "sub/x.txt"], "the folder the link points at gets no picture and loses nothing (\(left ?? []))")
    }

    /// A peer's bundle names a picture that is a link to a file elsewhere on this Mac, with that file's hash:
    /// it is never read through the link and copied in.
    @MainActor
    private static func syncNeverCopiesInALinkedPicture() {
        let macs = EaselMacs()
        defer { macs.done() }
        let secret = macs.dir.appendingPathComponent("secret.txt")
        let secretBytes = Data("a file of this Mac's".utf8)
        try? secretBytes.write(to: secret)
        let hash = { (data: Data) in SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
        let name = UUID().uuidString + ".png"
        let planted = Easel(title: "Planted", items: [Easel.Item(kind: .image(file: name), frame: .init(x: 0, y: 0, width: 10, height: 10))])
        let json = (try? JSONEncoder().encode(planted)) ?? Data()
        let folder = macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(planted.id.uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? json.write(to: macs.bundle.appendingPathComponent("\(SettingsSync.easelsName)/\(planted.id.uuidString).json"))
        try? FileManager.default.createSymbolicLink(at: folder.appendingPathComponent(name), withDestinationURL: secret)
        guard var m = macs.manifest else { return expect(false, "the first Mac wrote a manifest") }
        m.easels?["\(SettingsSync.easelsName)/\(planted.id.uuidString).json"] = hash(json)
        m.easels?["\(SettingsSync.easelsName)/\(planted.id.uuidString)/\(name)"] = hash(secretBytes)
        m.device = "Mini"; m.deviceID = "mini"; m.id = UUID()
        m.writtenAt = macs.clockB.now.addingTimeInterval(5)
        macs.write(m)
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(!FileManager.default.fileExists(atPath: macs.easelsB.appendingPathComponent("\(planted.id.uuidString)/\(name)").path),
               "the file the link points at is not copied into this Mac's easels")
    }

    /// Use That Sidebar that fails on an easel says so once: the question comes back only for a new bundle.
    @MainActor
    private static func useThatSidebarThatFailsAsksAgainOnlyForANewBundle() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-choice-\(UUID().uuidString)", isDirectory: true)
        let easelsA = dir.appendingPathComponent("a/Easels", isDirectory: true), easelsB = dir.appendingPathComponent("b/Easels", isDirectory: true)
        let root = dir.appendingPathComponent("sync", isDirectory: true)
        try? FileManager.default.createDirectory(at: easelsB, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: easelsB.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: easelsB.path)
            try? FileManager.default.removeItem(at: dir)
        }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let (easel, pictures) = pictured("Can't be saved on the second Mac")
        saveEasel(easel, pictures: pictures, in: easelsA)
        let a = SidebarStore(clock: clockA)
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio", easels: easelsA)
        let syncB = SettingsSyncService(store: SidebarStore(clock: clockB), clock: clockB, device: "MacBook", deviceID: "macbook", easels: easelsB)
        syncA.runPictures = picturesInPlace
        syncB.runPictures = picturesInPlace
        defer { syncA.disable(); syncB.disable() }
        expect(syncA.enable(folder: root) == .synced, "the first Mac syncs through a folder")
        guard case .bundleFound = syncB.enable(folder: root) else { return expect(false, "the second Mac is asked once") }
        syncB.useRemote()
        clockB.advance(by: 30)
        expect(syncB.pendingChoice == nil && syncB.error != nil, "a failed Use That Sidebar shows its error and doesn't ask again")
        clockA.advance(by: 10)
        _ = a.createTab(url: "https://example.com/a-later-bundle")
        syncA.poll()
        clockB.advance(by: 30)
        expect(syncB.pendingChoice != nil, "a later bundle from the other Mac asks again")
    }

    /// The first Mac relaunched with `easel`'s file undecodable, after a few writes so each Mac's history and
    /// sync.json are on disk, and one look.
    @MainActor
    private static func relaunchWithAnUnreadableEasel(_ easel: Easel, _ macs: EaselMacs, keepFolderCopy: Bool = true) -> SettingsSyncService {
        _ = macs.a.createTab(url: "https://example.com/one"); macs.syncAToB()
        macs.syncB.flushSaves()
        _ = macs.a.createTab(url: "https://example.com/two"); macs.clockA.advance(by: 10); macs.syncA.poll()
        macs.syncA.flushSaves()
        try? Data("{ not an easel".utf8).write(to: macs.easelsA.appendingPathComponent(easel.id.uuidString + ".json"), options: .atomic)
        if !keepFolderCopy { try? FileManager.default.removeItem(at: macs.bundle.appendingPathComponent("Easels/\(easel.id.uuidString).json")) }
        // Quit: the first Mac's service stops, and its sync.json and history stay as it saved them.
        let saved = ["sync.json", "sync-history.json"].map { (AppPaths.file($0), try? Data(contentsOf: AppPaths.file($0))) }
        macs.syncA.disable()
        for (url, data) in saved { try? data?.write(to: url) }
        let relaunched = SettingsSyncService(store: macs.a, clock: macs.clockA, device: "Studio", deviceID: "studio", easels: macs.easelsA)
        relaunched.runPictures = picturesInPlace
        relaunched.start()
        _ = macs.a.createTab(url: "https://example.com/three")
        macs.clockA.advance(by: 30)
        return relaunched
    }

    /// An easel this Mac can't save leaves the bundle untaken, and Settings says why rather than showing sync as fine.
    @MainActor
    private static func syncSaysWhenAnEaselCannotBeSaved() {
        let macs = EaselMacs()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: macs.easelsB.path)
            macs.done()
        }
        try? FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: macs.easelsB.path)
        let (easel, pictures) = pictured("Can't be saved")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.syncAToB()
        expect(macs.syncB.error != nil, "sync on the second Mac reports the easel it couldn't save")
        let exported = macs.dir.appendingPathComponent("export", isDirectory: true)
        expect(answer { macs.syncA.export(to: exported, done: $0) } == .some(nil), "the first Mac exports")
        expect(answer { macs.syncB.importBundle(from: exported, done: $0) }??.isEmpty == false, "Import… reports the easels it couldn't save")
    }

    /// A manifest path that names no easel file or picture is never read or written, here or in the folder.
    @MainActor
    private static func syncNeverTouchesABadEaselPath() {
        let macs = EaselMacs([pictured("Safe")])
        defer { macs.done() }
        let planted = Data("not an easel".utf8)
        let target = macs.bundle.appendingPathComponent("escape.json")
        try? planted.write(to: target)
        guard var bad = macs.manifest else { return expect(false, "the first Mac wrote a manifest") }
        bad.easels?["Easels/../escape.json"] = SHA256.hash(data: planted).map { String(format: "%02x", $0) }.joined()
        bad.device = "Mini"; bad.deviceID = "mini"; bad.id = UUID()
        bad.writtenAt = macs.clockB.now.addingTimeInterval(5)
        macs.write(bad)
        let reads = macs.syncB.easelReads
        macs.clockB.advance(by: 10); macs.syncB.poll()
        expect(!macs.syncB.otherDevices.contains("Mini"), "a manifest naming a path outside the easels is not applied")
        expect(macs.syncB.easelReads == reads, "and the path is never read")
        expect(!FileManager.default.fileExists(atPath: macs.easelsB.deletingLastPathComponent().appendingPathComponent("escape.json").path),
               "nothing is written outside this Mac's easel folder")
        for _ in 0..<25 { macs.clockB.advance(by: 30) }
        expect(macs.manifest?.deviceID == "macbook" && macs.manifest?.easels?.keys.allSatisfy { SettingsSync.easelPath($0) != nil } == true,
               "the Mac puts the folder right with a bundle naming easel paths only")
        expect((try? Data(contentsOf: target)) == planted, "and leaves the file the bad path named as it was")
    }

    /// An easel saved here goes up a few seconds later, like a sidebar change: no easel code calls sync. The
    /// watcher on the easel folder reports the save (`easelFolderWatcherReportsASave`).
    @MainActor
    private static func syncWritesSoonAfterAnEaselChange() {
        let macs = EaselMacs()
        defer { macs.done() }
        let (easel, pictures) = pictured("Made after sync was on")
        saveEasel(easel, pictures: pictures, in: macs.easelsA)
        macs.syncA.changedHere()
        macs.clockA.advance(by: SettingsSync.writeSoonDelay)
        expect(macs.manifest?.easels?["Easels/\(easel.id.uuidString).json"] != nil, "an easel saved here goes up 3 s later, before the next look")
    }

    /// The watcher sync puts on the easel folder reports a save in it. It waits on the kernel's event, not on the
    /// app's clock; the bound only ends a run in which the event never comes.
    @MainActor
    private static func easelFolderWatcherReportsASave() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-easel-watch-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let reported = DispatchSemaphore(value: 0)
        let watcher = SettingsSyncService.watch(folder, on: DispatchQueue(label: "easel-watch-test")) { reported.signal() }
        defer { watcher?.cancel() }
        saveEasel(Easel(title: "Saved while watched"), in: folder)
        expect(reported.wait(timeout: .now() + 30) == .success, "a save in the easel folder is reported")
    }

    /// An idle look reads, hashes and decodes no easel or picture, on the Mac that wrote and on the one that applied.
    @MainActor
    private static func syncLooksWithoutReadingAnIdleEasel() {
        let macs = EaselMacs([pictured("One"), pictured("Two")])
        defer { macs.done() }
        macs.syncA.poll(); macs.syncB.poll()
        let (readsA, decodesA) = (macs.syncA.easelReads, macs.syncA.easelDecodes)
        let (readsB, decodesB) = (macs.syncB.easelReads, macs.syncB.easelDecodes)
        for _ in 0..<3 { macs.clockA.advance(by: 30); macs.clockB.advance(by: 30) }
        expect(macs.syncA.easelReads == readsA && macs.syncA.easelDecodes == decodesA,
               "an idle look on the writing Mac reads no easel (\(macs.syncA.easelReads - readsA) reads, \(macs.syncA.easelDecodes - decodesA) decodes)")
        expect(macs.syncB.easelReads == readsB && macs.syncB.easelDecodes == decodesB,
               "nor on the Mac that applied it (\(macs.syncB.easelReads - readsB) reads, \(macs.syncB.easelDecodes - decodesB) decodes)")
    }

    /// An easel open in a tab is up to 0.4 s ahead of its file: the change goes onto its canvas, which saves it.
    @MainActor
    private static func syncChangesAnOpenEaselOnItsCanvas() {
        let (easel, pictures) = pictured("Open in a tab")
        let macs = EaselMacs([(easel, pictures)])
        defer { macs.done() }
        var canvas = easel
        macs.syncB.changeOpenEasel = { id, change in
            guard id == easel.id else { return false }
            if let changed = change(canvas) { canvas = changed }
            return true
        }
        var onA = easel
        onA.title = "Renamed on the other Mac"
        saveEasel(onA, in: macs.easelsA)
        let file = macs.easelsB.appendingPathComponent(easel.id.uuidString + ".json")
        let before = try? Data(contentsOf: file)
        macs.syncAToB()
        expect(canvas.title == "Renamed on the other Mac", "an easel open in a tab takes the change on its canvas")
        expect(before != nil && (try? Data(contentsOf: file)) == before, "and sync writes no file for it: the canvas saves it")
    }

    // promise: #921
    /// The dead tab reported on X (27 Nov 2026): two tabs made into a split on one Mac while the other
    /// Mac looked at them. The merge gave each tab the other Mac's parent, Today, and kept the split with
    /// no panes: a row with only a close button that did nothing, synced to every Mac.
    @MainActor
    private static func syncKeepsASplitMadeWhileTheOtherMacLooked() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clockA = ManualScheduler(), clockB = ManualScheduler(now: clockA.now)
        let a = AppComposition(clock: clockA).store
        let first = a.createTab(url: "https://codepen.io/vscode", title: "VS Code Extension – CodePen")
        let second = a.createTab(url: "https://codepen.io/mcp", title: "MCP – CodePen")
        let syncA = SettingsSyncService(store: a, clock: clockA, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "split sync: the first Mac writes its bundle")
        let b = SidebarStore(clock: clockB)
        let syncB = SettingsSyncService(store: b, clock: clockB, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound = syncB.enable(folder: folder) else { return expect(false, "split sync: the second Mac finds the bundle") }
        syncB.useRemote()
        expect(b.item(first.id) != nil && b.item(second.id) != nil, "split sync: both Macs have both tabs")

        // The second Mac looks at both tabs and writes; the first, not having looked yet, splits them.
        clockB.advance(by: 10)
        b.selectTab(first.id)
        b.selectTab(second.id)
        syncB.poll()
        clockA.advance(by: 20)
        guard let split = a.createSplit(with: [first.id, second.id]) else { return expect(false, "split sync: the split is made") }
        syncA.poll()
        syncB.poll()
        for (mac, store) in [("first", a), ("second", b)] {
            expect(store.item(split.id)?.children == [first.id, second.id],
                   "split sync: the split keeps both its panes on the \(mac) Mac, got \(store.item(split.id)?.children.count ?? -1)")
            expect(store.item(first.id)?.parentID == split.id && store.item(second.id)?.parentID == split.id,
                   "split sync: both tabs are in the split on the \(mac) Mac")
            expect(store.document.items.allSatisfy { !$0.isSplit || $0.children.count >= 2 }, "split sync: no split without panes on the \(mac) Mac")
            expect(store.integrityProblems().isEmpty, "split sync: the \(mac) Mac's sidebar is sound: \(store.integrityProblems())")
        }
        syncA.disable()
        syncB.disable()
    }

    // promise: #921
    /// A split with no panes, or one, as a Cra before the fix synced to every Mac: it goes when the
    /// sidebar loads or a bundle is applied, its pane in its place, so the row that could not be closed
    /// is gone.
    @MainActor
    private static func thinSplitsGoOnLoad() {
        let source = AppComposition(clock: ManualScheduler()).store
        _ = source.createTab(url: "https://codepen.io/before", title: "Before")
        let lone = source.createTab(url: "https://codepen.io/lone", title: "Lone")
        _ = source.createTab(url: "https://codepen.io/after", title: "After")
        let today = source.focusedSpace.todayContainerID
        let listed = source.item(today)?.children ?? []
        var doc = source.document
        var empty = SidebarItem.split(parent: today)
        var single = SidebarItem.split(parent: today)
        single.children = [lone.id]
        empty.children = []
        doc.items = doc.items.map { it in
            var it = it
            if it.id == lone.id { it.parentID = single.id }
            // Where the lone tab was, its split, and an empty one after it.
            if it.id == today { it.children = it.children.flatMap { $0 == lone.id ? [single.id, empty.id] : [$0] } }
            return it
        } + [empty, single]

        let synced = SidebarStore(clock: ManualScheduler())
        synced.replace(document: doc)
        expect(synced.item(empty.id) == nil && synced.item(single.id) == nil, "thin splits: an applied bundle's splits without two panes go")
        expect(synced.item(today)?.children == listed, "thin splits: the lone pane takes its split's place")
        expect(synced.item(lone.id)?.parentID == today && synced.integrityProblems().isEmpty, "thin splits: the sidebar is sound after a bundle: \(synced.integrityProblems())")

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(doc).write(to: AppPaths.file("sidebar.json"))
        let launched = SidebarStore(clock: ManualScheduler())
        expect(launched.item(empty.id) == nil && launched.item(single.id) == nil, "thin splits: a saved sidebar's splits without two panes go at launch")
        expect(launched.item(today)?.children == listed, "thin splits: at launch the lone pane takes its split's place")
        expect(launched.integrityProblems().isEmpty, "thin splits: the sidebar is sound after a launch")
    }

    /// A Blank Window is one Mac's window: its sidebar never goes to the other Mac, and a bundle
    /// from the other Mac leaves this one's Blank Windows and their tabs alone.
    @MainActor
    private static func syncLeavesBlankWindowsOnTheirMac() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("cra-sync-blank-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clock = ManualScheduler()
        let a = SidebarStore(clock: clock)
        let blankA = a.addBlankWindow(frame: nil).id
        _ = a.createTab(url: "https://example.com/studio-blank", window: blankA)
        let syncA = SettingsSyncService(store: a, clock: clock, device: "Studio", deviceID: "studio")
        expect(syncA.enable(folder: folder) == .synced, "the first Mac writes its bundle")

        let b = SidebarStore(clock: clock)
        let blankB = b.addBlankWindow(frame: nil).id
        let ownB = b.focusedSpaceID(window: blankB)
        let tabB = b.createTab(url: "https://example.com/macbook-blank", window: blankB)
        let syncB = SettingsSyncService(store: b, clock: clock, device: "MacBook", deviceID: "macbook")
        guard case .bundleFound(let found) = syncB.enable(folder: folder) else { return expect(false, "the second Mac finds the bundle") }
        expect(found.spaces == a.orderedSpaces.count && found.tabs == a.document.items.filter(\.isTab).count - 1,
               "the question counts only the first Mac's spaces and their tabs")
        syncB.useRemote()
        expect(b.orderedSpaces.map(\.id) == a.orderedSpaces.map(\.id), "the other Mac's Blank Window is no space here")
        expect(!b.document.items.contains { $0.tab?.url == "https://example.com/studio-blank" }, "nor are its tabs")
        expect(b.isBlank(window: blankB) && b.space(ownB) != nil && b.spaceID(ofItem: tabB.id) == ownB,
               "this Mac's Blank Window keeps its sidebar and its tab")
        expect(b.integrityProblems().isEmpty, "the sidebar stays sound")
        syncA.disable(); syncB.disable()
    }

    // promise: #220
    /// Arc's Blank Window (⌃⌘N): a sidebar of its own in the normal profile, in no space list,
    /// saved and restored with the window, and gone with its tabs when the window closes.
    @MainActor
    private static func blankWindows() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.createSpace(title: "Blank Home", emoji: "🏠").id
        let main = store.activeWindowID
        let spaceTab = store.createTab(url: "https://example.com/space-tab", in: home, window: main)
        let blank = store.addBlankWindow(frame: nil).id
        let own = store.focusedSpaceID(window: blank)
        expect(store.isBlank(window: blank) && store.isStandalone(window: blank) && !store.window(blank).isIncognito,
               "a Blank Window is neither a normal window nor incognito")
        expect(store.space(own)?.title == "This Window" && !store.orderedSpaces.contains { $0.id == own }
               && store.pagedSpaces(window: blank).map(\.id) == [own], "its sidebar, This Window, is in no space list")
        let tab = store.createTab(url: "https://example.com/blank-tab", window: blank)
        expect(store.spaceID(ofItem: tab.id) == own && !store.isIncognito(item: tab.id) && store.profilePath(item: tab.id) == nil,
               "a tab opened there is the window's own, in the Default profile")
        expect(store.profileTabs(window: blank).map(\.id) == [tab.id] && !store.profileTabs(window: main).contains { $0.id == tab.id },
               "its command bar offers only its tabs, and other windows' never offer them")
        store.selectTab(spaceTab.id, window: blank)
        store.focusSpace(home, window: blank)
        expect(store.selectedTabID(window: blank) == tab.id && store.focusedSpaceID(window: blank) == own,
               "a space's tab doesn't open in it, and it doesn't switch to a space")
        let blankSpace = store.space(own)!
        store.moveItem(tab.id, to: blankSpace.pinnedContainerID, index: 0)
        store.addToFavorites(tab.id)
        expect(store.item(tab.id)?.parentID == blankSpace.todayContainerID, "nothing goes into favorites or pinned there")
        store.activeWindowID = blank
        expect(store.lastNormalWindowID == main, "links from other apps keep going to the normal window")
        store.activeWindowID = main

        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.isBlank(window: blank) && reloaded.selectedTabID(window: blank) == tab.id
               && !reloaded.orderedSpaces.contains { $0.id == own }, "a relaunch brings it back with its tabs, still out of the space list")
        expect(reloaded.integrityProblems().isEmpty, "the reloaded sidebar is sound")

        let archived = store.archive.count
        store.removeWindow(blank)
        expect(store.item(tab.id) == nil && store.space(own) == nil && store.archive.count == archived,
               "closing it takes its tabs, as in Arc (nothing goes to the Archive)")
        expect(store.item(spaceTab.id) != nil && store.integrityProblems().isEmpty, "and leaves the spaces as they were")
        store.saveAll()
    }

    // promise: #220
    /// A Blank Window's space whose window is missing from windows.json goes at launch rather
    /// than turning into a space of the sidebar.
    @MainActor
    private static func blankWindowWithoutItsWindow() {
        let store = AppComposition(clock: ManualScheduler()).store
        let blank = store.addBlankWindow(frame: nil).id
        let own = store.focusedSpaceID(window: blank)
        let tab = store.createTab(url: "https://example.com/orphan-blank", window: blank)
        store.prefs.windows.removeAll { $0.id == blank }
        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.space(own) == nil && reloaded.item(tab.id) == nil && !reloaded.spaceOrder.contains(own),
               "an orphaned Blank Window space goes with its tabs")
        expect(reloaded.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #219
    /// A tab dragged out of every window moves into a new Blank Window (Arc 1.172): it leaves its
    /// space, opens there, and the window it left shows no tab. "Move to…" sends it to a space.
    @MainActor
    private static func tornOffTabMovesToABlankWindow() {
        let store = AppComposition(clock: ManualScheduler()).store
        let home = store.createSpace(title: "Tear Home", emoji: "🏠").id
        let main = store.activeWindowID
        let stays = store.createTab(url: "https://example.com/stays", in: home, window: main)
        let torn = store.createTab(url: "https://example.com/torn", in: home, window: main)
        let pinned = store.createTab(url: "https://example.com/pinned", in: home, pinned: true, select: false, window: main)
        expect(store.selectedTabID(window: main) == torn.id, "the dragged tab is open")
        let blank = store.addBlankWindow(frame: nil).id
        let own = store.focusedSpaceID(window: blank)
        store.moveToBlankWindow(torn.id, window: blank)
        expect(store.spaceID(ofItem: torn.id) == own && store.selectedTabID(window: blank) == torn.id,
               "the tab moves into the new window and opens there")
        expect(!store.tabs(under: store.space(home)!.todayContainerID).contains { $0.id == torn.id }
               && store.selectedTabID(window: main) == nil, "it leaves its space, and its old window shows no tab")
        let second = store.addBlankWindow(frame: nil).id
        store.moveToBlankWindow(pinned.id, window: second)
        expect(store.spaceID(ofItem: pinned.id) == store.focusedSpaceID(window: second) && !store.isPinned(pinned.id),
               "a pinned tab tears off too, out of the pinned section")
        let folder = store.createFolder(named: "Stays put", in: store.space(home)!.pinnedContainerID, index: 0)
        store.moveToBlankWindow(folder.id, window: second)
        expect(store.spaceID(ofItem: folder.id) == home, "a folder doesn't")

        // Dropped on a Blank Window's sidebar from a window that has it open: it leaves that
        // window and opens in the Blank Window (Arc).
        store.selectTab(stays.id, window: main)
        store.moveItem(stays.id, to: store.space(store.focusedSpaceID(window: second))!.todayContainerID, index: 0)
        store.tookTab(stays.id, into: second)
        expect(store.selectedTabID(window: main) == nil && store.selectedTabID(window: second) == stays.id,
               "a tab dropped into a Blank Window from another window opens there and leaves the other window")

        // And back onto the normal window's list: it leaves the Blank Window and opens there.
        store.moveItem(stays.id, to: store.space(home)!.todayContainerID, index: 0)
        store.tookTab(stays.id, into: main)
        expect(store.selectedTabID(window: second) == nil && store.selectedTabID(window: main) == stays.id,
               "dragged back onto another window's sidebar, it moves into that window")
        // Two windows on one space both keep a tab open (#4): a drop within the space takes it from neither.
        let third = store.addWindow(spaceID: home, frame: nil).id
        store.selectTab(stays.id, window: third)
        store.tookTab(stays.id, into: third)
        expect(store.selectedTabID(window: main) == stays.id && store.selectedTabID(window: third) == stays.id,
               "a window on the same space keeps it open")
        store.removeWindow(third)

        // Arc 1.172's Move to…: the tabs go to the top of the space's Today, the window lets go of
        // the open one (AppDelegate opens it in the main window), and closing it leaves them there.
        let extra = store.createTab(url: "https://example.com/blank-second", window: blank)
        store.selectTab(torn.id, window: blank)
        let open = store.moveBlankWindowTabs(blank, toSpace: home)
        expect(open == torn.id && store.selectedTabID(window: blank) == nil
               && store.children(of: store.space(home)!.todayContainerID).prefix(2).map(\.id).sorted() == [torn.id, extra.id].sorted(),
               "Move to… puts the window's tabs at the top of the space and hands over its open tab")
        store.removeWindow(blank)
        expect(store.item(torn.id) != nil && store.item(extra.id) != nil && store.space(own) == nil,
               "and the Blank Window closing afterwards leaves them in the space")
        expect(store.item(stays.id) != nil && store.integrityProblems().isEmpty, "and the sidebar stays sound")
        store.removeWindow(second)
        store.saveAll()
    }

    // promise: #288
    /// A tab torn off a space on another profile keeps that profile (#288): in Arc the window it
    /// opens in stays with the space's profile and the page stays signed in. Cra put the Blank
    /// Window on Default, so BrowserManager closed the page and loaded it again signed out.
    @MainActor
    private static func tornOffTabKeepsItsProfile() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Torn Work")
        let sid = store.createSpace(title: "Work", emoji: "💼").id
        store.setProfile(work.id, forSpace: sid)
        let main = store.activeWindowID
        let torn = store.createTab(url: "https://example.com/signed-in", in: sid, window: main)
        let before = store.profilePath(item: torn.id)
        expect(before != nil, "the tab loads in the space's profile")

        let blank = store.addBlankWindow(frame: nil).id
        store.moveToBlankWindow(torn.id, window: blank)
        expect(store.spaceID(ofItem: torn.id) == store.focusedSpaceID(window: blank),
               "the torn-off tab is in the Blank Window")
        expect(store.profilePath(item: torn.id) == before,
               "and still in its space's profile, so its page isn't loaded again signed out")
        let next = store.createTab(url: "https://example.com/next", window: blank)
        expect(store.profilePath(item: next.id) == before, "a new tab in that window loads in the same profile")

        // From a space on Default it stays on Default.
        let home = store.createSpace(title: "Home", emoji: "🏠").id
        let plain = store.createTab(url: "https://example.com/plain", in: home, window: main)
        let second = store.addBlankWindow(frame: nil).id
        store.moveToBlankWindow(plain.id, window: second)
        expect(store.spaceID(ofItem: plain.id) == store.focusedSpaceID(window: second) && store.profilePath(item: plain.id) == nil,
               "a tab from a Default space stays on Default")
        store.removeWindow(blank)
        store.removeWindow(second)
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #257
    /// A page's "Open Link in Split View" (#257): the link opens in a new pane of the page's split, at its end since
    /// #1112 (Arc), as the open pane; a split of four panes takes no more.
    @MainActor
    private static func openLinkInSplit() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Link Split", emoji: "🔗").id
        let main = store.activeWindowID
        let today = store.space(sid)!.todayContainerID
        let list = store.createTab(url: "https://example.com/list", in: sid, window: main)
        let entry = store.openLinkInSplit("https://example.com/entry-1", from: list.id, window: main)
        let split = store.splitContaining(list.id)
        expect(entry != nil && split != nil && store.paneTabIDs(for: list.id) == [list.id, entry!.id],
               "from a lone tab the link opens in a split beside it, the page on the left")
        expect(store.item(entry!.id)?.tab?.url == "https://example.com/entry-1" && store.selectedTabID(window: main) == entry!.id,
               "the new pane loads the link and is the open one")
        expect(store.children(of: today).map(\.id) == [split!.id], "the split takes the tab's place in Today")

        let second = store.openLinkInSplit("https://example.com/entry-2", from: list.id, window: main)!
        expect(store.paneTabIDs(for: list.id) == [list.id, entry!.id, second.id],
               "from a pane of a split the link joins it at the end, as in Arc (#1112)")
        let third = store.openLinkInSplit("https://example.com/entry-3", from: entry!.id, window: main)!
        expect(store.paneTabIDs(for: list.id) == [list.id, entry!.id, second.id, third.id], "up to four panes")
        expect(store.openLinkInSplit("https://example.com/entry-4", from: list.id, window: main) == nil
               && store.paneTabIDs(for: list.id).count == 4 && store.selectedTabID(window: main) == third.id,
               "a fifth is refused and nothing changes (the window says Cannot Add New Pane)")

        let pinned = store.createTab(url: "https://example.com/pinned-list", in: sid, pinned: true, window: main)
        let fromPinned = store.openLinkInSplit("https://example.com/pinned-entry", from: pinned.id, window: main)!
        expect(store.isPinned(pinned.id) && store.splitContaining(pinned.id) == nil && store.splitContaining(fromPinned.id) != nil
               && !store.isPinned(fromPinned.id) && store.paneTabIDs(for: fromPinned.id).count == 2,
               "a pinned tab stays where it is: the split goes in Today with a copy of its page, as Add Split View does")
        expect(store.openLinkInSplit("https://example.com/x", from: UUID(), window: main) == nil, "no tab, no pane")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #1112
    /// Open Link in Split View (and ⌥-click) from the left pane of a split adds the link's pane at the end, as Arc does:
    /// Arc 1.175.0 measured 3 Dec 2026, a Blank Window with A | B, focus on A, A's link "Open Link in Split View" gave
    /// A | B | C. Cra put it right after A (A | C | B), so the order came out reversed against Arc (#1112, neoswallow).
    @MainActor
    private static func openLinkInSplitAddsAtTheEnd() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Link Split End", emoji: "🔗").id
        let main = store.activeWindowID
        let a = store.createTab(url: "https://example.com/a", in: sid, window: main)
        let b = store.openLinkInSplit("https://example.com/b", from: a.id, window: main)!
        expect(store.paneTabIDs(for: a.id) == [a.id, b.id], "from a lone tab the link opens beside it")
        let c = store.openLinkInSplit("https://example.com/c", from: a.id, window: main)!
        expect(store.paneTabIDs(for: a.id) == [a.id, b.id, c.id], "from the left pane the link goes at the end (Arc)")
        expect(store.selectedTabID(window: main) == c.id, "and is the open pane")
    }

    // promise: #498
    /// A split holds Arc's four panes on every path (#498): a tab let go on a full split's sidebar
    /// row stays where it was, and a pinned tab leaves no copy behind; a split with room still
    /// takes it.
    @MainActor
    private static func fullSplitTakesNoMorePanes() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Full Split", emoji: "🪟").id
        let main = store.activeWindowID
        let today = store.space(sid)!.todayContainerID
        let tabs = (1...4).map { store.createTab(url: "https://example.com/pane-\($0)", in: sid, window: main) }
        guard let split = store.createSplit(with: tabs.map(\.id)) else { return expect(false, "four tabs make a split") }
        let panes = store.children(of: split.id).map(\.id)
        expect(panes.count == SplitDropProposal.maximumPanes, "a split of four panes")

        let fifth = store.createTab(url: "https://example.com/fifth", in: sid, window: main)
        store.moveItem(fifth.id, to: split.id, index: nil)
        expect(store.children(of: split.id).map(\.id) == panes, "a fifth tab dropped on the split's row adds no pane")
        expect(store.item(fifth.id)?.parentID == today, "and stays in Today")

        let pinned = store.createTab(url: "https://example.com/pinned", in: sid, pinned: true, window: main)
        let count = store.children(of: split.id).count
        store.addToSplit(split.id, tabID: pinned.id, at: 0)
        expect(store.children(of: split.id).count == count && store.isPinned(pinned.id),
               "a pinned tab adds no copy of itself to a full split")

        store.archiveTab(panes[3], reason: .manual)
        store.moveItem(fifth.id, to: split.id, index: nil)
        expect(store.children(of: split.id).map(\.id) == Array(panes.prefix(3)) + [fifth.id], "with room again the split takes it")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    // promise: #273
    /// Back on a tab a link opened (#273): once its page has nothing behind it, the tab closes to
    /// the archive and the tab the link was clicked in shows again, as in Arc. Pages it went on to
    /// come first, and a tab with nowhere to return to keeps Back off. The link is saved with the
    /// tab (Arc's referrerID), as its page history is, so it outlasts a relaunch and ⇧⌘T.
    @MainActor
    private static func backToReferrer() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Back", emoji: "↩️").id
        let main = store.activeWindowID
        let source = store.createTab(url: "https://example.com/list", in: sid, window: main)
        let other = store.createTab(url: "https://example.com/other", in: sid, window: main)
        store.selectTab(source.id, window: main)
        let link = store.createTab(url: "https://example.com/post", in: sid, window: main, referrer: source.id)
        expect(store.backStep(link.id, canGoBack: true) == .history, "a page with history goes back in it first")
        expect(store.backStep(link.id, canGoBack: false) == .close(returnTo: source.id),
               "on the page the link opened, Back is on and returns to the tab the link came from")
        expect(store.backStep(source.id, canGoBack: false) == .none && store.backStep(other.id, canGoBack: false) == .none,
               "a tab no link opened has nothing to go back to")
        store.closeToReferrer(link.id, referrer: source.id, window: main)
        expect(store.item(link.id) == nil && store.archive.first?.id == link.id && store.archive.first?.reason == .manual,
               "the tab goes to the archive, as ⌘W, so ⇧⌘T brings it back")
        expect(store.selectedTabID(window: main) == source.id, "and the tab the link came from is the one shown")

        // Its own tab gone: from a third tab, opened from the link's tab before it closed.
        let second = store.createTab(url: "https://example.com/post-2", in: sid, window: main, referrer: source.id)
        let third = store.createTab(url: "https://example.com/post-3", in: sid, window: main, referrer: second.id)
        store.archiveTab(second.id, reason: .manual)
        expect(store.backStep(third.id, canGoBack: false) == .none, "the tab it came from was closed: Back stays off")
        let restored = store.reopenLastArchived()
        expect(restored?.id == second.id && store.backStep(second.id, canGoBack: false) == .close(returnTo: source.id),
               "a tab ⇧⌘T brings back returns where it came from, as its history comes back with it")
        expect(store.backStep(third.id, canGoBack: false) == .close(returnTo: second.id), "and so does the tab opened from it")

        store.saveAll()
        let reloaded = AppComposition(clock: ManualScheduler()).store
        expect(reloaded.item(third.id)?.tab?.referrerID == second.id
               && reloaded.backStep(third.id, canGoBack: false) == .close(returnTo: second.id),
               "after a relaunch Back still returns to the tab the link came from (Arc saves referrerID)")

        let pinned = store.createTab(url: "https://example.com/pinned", in: sid, window: main, referrer: source.id)
        store.togglePinned(pinned.id)
        expect(store.isPinned(pinned.id) && store.backStep(pinned.id, canGoBack: false) == .none,
               "a link's tab once pinned stays: closing a pinned tab would reset its page")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// ⌘1…⌘9 go to sidebar items, not tabs (Arc: "Go to Sidebar Item N", X 17 Nov): a split
    /// favorite is one number and opens on the pane focused last, as a click on it does.
    @MainActor
    private static func numberedSidebarItems() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Numbers", emoji: "🔢").id
        let space = store.space(sid)!
        let x = store.createTab(url: "https://x.example/", in: sid, pinned: true, select: false, parent: space.favoritesContainerID, index: 0)
        let fb = store.createTab(url: "https://fb.example/", in: sid, pinned: true, select: false, parent: space.favoritesContainerID, index: 1)
        let tg = store.createTab(url: "https://tg.example/", in: sid, pinned: true, select: false, parent: space.favoritesContainerID, index: 2)
        let yt = store.createTab(url: "https://yt.example/", in: sid, pinned: true, select: false, parent: space.favoritesContainerID, index: 3)
        let favSplit = store.createSplit(with: [fb.id, tg.id], inPlace: true)!
        let a = store.createTab(url: "https://a.example/", in: sid, select: false, parent: space.todayContainerID, index: 0)
        let b = store.createTab(url: "https://b.example/", in: sid, select: false, parent: space.todayContainerID, index: 1)
        let c = store.createTab(url: "https://c.example/", in: sid, select: false, parent: space.todayContainerID, index: 2)
        _ = store.createSplit(with: [a.id, b.id])
        expect(store.children(of: space.favoritesContainerID).map(\.id) == [x.id, favSplit.id, yt.id], "set up: X, a split favorite, YouTube")
        expect(store.numberedTabs(in: sid) == [x.id, fb.id, yt.id, a.id, c.id], "a split takes one number, opening its first pane")
        store.selectTab(tg.id)
        expect(store.numberedTabs(in: sid) == [x.id, tg.id, yt.id, a.id, c.id], "and then the pane focused last")
    }

    @MainActor
    private static func collapsedShortcutTabs() {
        let store = AppComposition(clock: ManualScheduler()).store
        let space = store.createSpace(title: "Shortcuts", emoji: "📁")
        let folder = store.createFolder(named: "Folder", in: space.pinnedContainerID, index: 0)
        let inside = store.createTab(url: "https://inside.example", in: space.id, parent: folder.id)
        let pinned = store.createTab(url: "https://pin.example", in: space.id, parent: space.pinnedContainerID, index: 1)
        let today = store.createTab(url: "https://today.example", in: space.id)
        store.setExpanded(folder.id, true)
        expect(store.numberedTabs(in: space.id) == [inside.id, pinned.id, today.id], "expanded folder contents take shortcut positions")
        store.setExpanded(folder.id, false)
        expect(store.numberedTabs(in: space.id) == [pinned.id, today.id], "shortcuts skip hidden folder contents")
        expect(!store.recentTabs(in: space.id, limit: 5).contains(inside.id), "Control-Tab skips a hidden recent tab")
        store.togglePinnedCollapsed(space.id)
        store.selectTab(pinned.id)
        store.selectTab(today.id)
        final class Flag: @unchecked Sendable { var changed = false }
        let hidden = Flag()
        let count = withObservationTracking {
            store.visibleTabCount(in: space.id, upTo: 2)
        } onChange: { hidden.changed = true }
        store.items.notify(inside.id)
        expect(count == 2 && !hidden.changed, "counting a peeked pin and Today must not read hidden folder tabs")
        let other = store.addWindow(spaceID: space.id, frame: nil)
        expect(store.listedPinnedItems(in: space, window: other.id).isEmpty, "the new window has no peeked pin")
        expect(!store.recentTabsInAllSpaces(limit: 20, window: other.id).contains(pinned.id), "the all-spaces switcher skips pins hidden in its window")
        store.moveItem(today.id, to: folder.id, index: 0)
        expect(store.numberedTabs(in: space.id) == [today.id, pinned.id], "distinct open and peeked pins follow their branches in sidebar order")
        store.moveItem(pinned.id, to: space.pinnedContainerID, index: 0)
        expect(store.numberedTabs(in: space.id) == [pinned.id, today.id], "reordering the peek before the folder reverses the shortcut order")
        store.unpinTab(pinned.id)
        expect(store.listedPinnedItems(in: space).map(\.id) == [today.id], "a moved peek no longer counts as a pinned row")
    }

    /// Arc's Today tab menu: "Archive Tabs Below" archives every Today row under the one clicked.
    @MainActor
    private static func archiveTabsBelow() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Below", emoji: "⬇️").id
        let today = store.space(sid)!.todayContainerID
        let a = store.createTab(url: "https://a.example/", in: sid, select: false, parent: today, index: 0)
        let b = store.createTab(url: "https://b.example/", in: sid, select: false, parent: today, index: 1)
        let c = store.createTab(url: "https://c.example/", in: sid, select: false, parent: today, index: 2)
        let d = store.createTab(url: "https://d.example/", in: sid, select: false, parent: today, index: 3)
        let split = store.createSplit(with: [c.id, d.id])!
        let pinned = store.createTab(url: "https://p.example/", in: sid, pinned: true, select: false)
        expect(store.children(of: today).map(\.id) == [a.id, b.id, split.id], "set up: two tabs and a split in Today")
        store.archiveTabsBelow(a.id)
        expect(store.children(of: today).map(\.id) == [a.id], "the tabs and the split below it are archived")
        expect(Set(store.archive.prefix(3).compactMap(\.item.tab?.url)) == ["https://b.example/", "https://c.example/", "https://d.example/"],
               "and land in the archive")
        store.archiveTabsBelow(pinned.id)
        expect(store.item(pinned.id) != nil, "a pinned tab archives nothing below it (Arc offers it on Today tabs only)")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    // promise: #600
    /// Arc 1.173.1's Today tab menu has two ⌥ rows: Archive Tabs Above (under Archive Tabs Below)
    /// archives every Today row over the one clicked, Archive Other Tabs (under Archive Tab) every
    /// Today row but it. Pinned tabs and favorites stay.
    @MainActor
    private static func archiveTabsAboveAndOthers() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Above", emoji: "⬆️").id
        let today = store.space(sid)!.todayContainerID
        let a = store.createTab(url: "https://a.example/", in: sid, select: false, parent: today, index: 0)
        let b = store.createTab(url: "https://b.example/", in: sid, select: false, parent: today, index: 1)
        let c = store.createTab(url: "https://c.example/", in: sid, select: false, parent: today, index: 2)
        let d = store.createTab(url: "https://d.example/", in: sid, select: false, parent: today, index: 3)
        let e = store.createTab(url: "https://e.example/", in: sid, select: false, parent: today, index: 4)
        let split = store.createSplit(with: [a.id, b.id])!
        let pinned = store.createTab(url: "https://p.example/", in: sid, pinned: true, select: false)
        expect(store.children(of: today).map(\.id) == [split.id, c.id, d.id, e.id], "set up: a split and three tabs in Today")
        expect(store.hasTodayTabs(above: c.id) && !store.hasTodayTabs(above: split.id), "the split counts as a row above c, and nothing is above the split")
        store.archiveTabsAbove(d.id)
        expect(store.children(of: today).map(\.id) == [d.id, e.id], "Archive Tabs Above archives the split and the tab over it")
        expect(!store.hasTodayTabs(above: d.id) && store.hasTodayTabs(below: d.id), "nothing is above it now, one tab is below")
        store.archiveOtherTabs(e.id)
        expect(store.children(of: today).map(\.id) == [e.id] && store.item(pinned.id) != nil,
               "Archive Other Tabs leaves only it in Today, and the pinned tab")
        store.archiveTabsAbove(pinned.id)
        store.archiveOtherTabs(pinned.id)
        expect(store.item(pinned.id) != nil && store.children(of: today).map(\.id) == [e.id], "a pinned tab archives nothing")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    // promise: #600
    /// Arc 1.173.1's split menu: Change Icon… gives the split an emoji or a glyph, Reset Name and
    /// Icon takes the name and the icon away, and Duplicate keeps both.
    @MainActor
    private static func splitIconAndReset() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Icons", emoji: "🧩").id
        let a = store.createTab(url: "https://a.example/", in: sid, select: false)
        let b = store.createTab(url: "https://b.example/", in: sid, select: false)
        guard let split = store.createSplit(with: [a.id, b.id]) else { return expect(false, "the split is made") }
        store.setSplitIcon(split.id, .emoji("😀"))
        expect(store.item(split.id)?.split?.icon == .emoji("😀") && store.item(split.id)?.title == nil, "the split takes an emoji")
        store.rename(split.id, to: "Work")
        guard let twin = store.duplicateSplit(split.id) else { return expect(false, "the split duplicates") }
        expect(twin.split?.icon == .emoji("😀") && twin.title == "Work", "its copy keeps the icon and the name")
        store.setSplitIcon(split.id, .symbol("star.fill"))
        expect(store.item(split.id)?.split?.icon == .symbol("star.fill"), "a glyph replaces the emoji")
        store.resetSplitNameAndIcon(split.id)
        expect(store.item(split.id)?.split?.icon == SpaceIcon.none && store.item(split.id)?.title == nil,
               "Reset Name and Icon takes both away")
        store.setSplitIcon(a.id, .emoji("🙃"))
        expect(store.item(a.id)?.split == nil, "a tab takes no split icon")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    /// An incognito window's pages all load in one off-the-record context, whatever profile its
    /// space would name, so the space takes no profile; and Export into Folder can't carry its
    /// tabs into a saved space (#413).
    // promise: #413
    @MainActor
    private static func incognitoSpaceKeepsItsContext() {
        let store = AppComposition(clock: ManualScheduler()).store
        let work = store.createProfile(name: "Work")
        let home = store.createSpace(title: "Home", emoji: "🏠").id
        let incognito = store.addIncognitoWindow(frame: nil)
        let sid = incognito.focusedSpaceID!
        let secret = store.createTab(url: "https://example.com/secret", window: incognito.id)
        store.setProfile(work.id, forSpace: sid)
        expect(store.space(sid)?.profileID == nil, "an incognito space takes no profile")
        expect(store.exportSpace(sid, intoFolderIn: home) == nil, "an incognito space doesn't export into a saved space")
        expect(store.isIncognito(item: secret.id) && store.spaceID(ofItem: secret.id) == sid, "its tab stays in the incognito window")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    /// A new window, normal, incognito or Blank, opens with the sidebar as it was last hidden or shown,
    /// in any window (Arc's sidebarViewPreferences.sidebarMode, #644). The windows already open keep theirs.
    // promise: #644
    @MainActor
    private static func newWindowsTakeTheLastSidebarChoice() {
        let store = AppComposition(clock: ManualScheduler()).store
        let first = store.prefs.windows[0].id
        expect(store.addIncognitoWindow(frame: nil).sidebarVisible, "with no choice made, a new window shows its sidebar")
        store.chooseSidebar(visible: false, window: first)
        expect(!store.window(first).sidebarVisible, "the window hides its sidebar")
        let incognito = store.addIncognitoWindow(frame: nil)
        let normal = store.addWindow(spaceID: store.focusedSpaceID(window: first), frame: nil)
        let blank = store.addBlankWindow(frame: nil)
        expect([incognito, normal, blank].allSatisfy { !$0.sidebarVisible }, "new windows open with the sidebar hidden too")
        store.chooseSidebar(visible: true, window: normal.id)
        expect(store.addIncognitoWindow(frame: nil).sidebarVisible, "the choice made last counts, in whichever window")
        expect(!store.window(first).sidebarVisible && !store.window(incognito.id).sidebarVisible, "open windows keep their own")
    }

    /// Arc's Clear on Today ("Clear unselected Today tabs"): the tab on screen and a tab playing
    /// sound stay; a split stays whole with them.
    // promise: #406
    @MainActor
    private static func clearTodayKeepsSelectedAndPlaying() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Clear", emoji: "🧹").id
        let today = store.space(sid)!.todayContainerID
        let a = store.createTab(url: "https://a.example/", in: sid, select: false, parent: today, index: 0)
        let video = store.createTab(url: "https://video.example/", in: sid, select: false, parent: today, index: 1)
        let c = store.createTab(url: "https://c.example/", in: sid, select: false, parent: today, index: 2)
        let d = store.createTab(url: "https://d.example/", in: sid, select: false, parent: today, index: 3)
        let split = store.createSplit(with: [c.id, d.id])!
        let shown = store.createTab(url: "https://shown.example/", in: sid, parent: today, index: 3)
        expect(store.selectedTabID == shown.id, "set up: the last tab is on screen")
        store.clearToday(sid, playing: [video.id])
        expect(store.children(of: today).map(\.id) == [video.id, shown.id],
               "Clear keeps the tab on screen and the one playing sound, and archives the rest")
        expect(store.item(split.id) == nil && store.item(a.id) == nil, "the split and the idle tab are archived")

        let e = store.createTab(url: "https://e.example/", in: sid, select: false, parent: today, index: 2)
        let f = store.createTab(url: "https://f.example/", in: sid, select: false, parent: today, index: 3)
        let paneSplit = store.createSplit(with: [e.id, f.id])!
        store.selectTab(f.id)
        store.clearToday(sid, playing: [])
        expect(store.children(of: today).map(\.id) == [paneSplit.id], "a split with the selected pane stays whole")
        expect(store.integrityProblems().isEmpty, "the sidebar stays sound")
    }

    /// The Tabs menu's facts (#622) count tabs only up to what its rules need and stop at the first
    /// clearable Today row; each answer has to agree with the full lists they stand in for.
    // promise: #622
    @MainActor
    private static func tabsMenuCountsStopEarly() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Counts", emoji: "🔢").id
        let space = store.space(sid)!
        func agrees(_ label: String, playing: Set<UUID> = []) {
            let all = store.visibleTabs(in: sid).count
            for limit in 0...4 {
                expect(store.visibleTabCount(in: sid, upTo: limit) == min(all, limit), "\(label): \(limit) of \(all) tabs counted")
            }
            expect(store.todayHasClearable(sid, playing: playing) == !store.todayClearing(sid, playing: playing).isEmpty,
                   "\(label): Clear Today's answer is the full list's")
        }
        agrees("an empty space")
        let folder = store.createFolder(named: "Empty", in: space.todayContainerID, index: 0)
        agrees("a folder with no tabs")
        let pinned = store.createTab(url: "https://pinned.example/", in: sid, select: false, parent: folder.id, index: 0)
        agrees("one tab in a folder")
        let a = store.createTab(url: "https://a.example/", in: sid, select: false, parent: space.todayContainerID, index: 1)
        let b = store.createTab(url: "https://b.example/", in: sid, select: false, parent: space.todayContainerID, index: 2)
        let split = store.createSplit(with: [a.id, b.id])!
        agrees("a split after the folder")
        store.selectTab(b.id)
        agrees("the split's pane on screen")
        agrees("the folder's tab playing", playing: [pinned.id])
        let shown = store.createTab(url: "https://shown.example/", in: sid, parent: space.todayContainerID, index: 3)
        agrees("another tab on screen", playing: [pinned.id])
        expect(store.item(split.id) != nil && store.selectedTabID == shown.id, "set up: the split stays, the last tab is on screen")
        expect(store.visibleTabCount(in: UUID(), upTo: 2) == 0 && !store.todayHasClearable(UUID(), playing: []), "an unknown space has none")
    }

    /// Arc's Shortcuts list: Collapse All Folders / Expand All Folders, nested folders included.
    @MainActor
    private static func allFoldersExpanded() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Folders", emoji: "📁").id
        let pinned = store.space(sid)!.pinnedContainerID
        let outer = store.createFolder(named: "Outer", in: pinned)
        let inner = store.createFolder(named: "Inner", in: outer.id)
        let other = store.createSpace(title: "Other", emoji: "🗂️", focus: false).id
        let elsewhere = store.createFolder(named: "Elsewhere", in: store.space(other)!.pinnedContainerID)
        store.setExpanded(elsewhere.id, false)
        store.setAllFoldersExpanded(false, inSpace: sid)
        expect(!store.isExpanded(outer.id) && !store.isExpanded(inner.id), "every folder in the space closes, nested ones too")
        store.setAllFoldersExpanded(true, inSpace: sid)
        expect(store.isExpanded(outer.id) && store.isExpanded(inner.id), "and they all open again")
        expect(!store.isExpanded(elsewhere.id), "another space's folders stay as they were")
    }

    // promise: #1014
    /// With the pinned tabs collapsed into the space's name, a Today tab dropped on the name joins the pinned tabs, at
    /// the end, as Pin Tab puts it; picked tabs go in together, in their order, a split once. The section stays
    /// collapsed, and the open tab, pinned while open, isn't listed under the name until it comes on screen again
    /// (Arc 1.174.3, offline copy, 30 Nov 2026).
    @MainActor
    private static func dropOnCollapsedSpaceNamePins() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Pins", emoji: "📌").id
        let space = { store.space(sid)! }
        for p in ["p1", "p2"] { _ = store.createTab(url: "https://example.com/\(p)", in: sid, select: false, parent: space().pinnedContainerID) }
        let open = store.createTab(url: "https://example.com/open", in: sid, select: true).id
        let a = store.createTab(url: "https://example.com/a", in: sid, select: false).id
        let b = store.createTab(url: "https://example.com/b", in: sid, select: false).id
        let c = store.createTab(url: "https://example.com/c", in: sid, select: false).id
        store.togglePinnedCollapsed(sid)
        let pinnedIDs = { store.children(of: space().pinnedContainerID).map(\.id) }
        let pinned = pinnedIDs()

        store.pinDropped([open], in: sid)
        expect(pinnedIDs() == pinned + [open], "a Today tab dropped on the collapsed name is pinned last (#1014)")
        expect(store.isPinnedCollapsed(sid), "the pinned tabs stay collapsed")
        expect(store.listedPinnedItems(in: space()).isEmpty, "and the open tab, pinned while open, isn't listed under the name, as in Arc")
        let elsewhere = store.createTab(url: "https://example.com/elsewhere", in: sid, select: true).id
        store.selectTab(open)
        expect(store.listedPinnedItems(in: space()).map(\.id) == [open], "once it comes on screen again it is")
        store.selectTab(elsewhere)

        guard let split = store.createSplit(with: [b, c]) else { return expect(false, "a split of b and c") }
        store.pinDropped([a, b, c], in: sid)
        expect(pinnedIDs() == pinned + [open, a, split.id], "picked tabs pin together in order, a split once")
        expect(!store.children(of: space().todayContainerID).contains { [a, split.id].contains($0.id) }, "and leave Today")

        let other = store.createSpace(title: "Other", emoji: "🧭").id
        let stranger = store.createTab(url: "https://example.com/s", in: other, select: false).id
        store.pinDropped([stranger], in: sid)
        expect(store.spaceID(ofItem: stranger) == other && !store.isPinned(stranger), "another space's tab isn't taken")
    }

    // promise: #266
    /// Tabs let go on a folder's row go in at the top, in their order, and the folder stays as it
    /// was: Arc 1.172 (offline copy, real drag, 9 Nov 2026) saved a Today tab dropped on a closed
    /// folder as its first child and left the folder closed, the dropped tab, open, in sight under
    /// it. Cra added them at the bottom and opened the folder (#266).
    @MainActor
    private static func dropIntoFolderGoesOnTop() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Drops", emoji: "📁").id
        let folder = store.createFolder(named: "Links", in: store.space(sid)!.pinnedContainerID)
        let inside = ["a", "b", "c"].map { store.createTab(url: "https://example.com/\($0)", in: sid, select: false, parent: folder.id).id }
        store.setExpanded(folder.id, false)
        let open = store.createTab(url: "https://example.com/open", in: sid, select: true).id
        let y = store.createTab(url: "https://example.com/y", in: sid, select: false).id
        let z = store.createTab(url: "https://example.com/z", in: sid, select: false).id
        let children = { store.item(folder.id)?.children ?? [] }

        let before = children()
        expect(Set(before) == Set(inside), "the folder holds its three tabs")
        store.dropIntoFolder([open], folder: folder.id)
        expect(children() == [open] + before, "a tab dropped on a folder goes in first (#266)")
        expect(!store.isExpanded(folder.id), "a closed folder stays closed (#266)")
        expect(store.peekedTabs(in: folder.id).map(\.id) == [open], "and keeps the open tab it took in sight, as Arc does")

        store.dropIntoFolder([y, z], folder: folder.id)
        expect(children() == [y, z, open] + before, "several picked tabs go in first, in their order")
        expect(!store.isExpanded(folder.id) && store.peekedTabs(in: folder.id).map(\.id) == [open], "the folder still shows only the open tab")

        store.setExpanded(folder.id, true)
        let w = store.createTab(url: "https://example.com/w", in: sid, select: false).id
        store.dropIntoFolder([w], folder: folder.id)
        expect(children().first == w && store.isExpanded(folder.id), "an open folder takes it at the top and stays open")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Arc's Settings ▸ Advanced "When opening Arc, restore windows from previous session", off:
    /// launch keeps one window, the one in use last; a Blank Window's own space goes with it.
    @MainActor
    private static func oneWindowAtLaunch() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.focusedSpace.id
        let second = store.addWindow(spaceID: sid, frame: nil)
        let blank = store.addBlankWindow(frame: nil)
        let blankSpace = store.window(blank.id).focusedSpaceID!
        store.activeWindowID = second.id
        store.keepOnlyActiveWindow()
        expect(store.prefs.windows.map(\.id) == [second.id], "only the window in use last stays")
        expect(store.space(blankSpace) == nil, "the Blank Window's own space goes with it")
        expect(store.integrityProblems().isEmpty, "and the sidebar stays sound")
    }

    /// Arc's Reveal Tab in Sidebar (⌃Space): the folders around the tab open, and a collapsed
    /// pinned section opens when the tab is in it.
    @MainActor
    private static func revealInSidebar() {
        let store = AppComposition(clock: ManualScheduler()).store
        let sid = store.createSpace(title: "Reveal", emoji: "🔦").id
        let pinned = store.space(sid)!.pinnedContainerID
        let outer = store.createFolder(named: "Outer", in: pinned)
        let inner = store.createFolder(named: "Inner", in: outer.id)
        let tab = store.createTab(url: "https://deep.example/", in: sid, pinned: true, select: false, parent: inner.id)
        store.setAllFoldersExpanded(false, inSpace: sid)
        store.togglePinnedCollapsed(sid)
        store.revealInSidebar(tab.id)
        expect(store.isExpanded(outer.id) && store.isExpanded(inner.id), "both folders around the tab open")
        expect(!store.isPinnedCollapsed(sid), "and the collapsed pinned section opens")
        let today = store.createTab(url: "https://today.example/", in: sid, select: false)
        store.togglePinnedCollapsed(sid)
        store.revealInSidebar(today.id)
        expect(store.isPinnedCollapsed(sid), "a Today tab leaves the pinned section as it is")
    }

    /// Arc's ⌃Tab after a ⌘-click: the tab the link opened in the background is next after the
    /// current one, so a tap goes to it and the next tap comes back.
    @MainActor
    private static func recentTabsTakeBackgroundTabs() {
        let clock = ManualScheduler()
        let store = AppComposition(clock: clock).store
        let sid = store.createSpace(title: "Recent", emoji: "⏱️").id
        let older = store.createTab(url: "https://example.com/older", in: sid)
        clock.advance(by: 1)
        let source = store.createTab(url: "https://example.com/source", in: sid)
        clock.advance(by: 1)
        let link = store.createTab(url: "https://example.com/link", in: sid, select: false, referrer: source.id)
        expect(store.recentTabs(in: sid, limit: .max) == [source.id, link.id, older.id],
               "the background tab comes right after the current tab, before the one visited earlier")
        clock.advance(by: 1)
        store.selectTab(link.id)
        expect(store.recentTabs(in: sid, limit: .max) == [link.id, source.id, older.id], "on it, the next tab is the one it came from")
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
            exit(1)
        }
        checks += 1
    }
}
