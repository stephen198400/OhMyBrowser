import AppKit

/// The whole left column in AppKit, laid out like Arc: traffic lights + sidebar toggle with the
/// nav buttons at the right of the top row, the space pager (favorites, header, tab list), the
/// update banner and the dock. The Library takes the column over while it is open.
@MainActor
final class SidebarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let favicons: FaviconCache
    private let tabs = FlippedView()
    private let topBar: SidebarTopBarView

    /// The URL field's sliders button (screen rect), nil while the toolbar has it.
    var siteControlsButtonFrameOnScreen: NSRect? { topBar.siteControlsButtonFrameOnScreen }
    /// The URL field Arc's address panel hangs from (#663).
    var addressFrameOnScreen: NSRect? { topBar.addressFrameOnScreen }
    /// The URL field's "Translation Available" (screen rect), nil while it isn't shown (#310).
    var translateFrameOnScreen: NSRect? { topBar.translateFrameOnScreen }
    /// Where Arc's translate popover hangs from the sidebar (#942): under the whole URL field, its body
    /// as wide as the field (#942's screenshot: 236 pt from 1 pt in), not under the line.
    var translatePopoverAnchorOnScreen: NSRect? {
        guard topBar.translateFrameOnScreen != nil else { return nil }
        return TranslateURLLine.popoverHangsFromField ? topBar.urlFieldFrameOnScreen : topBar.translateFrameOnScreen
    }
    var urlFieldFrameOnScreen: NSRect? { topBar.urlFieldFrameOnScreen }
    /// The URL field's "Pop-ups Blocked" (#357), on the translate line's place.
    var blockedPopupsFrameOnScreen: NSRect? { topBar.translateFrameOnScreen }
    /// Scenario hook (#310): what the URL field's translate line says, nil while it isn't shown.
    var debugTranslateLine: String? { topBar.debugTranslateLine }
    var debugTranslateLayout: String? { topBar.debugTranslateLayout }
    func debugTranslateHover(_ on: Bool) -> Bool { topBar.debugTranslateHover(on) }
    /// Scenario hooks (#226): the URL field as if the pointer were over the header, and a press on
    /// one of its buttons. nil while the toolbar has the address.
    func debugURLFieldHover(_ on: Bool) -> [ToolbarComposition.Item]? { topBar.debugURLFieldHover(on) }
    /// Keeps the URL field's buttons out while a permission prompt hangs from its sliders (#943).
    func holdURLFieldAccessories(_ on: Bool) { topBar.accessoriesHeld = on }
    /// For scenarios: the header's ↻ glyph, "double-headed" for a site that refreshes ignoring the cache (#942).
    var debugReloadGlyph: String { topBar.debugReloadGlyph }
    var debugTopMenus: (bar: [String], field: [String]) { topBar.debugMenus }
    /// Opens the narrow header's ••• as a click does; false when the header isn't narrow (no •••).

    // The pointer over any part of the sidebar brings the URL field's buttons out, as in Arc (#942).
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self && t.userInfo?["sidebarHover"] != nil { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self,
                                       userInfo: ["sidebarHover": true]))
    }
    override func mouseEntered(with event: NSEvent) {
        if event.trackingArea?.userInfo?["sidebarHover"] != nil { setPointerInSidebar(true) } else { super.mouseEntered(with: event) }
    }
    override func mouseExited(with event: NSEvent) {
        if event.trackingArea?.userInfo?["sidebarHover"] != nil { setPointerInSidebar(false) } else { super.mouseExited(with: event) }
    }
    /// The line above Today shows ↓ Clear on the same hover, in every list of this window but a Spaces card's (Arc).
    private func setPointerInSidebar(_ on: Bool) {
        pointerOver = on
        refreshHoverControls()
    }
    private var pointerOver = false
    /// The hover-only controls follow SidebarHover: the pointer over a docked sidebar, the whole time a floating one is
    /// out, which the pointer brought out from the window's edge (#1331).
    private func refreshHoverControls() {
        let shown = SidebarHover.controlsShown(pointerInSidebar: pointerOver, floating: window is FloatingSidebarPanel)
        topBar.sidebarHovered = shown
    }
    // Into the floating panel or back into the window (⌘S, or the panel going in): no exit comes for the window the
    // sidebar left, so where the pointer is now decides, and a floating sidebar shows its controls at once (#1331).
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let w = window {
            pointerOver = bounds.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil))
        } else {
            pointerOver = false
        }
        refreshHoverControls()
    }
    /// For scenarios: the pointer over the sidebar, away from the URL field (#942), or off it; nil leaves the pointer
    /// where it is (#1331). What the field shows then.
    func debugSidebarHover(_ on: Bool?) -> [ToolbarComposition.Item]? {
        if let on { setPointerInSidebar(on) }
        layoutSubtreeIfNeeded()
        return topBar.debugShownItems
    }
    func debugURLFieldPress(_ item: ToolbarComposition.Item) -> Bool { topBar.debugURLFieldPress(item) }
    func debugURLFieldClick() -> String { topBar.debugURLFieldClick() }
    var debugURLFieldState: String { topBar.debugURLFieldState }
    var debugURLFieldShows: String { topBar.debugURLFieldShows }
    var debugURLFieldLook: String { topBar.debugURLFieldLook }
    /// The URL field edited in place puts the address back (#344).
    func endAddressEditing() { topBar.endAddressEditing() }
    var isEditingAddress: Bool { topBar.isEditingAddress }
    /// View ▸ Downloads (⇧⌘J): the header's downloads card, as a click on its button opens it.
    func toggleDownloadsCard() { topBar.toggleDownloadsCard() }
    /// `from://debug?downloadsPanel=1|0|state`: opens or closes the header's downloads card, then its state.
    func debugDownloadsCard(_ op: String) -> String { topBar.debugDownloadsCard(op) }
    func debugURLFieldType(_ text: String, commit: Bool) -> Bool { topBar.debugURLFieldType(text, commit: commit) }
    private let pager: SpacePagerView
    var pagesMaskTrails: Bool { pager.layer?.mask.map(PagerMask.trails) ?? false }
    private let player: NowPlayingTrayView
    private let bannerHost = UpdateBannerView()
    private let dock: SpaceDockView
    /// Arc's "+" past the last space, over the column (NewSpaceSwipe).
    private let newSpacePlus = NewSpacePlusView()
    /// How far left of its page the shown space's column stands, for a scenario's reading.
    var debugSpaceColumnShift: CGFloat { pager.debugShift }
    /// The "+" as it rests for what it was last asked to show, for a scenario's reading.
    var debugNewSpacePlus: String {
        newSpacePlus.settleNow()
        return newSpacePlus.debugLine
    }
    private var libraryHost: LibraryView?
    /// Scenarios (#649): the Library's first download row hovered, its ••• and menu.
    /// cra://debug?libraryRail=<page>: see LibraryRailView.debug.
    func debugLibraryRail(page: LibraryPage, hover: Bool?, press: Bool?, done: @escaping (String) -> Void) {
        guard let libraryHost else { return done("no library") }
        libraryHost.debugRail(page: page, hover: hover, press: press, done: done)
    }
    /// The Library rail's back arrow (#726); false with no Library up.
    func debugLibraryBack() -> Bool {
        guard let libraryHost else { return false }
        libraryHost.debugBack()
        return true
    }
    /// Arc's Create a Space page, over the space's column while one is being made.
    private func observeCreation() {
        observeChanges(of: { [ui] in ui.spaceCreation != nil }) { [weak self] on in self?.showCreation(on) }
    }

    /// Where the page goes: the room between the top row and the dock (Arc's ends 50 pt above the
    /// sidebar's bottom).
    private var creationFrame: NSRect {
        let b = tabs.bounds, top = topBar.preferredHeight
        return NSRect(x: 0, y: top, width: b.width, height: max(0, b.height - 50 - top))
    }

    private var creationClip: NSView?
    private func showCreation(_ on: Bool) {
        if on, creationHost == nil {
            let v = SpaceCreationView(store: store, ui: ui, actions: actions, palette: palette)
            let clip = NSView(frame: creationFrame)
            clip.clipsToBounds = true
            tabs.addSubview(clip)
            clip.addSubview(v)
            creationClip = clip
            creationHost = v
            let f = clip.bounds, was = pager.frame
            v.frame = f.offsetBy(dx: f.width, dy: 0)
            v.layoutSubtreeIfNeeded()
            for other in [player] as [NSView] { other.alphaValue = 0 }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                v.animator().frame = f
                pager.animator().frame = was.offsetBy(dx: -was.width, dy: 0)
            }
            v.focusName()
        } else if !on, let v = creationHost {
            creationHost = nil
            let clip = creationClip
            creationClip = nil
            // From wherever a swipe left it.
            creationPull = 0
            let f = NSRect(origin: .zero, size: creationFrame.size), home = NSRect(x: 0, y: pager.frame.minY, width: pager.frame.width, height: pager.frame.height)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                v.animator().frame = f.offsetBy(dx: f.width, dy: 0)
                v.animator().alphaValue = 0
                pager.animator().frame = home
                for other in [player] as [NSView] { other.animator().alphaValue = 1 }
            } completionHandler: {
                clip?.removeFromSuperview()
            }
            needsLayout = true
        }
    }

    private(set) var creationPull: CGFloat = 0
    func setCreationPull(_ pull: CGFloat, animated: Bool = false) {
        guard let v = creationHost, pull != creationPull else { return }
        creationPull = pull
        let f = NSRect(origin: .zero, size: creationFrame.size).offsetBy(dx: pull * tabs.bounds.width, dy: 0)
        var column = pager.frame
        column.origin.x = -tabs.bounds.width * (1 - pull)
        guard animated else {
            v.frame = f
            pager.frame = column
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            v.animator().frame = f
            pager.animator().frame = column
        }
    }

    private var creationHost: SpaceCreationView?
    var debugSpaceCreation: String { creationHost?.debugLine ?? "none" }
    var debugDockLine: String { dock.debugLine }
    func debugTypeSpaceName(_ text: String) { creationHost?.debugType(text) }
    func debugSpaceCreationTip(_ row: String) -> String { creationHost?.debugTip(row) ?? "none" }
    /// For scenarios (#822): the colours the dock's + menu opens with.
    func debugCreationMenuColors() -> String { dock.debugCreationMenuColors() }
    /// The colours the header's ••• menu opens with (#822).
    func moreMenuColors() -> SidebarCreationMenuColors { topBar.moreMenuColors() }
    func closeSpaceCreationPopovers() { creationHost?.closeIconPicker() }
    func focusSpaceCreationName() { creationHost?.focusName() }
    /// The creation animation, then `done`; at once when the page isn't up.
    func playSpaceCreation(icon: SpaceIcon, done: @escaping () -> Void) {
        guard let host = creationHost else { return done() }
        host.playCreation(icon: icon, done: done)
    }
    /// The palette drawn now; the theme-shown scenario hook reads it (#155).
    private(set) var palette: SpacePalette
    private var lastSpaceID: UUID?
    private var shownTheme: SpaceTheme?
    /// The player's colour setting and the glass it was drawn for (Ideas #366), to recolour it on a change.
    private var shownPlayerLook: (tint: NowPlayingTint, glass: Bool, reduceTransparency: Bool)?
    private var shownLibrary: LibraryPage?

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions, favicons: FaviconCache) {
        self.store = store
        self.ui = ui
        self.actions = actions
        self.favicons = favicons
        palette = store.focusedSpace(window: ui.windowID).theme.palette
        topBar = SidebarTopBarView(store: store, ui: ui, actions: actions)
        pager = SpacePagerView(store: store, ui: ui, actions: actions, favicons: favicons)
        player = NowPlayingTrayView(store: store, ui: ui, favicons: favicons)
        dock = SpaceDockView(store: store, ui: ui, actions: actions)
        super.init(frame: .zero)
        wantsLayer = true
        pager.wantsLayer = true
        for v in [topBar, pager, player, bannerHost, dock, newSpacePlus] as [NSView] { tabs.addSubview(v) }
        addSubview(tabs)
        newSpacePlus.ink = SidebarColors(palette).textPrimary
        ui.observeNewSpacePull { [weak self] in
            guard let self else { return }
            // Arc's disc takes the app's appearance, not the space's (NewSpaceSwipe.look).
            self.newSpacePlus.isDark = SystemAppearance.shared.isDark
            self.newSpacePlus.show(overscroll: self.ui.newSpacePull)
        }
        player.onCountChange = { [weak self] in self?.needsLayout = true }
        ui.observeLibraryReveal { [weak self] in self?.applyLibraryReveal() }
        observe()
        observeCreation()
    }

    /// cra://debug's readout of the now-playing cards' fill (Ideas #366).
    var debugPlayerFill: String { player.debugFillHex }
    /// cra://debug's readout of the player's cards, front first (Discussion #761).
    var debugPlayerCards: [String] { player.debugCards }
    /// cra://debug?agentCards=<label>: the agent cards in the player's stack, front first (Discussion #1123).
    var debugAgentCards: [String] { player.debugAgentCards }
    func debugClickAgentCard() { player.debugClickAgentCard() }
    func debugTakeOverAgentCard() { player.debugTakeOverAgentCard() }
    var debugAgentCardHits: String { player.debugAgentCardHits }
    func debugSetPlayerOpen(_ open: Bool) { player.debugSetOpen(open) }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func observe() {
        var bannerHeight: CGFloat = 0
        let (space, library) = withObservationTracking {
            let space = store.focusedSpace(window: ui.windowID)
            _ = SystemAppearance.shared.isDark
            _ = store.settings.nowPlayingTint
            _ = store.settings.nowPlayingStyle
            _ = SidebarGlassSetting.shared.isOn
            _ = ReduceTransparency.shared.isOn
            bannerHeight = UpdateBannerView.preferredHeight
            return (space, ui.libraryPage)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        // Reduce transparency recolours the glass player at once, as it does the sidebar (Ady on Discord, 30 Nov 2026).
        let playerLook = (tint: store.settings.nowPlayingTint, glass: SidebarGlassSetting.shared.isOn,
                          reduceTransparency: ReduceTransparency.shared.isOn)
        player.setStyle(store.settings.nowPlayingStyle)
        let paletteChanged = lastSpaceID == nil || space.theme.shown != shownTheme || space.id != lastSpaceID
            || shownPlayerLook.map { $0 != playerLook } ?? true
        shownTheme = space.theme.shown
        shownPlayerLook = playerLook
        if space.id != lastSpaceID {
            // A drag that hovered another space's icon carries the picks there; its end clears them.
            if lastSpaceID != nil, ui.draggingID == nil { ui.clearPicks() }
            lastSpaceID = space.id
        }
        if paletteChanged || palette.isDark != space.theme.palette.isDark {
            palette = space.theme.palette
            bannerHost.colors = SidebarColors(palette)
            let shown = space.theme.shown
            bannerHost.themeColor = shown.accent ?? shown.colors.first
            // Under the translucent sidebar the player is glass too, whatever its tint: the sidebar's own layers at
            // its bottom over a capture of what is behind the window (NowPlayingTint.glassOverlay). In the auto-hiding
            // sidebar's panel, the panel's own layers over its material instead (#1114).
            let bottom = SpaceBackground.stops(palette).last.map(\.color)
            func glass(floatingLift: Double?) -> (r: Double, g: Double, b: Double, a: Double)? {
                bottom.flatMap { c in
                    NowPlayingTint.glassOverlay(sidebarGlass: palette.glass,
                                                colour: (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)),
                                                colourAlpha: Double(c.alphaComponent), dark: palette.isDark,
                                                reduceTransparency: playerLook.reduceTransparency, floatingLift: floatingLift)
                }
            }
            player.setTheme(shown.accent ?? shown.colors.first, dark: palette.isDark, tint: playerLook.tint,
                            ground: NSColor(palette.playerGround), glass: glass(floatingLift: nil),
                            floatingGlass: glass(floatingLift: FloatingSidebarController.glassLift(dark: palette.isDark)))
            libraryHost?.palette = palette
            creationHost?.palette = palette
            newSpacePlus.ink = SidebarColors(palette).textPrimary
        }
        self.bannerHeight = bannerHeight
        showLibrary(library)
        needsLayout = true
    }

    private var bannerHeight: CGFloat = 0

    /// The Library takes over the column: in from a little to the left, out to the left past its
    /// rail while the tab list fades back in.
    private func showLibrary(_ page: LibraryPage?) {
        guard page != shownLibrary, ui.libraryReveal == nil else { return }
        let opening = shownLibrary == nil && page != nil
        shownLibrary = page
        if opening { ScreenshotWatcher.shared.libraryOpened() }
        if let page {
            let host = libraryHost ?? makeLibraryHost(page)
            host.page = page
            host.frame = bounds
            if opening {
                host.alphaValue = 0
                host.frame = bounds.offsetBy(dx: -24, dy: 0)
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.05
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                host.animator().alphaValue = 1
                host.animator().frame = bounds
                tabs.animator().alphaValue = 0
            }
            // Faded out isn't gone: the favorites' tracking areas would still show their tooltips and
            // preview cards through the Library. Hidden once the 0.05 s fade is over (a timer, as an
            // animation's completion can wait while the window is off screen).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                guard let self, self.shownLibrary != nil, self.ui.libraryReveal == nil else { return }
                self.tabs.isHidden = true
                CraLog.note("library covers the tab list")
            }
        } else if let host = libraryHost {
            libraryHost = nil
            tabs.isHidden = false
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.1
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                host.animator().alphaValue = 0
                host.animator().frame = bounds.offsetBy(dx: -LibraryMetrics.rail, dy: 0)
                tabs.animator().alphaValue = 1
            } completionHandler: {
                host.removeFromSuperview()
            }
        }
    }

    /// The Library for a swipe that brings it in from a hidden sidebar: the window shows it under
    /// the floating sidebar until it lands, then `adoptLibrary` takes it in here.
    func makeDetachedLibrary(_ page: LibraryPage) -> LibraryView {
        LibraryView(page: page, palette: palette, store: store, ui: ui, actions: actions, favicons: favicons)
    }

    /// The Library that came in from a hidden sidebar is this column's now, shown as it landed.
    func adoptLibrary(_ host: LibraryView, page: LibraryPage) {
        libraryHost?.removeFromSuperview()
        host.removeFromSuperview()
        host.page = page
        host.alphaValue = 1
        host.frame = bounds
        addSubview(host)
        libraryHost = host
        shownLibrary = page
        tabs.alphaValue = 0
        tabs.isHidden = true
        host.focusSearch()
    }

    private func makeLibraryHost(_ page: LibraryPage) -> LibraryView {
        let h = LibraryView(page: page, palette: palette, store: store, ui: ui, actions: actions, favicons: favicons)
        addSubview(h)
        libraryHost = h
        return h
    }

    /// A swipe's reveal `r` (SidebarUIState.libraryReveal): the Library is the page before the
    /// first space and slides in over the space's content while the sidebar widens under them
    /// (LibrarySwipe). The content stays where it is and recedes, shrinking toward the Library's
    /// width and fading, and shows only past the Library's edge, as Arc's does (#942). Each keeps
    /// its own width, so neither lays out again as it moves. Once the swipe has landed the window
    /// controller has set the page, and the column takes that state.
    private func applyLibraryReveal() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let r = ui.libraryReveal else {
            layer?.masksToBounds = false
            tabs.setFrameOrigin(.zero)
            recede(reveal: nil)
            libraryHost?.railStretch = 0
            if let page = ui.libraryPage {
                let host = libraryHost ?? makeLibraryHost(page)
                host.page = page
                host.alphaValue = 1
                host.frame = bounds
                tabs.alphaValue = 0
                tabs.isHidden = true
                if shownLibrary != page { host.focusSearch() }
                shownLibrary = page
            } else {
                libraryHost?.removeFromSuperview()
                libraryHost = nil
                tabs.alphaValue = 1
                tabs.isHidden = false
                shownLibrary = nil
            }
            return
        }
        let page = ui.libraryPage ?? ui.libraryRevealPage
        let host = libraryHost ?? makeLibraryHost(page)
        host.page = page
        host.alphaValue = 1
        tabs.alphaValue = 1
        tabs.isHidden = false
        // Neither page shows outside the column, under the card's inset.
        layer?.masksToBounds = true
        let base = ui.libraryRevealBase, library = ui.libraryRevealWidth
        let x = LibrarySwipe.libraryX(reveal: r, base: base, library: library)
        host.frame = NSRect(x: x, y: 0, width: library, height: bounds.height)
        host.railStretch = LibrarySwipe.railStretch(reveal: r, base: base, library: library)
        // Out to a hidden sidebar (base 0) there is no tab list under the Library.
        tabs.isHidden = base <= 0
        if base > 0 {
            tabs.frame = NSRect(x: 0, y: 0, width: base, height: bounds.height)
            recede(reveal: r, under: x + library, library: library)
        }
    }

    /// Clips the tab list's layer past the Library's edge while a swipe moves the Library over it.
    private var recedeMask: CALayer?

    /// The space's content under a Library `r` of the way in: shrunk toward the Library's width across and the
    /// column's middle down, faded, and showing only right of the Library's edge `edge` (LibrarySwipe.contentScale,
    /// contentAlpha, #942). nil puts it back as it was.
    private func recede(reveal r: CGFloat?, under edge: CGFloat = 0, library: CGFloat = 0) {
        guard let layer = tabs.layer else { return }
        guard let r else {
            layer.sublayerTransform = CATransform3DIdentity
            layer.mask = nil
            recedeMask = nil
            return
        }
        let s = LibrarySwipe.contentScale(reveal: r)
        let anchor = LibrarySwipe.contentAnchor(library: library, height: tabs.bounds.height)
        // A sublayer transform works from the layer's middle (FolderPreview): about the anchor from there.
        let a = CGPoint(x: anchor.x - tabs.bounds.midX, y: anchor.y - tabs.bounds.midY)
        layer.sublayerTransform = CATransform3DConcat(CATransform3DMakeScale(s, s, 1),
                                                      CATransform3DMakeTranslation((1 - s) * a.x, (1 - s) * a.y, 0))
        tabs.alphaValue = LibrarySwipe.contentAlpha(reveal: r)
        let mask = recedeMask ?? CALayer()
        mask.backgroundColor = NSColor.black.cgColor
        let h = tabs.bounds.height
        // Past the Library's edge, and wide enough for content that shrinks toward a point past the column's.
        mask.frame = NSRect(x: edge, y: -h, width: 2 * max(library, tabs.bounds.width), height: h * 3)
        recedeMask = mask
        if layer.mask !== mask { layer.mask = mask }
    }

    /// Scenarios (#942): where a swipe has the Library and the space's content, as a debug hook holds it.
    func debugLibraryReveal() -> String {
        guard let r = ui.libraryReveal else { return "none" }
        let t = tabs.layer.map { CATransform3DGetAffineTransform($0.sublayerTransform) } ?? .identity
        let host = libraryHost
        // Where the content shows its point (26, 100), a row's corner: through the layer's own transform.
        let p = CGPoint(x: 26 - tabs.bounds.midX, y: 100 - tabs.bounds.midY).applying(t)
        return String(format: "reveal %.2f: library x=%d tabs x=%d scale=%.3f alpha=%.2f clip=%d row=(%.1f,%.1f) %@",
                      Double(r), Int((host?.frame.minX ?? 0).rounded()), Int(tabs.frame.minX.rounded()), Double(t.a),
                      Double(tabs.alphaValue), Int((recedeMask?.frame.minX ?? -1).rounded()),
                      Double(p.x + tabs.bounds.midX), Double(p.y + tabs.bounds.midY), host?.railReadout ?? "no library")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if let host = libraryHost {
            // `point` is in the superview's space; the host sits in this (flipped) view's.
            let p = convert(point, from: superview)
            return host.hitTest(p) ?? (bounds.contains(p) ? self : nil)
        }
        return super.hitTest(point)
    }

    override func layout() {
        super.layout()
        if ui.libraryReveal == nil {
            tabs.frame = bounds
            libraryHost?.frame = bounds
        } else {
            applyLibraryReveal()
        }
        // The column's own size: during a Library swipe it keeps the sidebar's width as that widens.
        let b = tabs.bounds
        let th = topBar.preferredHeight
        topBar.frame = NSRect(x: 0, y: 0, width: b.width, height: th)
        // Arc's list viewport ends 50 pt above the window bottom; the dock sits centred in that band.
        let dockH: CGFloat = 36
        dock.frame = NSRect(x: 10, y: b.height - 6 - dockH, width: b.width - 20, height: dockH)
        let listEnd = b.height - 6 - dockH - 8 - bannerHeight
        bannerHost.frame = NSRect(x: 0, y: listEnd, width: b.width, height: bannerHeight)
        // The player rests where the list ends and takes that room from it; opened, it grows over the list.
        player.frame = NSRect(x: 0, y: th, width: b.width, height: max(0, listEnd - th))
        let listBottom = listEnd - player.restHeight
        // While a space is being made its page stands where the column was, and the column is off to the left.
        pager.frame = NSRect(x: creationHost != nil ? -b.width * (1 - creationPull) : 0, y: th, width: b.width, height: max(0, listBottom - th))
        creationClip?.frame = creationFrame
        creationHost?.frame = NSRect(origin: .zero, size: creationFrame.size).offsetBy(dx: creationPull * b.width, dy: 0)
        // A strip at the column's right edge, as tall as the column.
        newSpacePlus.frame = NSRect(x: b.width - NewSpaceSwipe.stripWidth, y: 0, width: NewSpaceSwipe.stripWidth, height: b.height)
    }
}

/// A container that lays its subviews out from the top.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Top bar

/// Row 1: traffic lights and the downloads button at the far right (SidebarHeaderLayout). The
/// sidebar toggle and ← → ↻ are in the toolbar above the page, Dia style (ToolbarComposition).
///
/// The URL pill below is Arc's toolbar-hidden address. The address bar is always in the toolbar
/// now (AppSettings.addressBarInToolbar), so `compact` stays off and the pill stays hidden; it is
/// kept for the #344 scenario hooks. Arc 1.170: it spans the sidebar 8 pt in from each side,
/// 36 pt tall, 2 pt under the title area, radius 10, the bare host in 13 pt at 12 pt in.
/// Its accessories (pinned extensions, copy link, site controls) show while the header is hovered.
/// Pins that would crowd the address out move to a grid over the favorites instead, as in Arc
/// 1.171 (PinnedExtensionGrid.fitsInURLField, FavoritesGridView; 4 Nov).
final class SidebarTopBarView: NSView {
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private var colors = SidebarColors()
    private var compact = false
    private let pill = SidebarURLPill()
    /// Downloads, at the row's far right (DownloadsCard), always there.
    private let downloads = SidebarDownloadsControl()

    /// The URL field (screen rect), which Arc's address panel hangs from (#663); nil while it isn't shown.
    var addressFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        return window.convertToScreen(pill.convert(pill.bounds, to: nil))
    }

    /// Where the URL field's sliders button is or appears on hover (screen rect): its last
    /// accessory, 28 pt ending 5 pt in. nil while the field isn't shown (the toolbar has it).
    var siteControlsButtonFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        let f = window.convertToScreen(pill.convert(pill.bounds, to: nil))
        return NSRect(x: f.maxX - 5 - 28, y: f.minY + (f.height - 28) / 2, width: 28, height: 28)
    }
    private var hoverHeader = false { didSet { if hoverHeader != oldValue { refreshAccessoriesShown() } } }
    /// The field's buttons stay out while a permission prompt hangs from its sliders (#943), as Arc's do.
    var accessoriesHeld = false { didSet { if accessoriesHeld != oldValue { refreshAccessoriesShown() } } }
    /// The pointer anywhere over the sidebar: Arc shows the field's buttons then, not only over the field (#942).
    var sidebarHovered = false { didSet { if sidebarHovered != oldValue { refreshAccessoriesShown() } } }
    private func refreshAccessoriesShown() { pill.showAccessories = hoverHeader || accessoriesHeld || sidebarHovered }

    var debugShownItems: [ToolbarComposition.Item]? { pill.isHidden ? nil : pill.shownItems }
    var debugReloadGlyph: String { lastReloadSymbol == SidebarSymbols.ignoreCacheReload ? "double-headed" : lastReloadSymbol }
    private var lastReloadSymbol = ""

    func debugURLFieldHover(_ on: Bool) -> [ToolbarComposition.Item]? {
        hoverHeader = on
        layoutSubtreeIfNeeded()
        return pill.isHidden ? nil : pill.shownItems
    }

    func debugURLFieldPress(_ item: ToolbarComposition.Item) -> Bool { !pill.isHidden && pill.debugPress(item) }

    /// Scenario hooks (#344): a click on the URL field, then what it shows ("editing <text>" or
    /// "not editing"); typing into the field being edited, then Return or Escape.
    func debugURLFieldClick() -> String {
        guard !pill.isHidden else { return "hidden" }
        pill.click()
        return pill.editingText.map { "editing \($0)" } ?? "not editing"
    }
    func debugURLFieldType(_ text: String, commit: Bool) -> Bool { !pill.isHidden && pill.debugType(text, commit: commit) }
    func endAddressEditing() { pill.endEditing(commit: false) }
    var isEditingAddress: Bool { !pill.isHidden && pill.isEditing }
    func toggleDownloadsCard() {
        layoutSubtreeIfNeeded()
        downloads.toggleCard()
    }
    func debugDownloadsCard(_ op: String) -> String {
        layoutSubtreeIfNeeded()
        if op == "1" { downloads.openCard() } else if op == "0" { downloads.closeCard() }
        let f = downloads.frame
        return "button x=\(Int(f.minX)) w=\(Int(f.width)) header=\(Int(bounds.width)) inWindow=\(window == nil ? 0 : 1) "
            + "row= " + downloads.debugState
    }
    var debugURLFieldState: String { pill.isHidden ? "hidden" : pill.editingText.map { "editing \($0)" } ?? "not editing" }
    /// Scenarios (#1148): what the field reads.
    var debugURLFieldShows: String { pill.isHidden ? "hidden" : pill.shownText }

    /// Scenarios (#1400): the field as drawn, "text=Search... glass=17.5 textX=34 fits=1 weight=medium ink=white 0.30".
    var debugURLFieldLook: String {
        layoutSubtreeIfNeeded()
        return pill.isHidden ? "hidden" : pill.debugLook
    }

    private var syncQueued = false

    var preferredHeight: CGFloat { CraMetrics.titleAreaHeight + (compact ? 2 + pill.height + 8 : 0) }

    var urlFieldFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window else { return nil }
        return window.convertToScreen(pill.convert(pill.bounds, to: nil))
    }
    var translateFrameOnScreen: NSRect? {
        guard !pill.isHiddenOrHasHiddenAncestor, let window, let f = pill.translateFrame else { return nil }
        return window.convertToScreen(pill.convert(f, to: nil))
    }
    var debugTranslateLine: String? { pill.isHidden ? nil : pill.translateTitle }
    /// Scenario readouts (#942): the field's layout with its translate line, and whether the line underlines
    /// when hovered.
    var debugTranslateLayout: String? { pill.isHidden ? nil : pill.debugTranslateLayout }
    func debugTranslateHover(_ on: Bool) -> Bool { pill.debugTranslateHover(on) }

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        super.init(frame: .zero)
        pill.actions = actions
        pill.onCommit = { [weak actions] in actions?.commitAddress($0) }
        addSubview(pill)
        // Downloads live in this card, not in the Library: "View all downloads" opens the folder.
        downloads.showAll = { [weak self] in
            let profile = (self?.window?.windowController as? MainWindowController)?.profileDirectoryName
            NSWorkspace.shared.open(DownloadDestinations.folder(profileID: DownloadDestinations.profileID(profilePath: profile)))
        }
        downloads.sidebarShown = { [weak store, weak ui] in
            guard let store, let ui else { return false }
            return store.window(ui.windowID).sidebarVisible
        }
        addSubview(downloads)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // Moving between the window and the floating panel lays the header out again.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsLayout = true
    }

    private func sync() {
        syncQueued = false
        withObservationTracking { apply() } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.syncQueued else { return }
                self.syncQueued = true
                self.sync()
            }
        }
    }

    private func apply() {
        let wasCompact = compact
        let wasHeight = preferredHeight
        compact = !store.settings.showToolbar
        colors = SidebarColors(store.focusedSpace(window: ui.windowID).theme.palette)
        let tab = store.selectedTab(window: ui.windowID)
        let active = ui.appActive
        downloads.colors = colors
        downloads.active = active
        // The card goes with the sidebar when it hides (it stays only over a floating one).
        if !store.window(ui.windowID).sidebarVisible, !(window is FloatingSidebarPanel) { downloads.closeCard() }
        downloads.palette = { [weak self] in
            guard let self else { return nil }
            return self.store.focusedSpace(window: self.ui.windowID).theme.palette
        }
        pill.isHidden = !compact
        if !compact { pill.endEditing(commit: false) }
        let peek = PeekAddress.sidebarShows(peek: ui.peekPage, showToolbar: store.settings.showToolbar)
        if compact, let peek {
            // The Peek's page, with Copy Link only: the pins and the Site Control Center are the tab's (PeekAddress).
            let host = IDNDisplay.host(URL(string: peek.url)?.host ?? "")
            let text = host.isEmpty ? SuggestionEngine.humanURL(peek.url) : host.replacingOccurrences(of: "www.", with: "")
            pill.show(text: text, url: peek.url, hasTab: !peek.url.isEmpty, colors: colors, active: active, pinned: [], tabID: peek.id,
                      editInPlace: store.settings.editAddressInPlace, peek: true)
            pill.onTranslate = {}
        } else if compact {
            let url = tab?.tab?.url ?? ""
            // The host as people read it: Cyrillic, not Punycode (IDNDisplay, #1148).
            let host = IDNDisplay.host(URL(string: url)?.host ?? "")
            // With no tab the field reads its placeholder instead (SidebarAddressField).
            let text = host.isEmpty ? SuggestionEngine.humanURL(url) : host.replacingOccurrences(of: "www.", with: "")
            let ext = ExtensionStore.shared
            let profile = tab.map { store.profileDirectoryName(item: $0.id) }
                ?? store.profileDirectoryName(space: store.focusedSpaceID(window: ui.windowID))
            let incognito = tab.map { store.isIncognito(item: $0.id) } ?? store.isIncognito(space: store.focusedSpaceID(window: ui.windowID))
            let entries = ext.entries(inProfile: profile, incognito: incognito)
            let pinned = ext.pinnedIDs(inProfile: profile).compactMap { id in
                entries.first { $0.extensionID == id }.map {
                    (id, $0.name, ext.badged(ext.toolbarIcon(for: $0, profile: profile, tab: tab?.id),
                                             ext.badge(for: $0, profile: profile, tab: tab?.id), tint: colors.textSecondary))
                }
            }
            let translation = tab.flatMap { ui.navState(for: $0.id).translation }
            // Blocked pop-ups (#357) take the translate line while they wait: they go with the
            // page's next navigation.
            let popups = tab.map { ui.navState(for: $0.id).blockedPopups } ?? 0
            let line = popups > 0 ? BlockedPopups.buttonTitle(count: popups)
                : translation?.urlLine(narrow: SidebarHeaderLayout.isNarrow(width: Double(bounds.width)))
            pill.pinsProfile = profile
            pill.show(text: text, url: url, hasTab: tab != nil, colors: colors, active: active,
                      pinned: pinned, protectedMedia: tab.flatMap { ui.navState(for: $0.id).protectedMedia },
                      translate: line,
                      reader: (tab.map { ui.navState(for: $0.id).reader } ?? .none).shown(store.settings.showReaderButton),
                      tabID: tab?.id,
                      // An empty split pane has no address: the bar's "Search or Enter URL…" fills it.
                      editInPlace: store.settings.editAddressInPlace && tab?.isEmptyTab != true,
                      // ⌃Space gave the field the keys: it reads its search placeholder (SidebarKeyRing, #1387).
                      searching: ui.keyRing != nil)
            let tabID = tab?.id
            pill.onTranslate = { [weak self] in
                guard let self, let tabID else { return }
                if popups > 0 { self.actions.showBlockedPopups(tabID, self.translateFrameOnScreen) }
                else {
                    self.actions.showTranslate(tabID, TranslateURLLine.popoverHangsFromField ? self.urlFieldFrameOnScreen : self.translateFrameOnScreen)
                }
            }
        }
        needsLayout = true
        if wasCompact != compact || wasHeight != preferredHeight { superview?.superview?.needsLayout = true }
    }

    override func layout() {
        super.layout()
        let w = bounds.width
        // Row 1: the traffic lights (71 pt), then downloads 6 pt from the edge, centred 1 pt above the
        // lights. The toggle and the navigation are the toolbar's.
        let rowY = { (h: CGFloat) in CraMetrics.titleRowCenter - 1 - h / 2 }
        let d = DownloadsCard.button(width: Double(w))
        downloads.setBox(CGFloat(d.size))
        downloads.frame = NSRect(x: d.x, y: rowY(d.size), width: d.size, height: d.size)
        if compact {
            pill.frame = NSRect(x: 8, y: CraMetrics.titleAreaHeight + 2, width: w - 16, height: pill.height)
        }
    }

    /// The ••• menu's colours: Arc's ArcMenu, dark in Dark mode and the space's light palette in Light (#287, #822).
    func moreMenuColors() -> SidebarCreationMenuColors {
        let dark = SystemAppearance.shared.isDark
        let theme = store.focusedSpace(window: ui.windowID).theme
        return SidebarCreationMenuColors(SidebarMoreMenu.tones(theme: dark ? theme : theme.shown, dark: dark))
    }

    // A double click on the empty strip does the title bar's double-click action; a drag moves
    // the window (from the floating sidebar too, without tearing its panel off).
    override var mouseDownCanMoveWindow: Bool { false }
    private var press = WindowDragGesture(source: "sidebar top")
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, convert(event.locationInWindow, from: nil).y < CraMetrics.titleAreaHeight {
            _ = press.finish()
            actions.titleBarDoubleClick()
            return
        }
        press.begin(event)
    }
    override func mouseDragged(with event: NSEvent) { press.drag(event) }
    override func mouseUp(with event: NSEvent) { _ = press.finish() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hoverHeader = true }
    override func mouseExited(with event: NSEvent) { hoverHeader = false }

    /// A right-click on the bar's empty part opens the open space's menu, as Arc's sidebar does (#942); its buttons
    /// and the URL field have their own.
    override func menu(for event: NSEvent) -> NSMenu? { spaceMenu() }

    func spaceMenu() -> NSMenu? {
        SpaceMenu.make(spaceID: store.focusedSpaceID(window: ui.windowID), store: store, ui: ui, actions: actions, anchor: self)
    }

    /// For scenarios: the rows of the bar's menu and of the URL field's (#942).
    var debugMenus: (bar: [String], field: [String]) {
        func rows(_ m: NSMenu?) -> [String] { m?.items.map { $0.isSeparatorItem ? "|" : $0.title } ?? [] }
        return (rows(spaceMenu()), rows(pill.contextMenu()))
    }
}

/// Arc's menu (Reload ✓ ⌘R, Refresh (Ignore Cache) ⇧⌘R | Clear Cookies and Refresh) in the
/// registry's words, with Clear Cache beside Clear Cookies and Cra's developer items under
/// them (#89). Developer Mode's ⌄ after ↻ opens it, and so does a right-click on the toolbar's ↻.
/// Its rows are CraCore's ReloadMenuRows: Clear Site Data and Refresh only for a Developer Mode site.
@MainActor
enum ReloadMenu {
    /// `choose`: Developer Mode's ⌄ (#942), where Reload and Refresh (Ignore Cache) also set how the site refreshes;
    /// the check marks the one it uses (`ignoresCache`).
    static func make(_ actions: SidebarActions, developerMode: Bool, ignoresCache: Bool = false, choose: ((Bool) -> Void)? = nil) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for group in ReloadMenuRows.shown(developerMode: developerMode) {
            if m.numberOfItems > 0 { m.addItem(.separator()) }
            for id in group {
                let on: Bool? = id == "reload" ? !ignoresCache : id == "hardReload" && ignoresCache ? true : nil
                MenuItems.add(m, action: id, on: on) {
                    if let choose, id == "reload" || id == "hardReload" { choose(id == "hardReload") }
                    actions.performAction(id)
                }
            }
        }
        return m
    }
}


/// The URL pill on the sidebar's second row while the toolbar is hidden.
final class SidebarURLPill: NSView, NSTextFieldDelegate {
    var actions: SidebarActions?
    /// The Chromium profile folder its pinned extensions are listed for, for their menus' Unpin (#695).
    var pinsProfile = "Default"
    var showAccessories = false { didSet { if showAccessories != oldValue { refreshAccessories(animated: true) } } }
    private let label = NSTextField.sidebarLabel(size: 13)
    /// The magnifier before "Search..." while there's no page (#1400).
    private let glass = SidebarFieldGlass()
    private var textLeading: CGFloat = 12
    private let tip: ArcTooltipAnchorView
    private var accessories: [NSView] = []
    /// What each of `accessories` is, in order.
    private(set) var shownItems: [ToolbarComposition.Item] = []
    private var hovering = false { didSet { if hovering != oldValue { refreshFill() } } }
    private var colors = SidebarColors()
    private var hasTab = false
    private var url = ""
    /// The address the field stands for (its tip), for scenarios.
    var shownURL: String { url }
    /// What the field reads, for scenarios (#1148).
    var shownText: String { label.stringValue }
    /// Scenarios (#1400): the text, the magnifier's middle ("-" without one), where the text starts, whether it
    /// is drawn whole, and its ink.
    var debugLook: String {
        layoutSubtreeIfNeeded()
        let fmt = { (v: CGFloat) in String(format: "%g", Double(v)) }
        let drawn = (label.stringValue as NSString).size(withAttributes: [.font: label.font ?? .systemFont(ofSize: 13)]).width
        let ink = label.textColor?.usingColorSpace(.sRGB)
        let weights: [(String, NSFont.Weight)] = [("regular", .regular), ("medium", .medium), ("semibold", .semibold), ("bold", .bold)]
        let font = label.font ?? NSFont.systemFont(ofSize: 13)
        let weight = weights.first { NSFont.systemFont(ofSize: font.pointSize, weight: $0.1) == font }?.0 ?? "other"
        return "text=\(label.stringValue) glass=\(glass.isHidden ? "-" : fmt(glass.frame.midX)) textX=\(fmt(label.frame.minX + SidebarText.inset)) "
            + "fits=\(drawn <= label.frame.width - 2 * SidebarText.inset ? 1 : 0) weight=\(weight) "
            + "ink=\((ink?.redComponent ?? 0) > 0.5 ? "white" : "black") \(String(format: "%.2f", Double(ink?.alphaComponent ?? 0)))"
    }
    private var tabID: UUID?
    /// Settings ▸ Tabs "Edit the address in place" (#344): a click edits in place.
    private var editInPlace = false
    /// The address field while it is edited in place (#344), and the tab it edits.
    private var field: NSTextField?
    private(set) var editingTab: UUID?
    private var savedSelectionAttributes: [NSAttributedString.Key: Any]?
    private var resignObserver: NSObjectProtocol?
    /// Return in the field, with what was typed.
    var onCommit: (String) -> Void = { _ in }
    /// Scenarios (from://debug?hover=SidebarURLPill): the pill as the pointer leaves it hovered (#293).
    func debugHover() { hovering = true }

    /// Arc's menu on the sidebar's URL field (#942): Copy URL, Share, Capture…, Capture Full Page, then Show as Toolbar.
    /// (Arc's last row, Enable Shared Quotes, is a feature Cra doesn't have.)
    override func menu(for event: NSEvent) -> NSMenu? { field == nil ? contextMenu() : nil }

    func contextMenu() -> NSMenu? {
        guard hasTab, let actions else { return nil }
        let m = NSMenu()
        m.autoenablesItems = false
        MenuItems.add(m, action: "copyURL", title: "Copy URL") { actions.performAction("copyURL") }
        if let link = URL(string: url) {
            let share = NSSharingServicePicker(items: [link]).standardShareMenuItem
            share.title = "Share"
            m.addItem(share)
        }
        MenuItems.add(m, action: "capturePage", title: "Capture…") { actions.performAction("capturePage") }
        MenuItems.add(m, action: "captureFullPage", title: "Capture Full Page") { actions.performAction("captureFullPage") }
        m.addItem(.separator())
        MenuItems.add(m, action: "toggleToolbar", title: "Show as Toolbar") { actions.performAction("toggleToolbar") }
        return m
    }
    private var model: (pinned: [(String, String, NSImage?)], active: Bool)?
    /// The field shows a Peek's page (#648): Copy Link is its only accessory.
    private var showsPeek = false

    override init(frame: NSRect) {
        tip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(label)
        glass.isHidden = true
        layer?.addSublayer(glass)
        translateLine.isHidden = true
        tip.followsCursor = true
        tip.autoresizingMask = [.width, .height]
        addSubview(tip)
        addSubview(translateLine)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    /// Arc's "Translation Available" under the address (#310), "Translated" once translated (#942): a
    /// second line in the field at the address's left edge, opening the translate popover. The field stays
    /// 36 pt tall; the address moves up and dims (CraCore's TranslateURLLine, from #942's screenshots).
    private let translateLine = TranslateLineButton()
    var onTranslate: () -> Void = {}
    var translateTitle: String? { translateLine.isHidden ? nil : translateLine.title }
    var translateFrame: NSRect? { translateLine.isHidden ? nil : translateLine.frame }
    /// Scenario readout (#942): the field's height, the address's and the line's baselines from its top,
    /// and their inks' alpha.
    var debugTranslateLayout: String {
        layoutSubtreeIfNeeded()
        let fmt = { (v: CGFloat) in String(format: "%g", Double(v)) }
        let address = label.frame.minY + label.firstBaselineOffsetFromTop
        let line = translateLine.isHidden ? "-" : fmt(translateLine.frame.minY + translateLine.baselineFromTop)
        return "height=\(fmt(bounds.height)) address=\(fmt(address)) line=\(line) "
            + "addressInk=\(fmt(label.textColor?.alphaComponent ?? 0)) lineInk=\(translateLine.isHidden ? "-" : fmt(translateLine.ink.alphaComponent))"
    }
    var height: CGFloat { CGFloat(TranslateURLLine.fieldHeight) }
    func debugTranslateHover(_ on: Bool) -> Bool { translateLine.debugHover(on) }

    func show(text: String, url: String, hasTab: Bool, colors: SidebarColors, active: Bool,
              pinned: [(String, String, NSImage?)], protectedMedia: String? = nil, translate: String? = nil,
              reader: ToolbarComposition.ReaderButton = .none,
              tabID: UUID? = nil, editInPlace: Bool = false, peek: Bool = false, searching: Bool = false) {
        // Another tab, or the option turned off, ends the edit; the same tab loading keeps it. A Peek
        // passes its own id, so the field going over to it, or back to the tab, ends an edit too (#648).
        if field != nil, tabID != editingTab || !editInPlace { endEditing(commit: false) }
        self.editInPlace = editInPlace
        showsPeek = peek
        self.url = url
        self.tabID = tabID
        field?.textColor = colors.textPrimary
        self.protectedMedia = protectedMedia
        self.reader = reader
        translateLine.isHidden = translate == nil
        translateLine.title = translate ?? ""
        translateLine.ink = colors.textPrimary.withAlphaComponent(CGFloat(TranslateURLLine.lineInk))
        translateLine.action = { [weak self] in self?.onTranslate() }
        self.colors = colors
        self.hasTab = hasTab
        tip.text = url
        let reads = SidebarAddressField.reads(address: text, hasPage: hasTab, searching: searching)
        label.stringValue = reads.text
        label.font = .systemFont(ofSize: 13, weight: reads.textIsMedium ? .medium : .regular)
        textLeading = CGFloat(reads.textLeading)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glass.isHidden = !reads.showsGlass
        effectiveAppearance.performAsCurrentDrawingAppearance { glass.strokeColor = colors.textTertiary.cgColor }
        CATransaction.commit()
        let tone = SidebarTones.addressPlaceholder(dark: colors.isDark)
        let placeholder = (tone.white ? NSColor.white : NSColor.black).withAlphaComponent(tone.alpha)
        // A page's address is dim on a dark space, as Arc's (#1397); with the translate line it takes the field's
        // secondary ink (Arc, #942).
        let address = SidebarTones.address(dark: colors.isDark).map { (($0.white ? NSColor.white : NSColor.black)).withAlphaComponent($0.alpha) }
        label.textColor = !hasTab || searching ? placeholder : translate != nil && TranslateURLLine.addressIsSecondary ? colors.textSecondary : address ?? colors.textPrimary
        model = (pinned, active)
        refreshAccessories(animated: false)
        refreshFill()
        needsLayout = true
    }

    private func refreshFill() {
        layer?.backgroundColor = (hovering || field != nil ? colors.pillHoverFill : colors.pillFill).cgColor
    }

    /// Whether the pins go in this field (else in the grid over the favorites), for its width.
    private var pinsInField = true
    /// A WebKit page's service: the pins dim and say why (docs/protected-media.md).
    private var protectedMedia: String?
    /// Reader's button (#1202): the page has an article, or Reader shows.
    private var reader = ToolbarComposition.ReaderButton.none

    /// Arc's URL-bar accessories (ToolbarComposition.urlFieldAccessories): pinned extensions
    /// (while they leave the address room), Copy Link, then the Site Control Center's sliders,
    /// which show with no extension installed too (#226).
    private func refreshAccessories(animated: Bool) {
        accessories.forEach { $0.removeFromSuperview() }
        accessories = []
        shownItems = []
        guard showAccessories, hasTab, field == nil, let m = model, let actions else { needsLayout = true; return }
        pinsInField = PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width)
        let icons = Dictionary(m.pinned.map { ($0.0, $0.2) }, uniquingKeysWith: { a, _ in a })
        let items = ToolbarComposition.urlFieldAccessories(pinnedExtensions: m.pinned.map(\.0), fieldWidth: bounds.width, reader: reader)
        for item in showsPeek ? PeekAddress.fieldAccessories(items) : items {
            switch item {
            case .pinnedExtension(let id):
                let b = ToolbarGlyphButton()
                // Arc's pinned extension buttons have no tooltip (#106), unless they can't run here.
                let state = ExtensionStore.shared.pinButton(id, protectedMedia: protectedMedia, help: "")
                b.configure(symbol: nil, image: icons[id] ?? nil, help: state.help,
                            enabled: state.enabled, width: 28, iconSize: 16, tint: colors.textSecondary)
                b.action = { actions.runExtension(id) }
                // Arc's menu for the pinned extension (#695).
                b.menuProvider = { [weak self] in
                    ExtensionStore.shared.entries.first { $0.extensionID == id }.map {
                        ExtensionsMenu.actionMenu(for: $0, profile: self?.pinsProfile ?? "Default", open: { actions.openURL($0) })
                    }
                }
                accessories.append(b)
            case .copyURL:
                let copy = SidebarGlyphButton(symbol: "link", size: 28, height: 28, iconSize: 14, weight: .regular, help: "Copy URL (⇧⌘C)", colors: colors) {}
                // Arc confirms a click here in place as well as with the toast; ⇧⌘C only toasts (#361).
                copy.action = { [weak copy] in
                    actions.performAction("copyURL")
                    copy?.playCopyCheck(glyphSize: 14)
                }
                copy.active = m.active
                accessories.append(copy)
            case .reader(let open):
                let tab = tabID
                let r = SidebarGlyphButton(symbol: open ? "doc.plaintext.fill" : "doc.plaintext", size: 28, height: 28, iconSize: 14, weight: .regular,
                                           help: open ? "Hide Reader (⌥⌘R)" : "Show Reader (⌥⌘R)", colors: colors) { actions.toggleReader(tab) }
                r.active = m.active
                accessories.append(r)
            case .extensions:
                let e = SidebarGlyphButton(symbol: "slider.horizontal.2.square", size: 28, height: 28, iconSize: 15, weight: .regular, help: "Extensions", colors: colors) { actions.showExtensionsMenu() }
                e.active = m.active
                accessories.append(e)
            default:
                continue
            }
            shownItems.append(item)
        }
        for v in accessories {
            addSubview(v)
            if animated {
                v.alphaValue = 0
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.15
                    v.animator().alphaValue = 1
                }
            }
        }
        needsLayout = true
    }

    /// The accessories' hover fill is the sidebar's, not the toolbar's.
    override func layout() {
        super.layout()
        if let m = model, showAccessories, PinnedExtensionGrid.fitsInURLField(count: m.pinned.count, fieldWidth: bounds.width) != pinsInField {
            refreshAccessories(animated: false)
        }
        let h = bounds.height
        // Arc 1.171 (4 Nov): one every 28 pt, the last centred 19 pt in from the end.
        var right = bounds.width - 5
        for v in accessories.reversed() {
            right -= 28
            v.frame = NSRect(x: right, y: (h - 28) / 2, width: 28, height: 28)
        }
        let x = textLeading
        let box = CGFloat(SidebarAddressField.glassBox), centre = CGFloat(SidebarAddressField.glassCentre)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glass.frame = backingAlignedRect(NSRect(x: centre - box / 2, y: (h - box) / 2, width: box, height: box), options: .alignAllEdgesNearest)
        glass.contentsScale = window?.backingScaleFactor ?? 2
        CATransaction.commit()
        let lh = label.intrinsicContentSize.height
        let labelY = translateLine.isHidden ? (h - lh) / 2 : CGFloat(TranslateURLLine.addressBaseline) - label.firstBaselineOffsetFromTop
        label.frame = NSRect(x: x - SidebarText.inset, y: labelY, width: max(0, right - x) + 2 * SidebarText.inset, height: lh)
        tip.frame = NSRect(x: 0, y: 0, width: right, height: h)
        field?.frame = label.frame
        if !translateLine.isHidden {
            let tw = min(translateLine.fittingWidth, max(0, right - x))
            translateLine.frame = NSRect(x: x, y: CGFloat(TranslateURLLine.lineBaseline) - translateLine.baselineFromTop, width: tw, height: 17)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        click()
    }

    /// Arc opens the command bar; with #344's option the address is edited where it is.
    func click() {
        switch SidebarAddressEdit.click(editInPlace: editInPlace, hasTab: hasTab) {
        case .editInPlace: beginEditing()
        case .commandBarEditURL: actions?.openAddressPanel(.editURL)
        case .commandBarNewTab: actions?.openAddressPanel(.newTab)
        }
    }

    var isEditing: Bool { field != nil }
    var editingText: String? { field?.stringValue }

    /// The full URL becomes editable where the host is drawn, all of it selected, as the
    /// developer bar's address does (ToolbarURLButton.beginEditing). The buttons step aside.
    func beginEditing() {
        guard field == nil, let window else { return }
        // Edited as read: a Cyrillic host in Cyrillic (#1148). Chromium encodes it again when it goes.
        let f = NSTextField(string: IDNDisplay.url(url))
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = label.font
        f.textColor = colors.textPrimary
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.delegate = self
        f.setAccessibilityLabel("Address")
        field = f
        editingTab = tabID
        label.isHidden = true
        tip.isHidden = true
        refreshAccessories(animated: false)
        refreshFill()
        layoutSubtreeIfNeeded()
        f.frame = label.frame
        addSubview(f)
        window.makeKey()
        window.makeFirstResponder(f)
        if let editor = f.currentEditor() as? NSTextView {
            // The window's field editor is shared: put its selection colours back afterwards.
            savedSelectionAttributes = editor.selectedTextAttributes
            editor.selectedTextAttributes = [.backgroundColor: colors.textPrimary.withAlphaComponent(0.2), .foregroundColor: colors.textPrimary]
            editor.insertionPointColor = colors.textPrimary
            editor.selectAll(nil)
        }
        // A click into the page (its own window) ends the edit, like a click elsewhere in the sidebar.
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.endEditing(commit: false) }
        }
    }

    /// Return loads what was typed; Escape, or anything else that ends the edit, puts the address back.
    func endEditing(commit: Bool) {
        guard let f = field else { return }
        field = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        let text = f.stringValue
        if let editor = f.currentEditor() as? NSTextView, let saved = savedSelectionAttributes { editor.selectedTextAttributes = saved }
        savedSelectionAttributes = nil
        if f.currentEditor() != nil { f.window?.makeFirstResponder(nil) }
        f.removeFromSuperview()
        label.isHidden = false
        tip.isHidden = false
        refreshAccessories(animated: false)
        refreshFill()
        if commit { onCommit(text) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): endEditing(commit: true)
        // A field editor reads Esc as complete: (word completion), ⌘. as cancelOperation:.
        case #selector(NSResponder.cancelOperation(_:)), #selector(NSResponder.complete(_:)): endEditing(commit: false)
        default: return false
        }
        return true
    }

    func controlTextDidEndEditing(_ obj: Notification) { endEditing(commit: false) }

    /// Scenario hook (#344): type into the field being edited, then Return (or Escape).
    func debugType(_ text: String, commit: Bool) -> Bool {
        guard let f = field else { return false }
        f.stringValue = text
        endEditing(commit: commit)
        return true
    }

    /// Runs the shown button's own action, as a click on it would (scenario hook, #226).
    func debugPress(_ item: ToolbarComposition.Item) -> Bool {
        guard let i = shownItems.firstIndex(of: item) else { return false }
        switch accessories[i] {
        case let b as SidebarGlyphButton: b.action()
        case let b as ToolbarGlyphButton: b.action()
        default: return false
        }
        return true
    }
}

/// The URL field's magnifier (#1400): Arc's short-handled magnifier (SidebarAddressField), stroked in the field's
/// tertiary ink. A layer, not a view, so a click on it is a click on the field.
private final class SidebarFieldGlass: CAShapeLayer {
    override init() {
        super.init()
        // SidebarAddressField measures from the top left, as the pill's flipped layer does.
        let side = CGFloat(SidebarAddressField.glassBox)
        path = ArcGlassImage.path(side: side)
        fillColor = nil
        lineWidth = ArcGlassImage.stroke(side: side)
        lineCap = .round
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { fatalError() }
}

/// The URL field's "Translation Available" line (#310): plain text, Arc's 80 % ink, underlined while
/// the pointer is on it (#942's screenshots), that opens Arc's translate popover. Arc's AX frame is
/// 122 × 17 pt, the width of the title in 12 pt.
final class TranslateLineButton: NSView {
    var action: () -> Void = {}
    private let label = NSTextField.sidebarLabel(size: 12)
    var ink = NSColor.labelColor { didSet { refresh() } }
    private var hovering = false { didSet { refresh() } }
    private var text = ""
    var title: String {
        get { text }
        set {
            text = newValue
            setAccessibilityLabel(newValue)
            refresh()
            needsLayout = true
        }
    }
    /// The text's baseline from the button's top.
    var baselineFromTop: CGFloat {
        let h = label.intrinsicContentSize.height
        return (17 - h) / 2 + label.firstBaselineOffsetFromTop
    }
    /// The title's own width (Arc's button is as wide as its text).
    var fittingWidth: CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: label.font ?? .systemFont(ofSize: 12)]).width) + 1
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func refresh() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        var attributes: [NSAttributedString.Key: Any] = [.font: label.font ?? NSFont.systemFont(ofSize: 12), .foregroundColor: ink,
                                                         .paragraphStyle: paragraph]
        if TranslateURLLine.underlined(hovering: hovering) { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        label.attributedStringValue = NSAttributedString(string: text, attributes: attributes)
    }
    /// Scenario hook (#942): the line as hovered or not.
    func debugHover(_ on: Bool) -> Bool {
        hovering = on
        let shown = label.attributedStringValue
        return shown.length > 0 && shown.attribute(.underlineStyle, at: 0, effectiveRange: nil) != nil
    }

    override func layout() {
        super.layout()
        let h = label.intrinsicContentSize.height
        label.frame = NSRect(x: -SidebarText.inset, y: (bounds.height - h) / 2, width: bounds.width + 2 * SidebarText.inset, height: h)
    }

    override func accessibilityPerformPress() -> Bool { action(); return true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
}

// MARK: - Dock

/// Bottom row like Arc's: the Library at the left, tiny space icons in the middle (inactive ones
/// dimmed, icon-less ones dots), "+" at the right. Arc 1.170 (SidebarDock, an NSCollectionView):
/// 34×32 pt cells side by side with no gap, so a press anywhere between two icons still lands on a
/// space. Widths and what each cell draws come from CraCore's SpaceDock.
final class SpaceDockView: NSView {
    static let cell = CGSize(width: 34, height: 32)
    /// The Library button at the dock's left end, a square this wide.
    static let librarySide: CGFloat = 28
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let actions: SidebarActions
    private let library: LibraryButtonView
    private let plus: SidebarGlyphButton
    /// This fork: Settings at the dock's far left, before the Library, in the Library's 28 pt box.
    private let settings: SidebarGlyphButton
    private let creationMenu = SidebarCreationMenuController()
    private var cells: [UUID: SpaceCellView] = [:]
    private var order: [UUID] = []
    private var focused: UUID?
    private var incognito = false
    private var colors = SidebarColors()
    private var hovered: UUID? { didSet { if hovered != oldValue { hoverChanged() } } }
    private var reorder: (id: UUID, from: Int, to: Int, start: NSPoint, moved: Bool)?
    private var syncQueued = false
    /// The new space's item while Arc's Create a Space page is up; not a space of the store's.
    private static let pendingID = UUID()
    private var creating = false
    private static let all = NSHashTable<SpaceDockView>.weakObjects()

    /// Scenarios (cra://debug?spaceHeader=<label>): how many space icons the window's dock shows.
    static func debugIconCount(ui: SidebarUIState) -> Int? {
        all.allObjects.first { $0.ui === ui && $0.window != nil }.map { $0.order.count }
    }

    init(store: SidebarStore, ui: SidebarUIState, actions: SidebarActions) {
        self.store = store
        self.ui = ui
        self.actions = actions
        library = LibraryButtonView(ui: ui, actions: actions)
        // Arc 1.172.1: a 32 pt button (sidebarPlusButton) with no tooltip.
        plus = SidebarGlyphButton(symbol: "plus", size: 32, height: 32, iconSize: 14, help: "", colors: SidebarColors(), action: {})
        settings = SidebarGlyphButton(symbol: "gearshape", size: 28, height: 28, iconSize: 15, help: "Settings (⌘,)", colors: SidebarColors(),
                                      action: { [actions] in actions.performAction("settings") })
        super.init(frame: .zero)
        Self.all.add(self)
        plus.setMenuOpen(false)
        plus.action = { [weak self] in self?.toggleCreationMenu() }
        addSubview(settings)
        addSubview(library)
        addSubview(plus)
        ui.observeSpaceSwipe { [weak self] in self?.spaceSwipeChanged() }
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { creationMenu.close(animated: false) }
        super.viewWillMove(toWindow: newWindow)
    }

    /// The + menu's colours: Arc's menu takes the space's palette for the Mac's appearance, dark in Dark mode and light
    /// in Light (#822).
    private func creationMenuColors() -> SidebarCreationMenuColors {
        SidebarCreationMenuColors(ArcMenuTones(theme: store.focusedSpace(window: ui.windowID).theme.shown, dark: SystemAppearance.shared.isDark))
    }

    /// For scenarios (#822): the colours the + menu opens with, as sRGB hex.
    func debugCreationMenuColors() -> String {
        func hex(_ c: NSColor) -> String {
            let s = c.usingColorSpace(.sRGB) ?? c
            return String(format: "#%02X%02X%02X", Int(s.redComponent * 255 + 0.5), Int(s.greenComponent * 255 + 0.5), Int(s.blueComponent * 255 + 0.5))
        }
        let c = creationMenuColors()
        return "fill=\(hex(c.fill)) ink=\(hex(c.ink)) disabled=\(hex(c.disabled)) dark=\(SystemAppearance.shared.isDark ? 1 : 0)"
    }

    private func toggleCreationMenu() {
        guard !store.isBlank(window: ui.windowID) else { return }
        ArcTooltipController.shared.dismiss()
        let selected = store.selectedTabID(window: ui.windowID)
        let url = selected.flatMap { store.item($0)?.tab?.url }.flatMap(URL.init(string:))
        let canBoost = ["http", "https"].contains(url?.scheme?.lowercased() ?? "") && url?.host != nil
        let canSplit = selected.map { store.paneTabIDs(for: $0).count < store.splitPaneLimit } ?? false
        // On Open folders on cards New Group, an empty group at the top of Today, with no folder glyph, as no group shows one.
        let cards = store.settings.folderCards
        let entries: [(String, String, String, Bool)] = [
            ("newSpace", "New Space", "plus.rectangle.on.rectangle", true),
            ("newFolder", TabGroupEdits.commandName("newFolder", name: "New Folder", cards: cards), cards ? "rectangle.stack" : "folder", true),
            ("newEasel", "New Easel", "scribble", true),
            ("newBoost", "New Boost", "paintbrush.pointed", canBoost),
            ("addSplitView", "New Split", "rectangle.split.2x1", canSplit),
            ("newTab", "New Tab", "plus.rectangle", true),
        ]
        let items = entries.map { id, title, symbol, enabled in
            SidebarCreationMenuItem(title: title, symbol: symbol, shortcut: KeyBindingRegistry.shared.action(id)?.primary?.display ?? "",
                                    enabled: enabled) { [actions] in actions.performAction(id) }
        }
        creationMenu.toggle(from: plus, items: items, colors: creationMenuColors()) { [weak plus] open in
            plus?.highlighted = open
            plus?.setMenuOpen(open)
        }
    }

    private func sync() {
        syncQueued = false
        var spaces: [Space] = []
        var pending: SpaceCreationDraft?
        var agentTabs: Set<UUID> = []
        var agentNames: [UUID: String] = [:]
        var spaceFaces = false
        withObservationTracking {
            // Settings ▸ Agents ▸ Mark in the sidebar ▸ Face on the space (Discussion #1123): a face on each space an agent
            // works in.
            spaceFaces = MCPServer.shared.sidebarMark == .spaceFace
            if spaceFaces {
                agentTabs = ui.agentTabIDs
                agentNames = ui.agentNames
            }
            colors = SidebarColors(store.focusedSpace(window: ui.windowID).theme.palette)
            incognito = store.window(ui.windowID).isIncognito
            let f = store.focusedSpaceID(window: ui.windowID)
            focused = f
            // Arc's single-space mode drops the lone space icon along with the header (Settings ▸ Tabs ▸ Space
            // header keeps them: they change space); incognito and Blank Windows show no space icons (Arc 1.172
            // keeps the + in a Blank Window).
            spaces = store.isStandalone(window: ui.windowID) || store.hidesSpaceIcons(f) ? [] : store.orderedSpaces
            pending = ui.spaceCreation
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.syncQueued else { return }
                self.syncQueued = true
                self.sync()
            }
        }
        library.colors = colors
        settings.colors = colors
        plus.colors = colors
        // Arc's dock while a space is being made: no Library or "+" button, and one more item at
        // the end for the new space, lit in place of the open one.
        creating = pending != nil
        library.isHidden = creating
        plus.isHidden = incognito || creating
        var ids = spaces.map(\.id)
        if creating {
            ids.append(Self.pendingID)
            focused = Self.pendingID
            hovered = nil
        }
        for (id, c) in cells where !ids.contains(id) {
            c.removeFromSuperview()
            cells[id] = nil
        }
        if let pending {
            let c = cells[Self.pendingID] ?? {
                let c = SpaceCellView(spaceID: Self.pendingID, store: store, ui: ui)
                cells[Self.pendingID] = c
                addSubview(c)
                return c
            }()
            // A dot until a theme is chosen, then the picked icon (SpaceCreationDraft.dockMark).
            c.show(icon: pending.themeChosen ? pending.icon : .none, title: "Create Space")
        }
        for s in spaces {
            let c = cells[s.id] ?? {
                let c = SpaceCellView(spaceID: s.id, store: store, ui: ui)
                cells[s.id] = c
                addSubview(c)
                return c
            }()
            c.show(icon: s.icon, title: s.title)
        }
        // The spaces an agent works in wear its face, its tip naming the agents and how many of the space's tabs.
        let withAgents = MCPAgentPresence.spacesWithAgents(agentTabs, spaceOf: { store.spaceID(ofItem: $0) })
        for s in spaces {
            let tabs = agentTabs.filter { store.spaceID(ofItem: $0) == s.id }
            let tip = withAgents.contains(s.id)
                ? MCPAgentPresence.spaceFaceTip(agents: tabs.compactMap { agentNames[$0] }, tabs: tabs.count, space: s.title) : nil
            cells[s.id]?.showAgent(tip)
        }
        order = ids
        refreshCells()
        needsLayout = true
    }

    /// What each cell draws and how wide, and whether the Library and "+" buttons show, for a scenario.
    var debugLine: String {
        let ws = cellWidths
        let drawn = order.enumerated().map { i, id in "\(cells[id]?.markLabel ?? "?")\(cells[id]?.agentLabel ?? "")@\(String(format: "%g", ws[i]))" }
        return "\(drawn.joined(separator: " ")) buttons=\(library.isHidden ? 0 : 1)\(plus.isHidden ? 0 : 1)"
    }

    /// Scenarios (from://debug?hover=SpaceCellView,n): that space hovered as if the pointer were on
    /// it, until the pointer moves (#252: a squeezed dot takes the wide cell and shows its icon).
    func debugHover(_ cell: SpaceCellView) {
        hovered = cells.first { $0.value === cell }?.key
        // The readout the space-dots-hover scenario checks: what each cell draws, at what width.
        let ws = cellWidths
        let drawn = order.enumerated().map { i, id in "\(cells[id]?.markLabel ?? "?")\(cells[id]?.agentLabel ?? "")@\(String(format: "%g", ws[i]))" }
        let order = order
        let place = { (id: UUID?) in id.flatMap { order.firstIndex(of: $0) }.map { "\($0 + 1)" } ?? "-" }
        CraLog.note("space dock: hovered \(place(hovered)), wide \(place(wide)): \(drawn.joined(separator: " "))")
    }

    /// A squeezed dock hands its wide cell to the hovered space (#252): the cells slide over
    /// Arc's ~0.2 s while the icons trade places.
    private func hoverChanged() {
        guard SpaceDock.isSqueezed(count: order.count, room: room, narrow: narrow), reorder == nil else { return refreshCells() }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ctx.allowsImplicitAnimation = true
            refreshCells(animated: true)
            placeCells(animated: true)
        }
    }

    /// The space in a squeezed dock's wide cell: the hovered one, else the open one (#252). A
    /// pressed space keeps it, so the release still lands in its cell; a dragged one gives it back.
    private var wide: UUID? {
        SpaceDock.wide(open: focused, hovered: reorder.map { $0.moved ? nil : $0.id } ?? hovered)
    }

    private func refreshCells(animated: Bool = false) {
        let squeezed = SpaceDock.isSqueezed(count: order.count, room: room, narrow: narrow)
        let wide = wide
        for (id, c) in cells {
            c.setState(selected: id == focused, hovered: hovered == id && reorder == nil, pressed: reorder?.id == id,
                       wide: id == wide, squeezed: squeezed, colors: colors, animated: animated)
        }
        updateSwipeInk()
    }

    private func spaceSwipeChanged() {
        // endSpaceSwipe commits the new Space before sending the final offset and flushing the
        // page's settle to Core Animation. The dock's store observation is queued: light the
        // committed Space now, rather than letting the old one reappear for that frame.
        if !ui.spaceSwipeTracking, !creating, ui.libraryPage == nil {
            let committed = store.focusedSpace(window: ui.windowID)
            if committed.id != focused, order.contains(committed.id) {
                focused = committed.id
                colors = SidebarColors(committed.theme.palette)
                refreshCells()
                needsLayout = true
                return
            }
        }
        updateSwipeInk()
    }

    /// Only the two participating glyphs change ink; their marks, widths and hit targets stay put.
    private func updateSwipeInk() {
        let index = focused.flatMap { order.firstIndex(of: $0) }
        let swipe = !creating && reorder == nil && ui.spaceSwipeTracking && ui.libraryPage == nil
            ? index.flatMap { SpaceDock.swipeInk(from: $0, count: order.count, offset: ui.spaceSwipe) } : nil
        for (i, id) in order.enumerated() {
            let ink = swipe.flatMap { swipe -> CGFloat? in
                if i == index { return 1 - swipe.progress }
                if i == swipe.neighbor { return swipe.progress }
                return nil
            }
            cells[id]?.setSwipeInk(ink)
        }
    }

    /// The room between the Library and + buttons. The strip is centred, so it gives up the
    /// width of the wider side (Settings and the Library, 58 pt) on both.
    private var room: CGFloat { max(0, bounds.width - 122) }

    /// Settings ▸ Tabs ▸ "Fit more in a narrow sidebar" (Discussions #988): icons in narrower cells before dots.
    private var narrow: Bool { SidebarDensitySetting.current.narrow }

    /// That setting changed: every dock lays its cells out again.
    static func densityChanged() {
        for d in all.allObjects { d.needsLayout = true }
    }

    /// Scenarios (cra://debug?spaceDock=<label>): what each cell of the window's dock draws, at what width.
    static func debugLine(ui: SidebarUIState) -> String? {
        all.allObjects.first { $0.ui === ui && $0.window != nil }.map(\.debugLine)
    }

    /// The rendered icon opacity (or dot opacity), in dock order, for a held-swipe scenario.
    static func debugInk(ui: SidebarUIState) -> String? {
        guard let dock = all.allObjects.first(where: { $0.ui === ui && $0.window != nil }) else { return nil }
        return dock.order.compactMap { dock.cells[$0]?.debugInk }.joined(separator: " ")
    }

    /// SpaceDock's widths, Arc's: 34 pt each until the share drops under 22, then the open space
    /// (or the hovered one, #252) keeps 22 and the others split the rest. The strip stays centred,
    /// so it never runs past the buttons.
    private var cellWidths: [CGFloat] {
        if creating { return SpaceDock.widthsWhileCreating(count: order.count - 1, room: max(0, bounds.width - 20)) }
        return SpaceDock.widths(count: order.count, open: wide.flatMap { order.firstIndex(of: $0) }, room: room, narrow: narrow)
    }

    /// Left edges of the cells, in order.
    private var cellXs: [CGFloat] {
        let ws = cellWidths
        var x = (bounds.width - ws.reduce(0, +)) / 2
        return ws.map { w in defer { x += w }; return x }
    }

    /// The width a dragged space moves by per cell (the cells other than the wide one).
    private var pitch: CGFloat { cellWidths.min() ?? Self.cell.width }

    override func layout() {
        super.layout()
        let h = bounds.height
        settings.frame = NSRect(x: 0, y: (h - 28) / 2, width: 28, height: 28)
        library.frame = NSRect(x: 30, y: (h - 28) / 2, width: 28, height: 28)
        plus.frame = NSRect(x: bounds.width - plus.size.width, y: (h - plus.size.height) / 2,
                            width: plus.size.width, height: plus.size.height)
        // A narrower sidebar can squeeze the dock into dots.
        refreshCells()
        placeCells(animated: false)
    }

    /// The dragged space follows the pointer; the ones it passes slide a cell the other way, like
    /// the gap Arc's collection view opens at the proposed drop index.
    private func placeCells(animated: Bool, dragX: CGFloat = 0) {
        let ws = cellWidths, xs = cellXs, step = pitch
        let y = (bounds.height - Self.cell.height) / 2
        for (i, id) in order.enumerated() {
            guard let c = cells[id] else { continue }
            var x = xs[i]
            if let r = reorder {
                if r.id == id { x += dragX } else if r.from < i && i <= r.to { x -= step } else if r.to <= i && i < r.from { x += step }
            }
            let f = NSRect(x: x, y: y, width: ws[i], height: Self.cell.height)
            if animated && reorder?.id != id { c.animator().frame = f } else { c.frame = f }
        }
        if let r = reorder, let c = cells[r.id] { c.removeFromSuperview(); addSubview(c) }
    }

    private func index(at p: NSPoint) -> Int? {
        guard p.y >= 0, p.y <= bounds.height else { return nil }
        let ws = cellWidths
        return cellXs.indices.first { p.x >= cellXs[$0] && p.x < cellXs[$0] + ws[$0] }
    }

    // Arc's dock items take the mouse themselves (SidebarDockItemView overrides mouseDown:/mouseUp:):
    // a press never moves the window, and every click counts.
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let p = convert(point, from: superview)
        if index(at: p) != nil { return self }
        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    private func point(_ e: NSEvent) -> NSPoint { convert(e.locationInWindow, from: nil) }

    override func mouseMoved(with event: NSEvent) {
        guard reorder == nil else { return }
        let i = index(at: point(event))
        hovered = i.map { order[$0] }
        // The new cell first: its tip replaces the shown one in place. Leaving the old cell first
        // faded that tip out while the new one popped in, two tips for 60 ms (#152).
        if let i, let c = cells[order[i]] { ArcTooltipController.shared.mouseMoved(in: c) }
        for (j, id) in order.enumerated() where j != i { if let c = cells[id] { ArcTooltipController.shared.mouseExited(c) } }
    }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        if reorder == nil { hovered = nil }
        for c in cells.values { ArcTooltipController.shared.mouseExited(c) }
    }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        guard let i = index(at: p) else { return }
        // While a space is being made nothing is dragged: a click on a space leaves the page for it.
        if creating {
            guard order[i] != Self.pendingID else { return }
            actions.cancelSpaceCreation()
            store.focusSpace(order[i], window: ui.windowID)
            return
        }
        reorder = (order[i], i, i, p, false)
        refreshCells()
    }

    override func mouseDragged(with event: NSEvent) {
        guard var r = reorder else { return }
        let p = point(event)
        let dx = p.x - r.start.x
        if !r.moved && abs(dx) < 3 && abs(p.y - r.start.y) < 3 { return }
        let started = !r.moved
        r.moved = true
        let w = pitch
        let clamped = min(max(dx, -CGFloat(r.from) * w), CGFloat(order.count - 1 - r.from) * w)
        let to = min(max(r.from + Int((clamped / w).rounded()), 0), order.count - 1)
        let changed = to != r.to
        r.to = to
        reorder = r
        // A drag gives a squeezed dock's wide cell back to the open space (#252).
        if started { refreshCells() }
        if changed {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                placeCells(animated: true, dragX: clamped)
            }
        } else {
            placeCells(animated: false, dragX: clamped)
        }
    }

    /// A release inside the pressed cell that didn't move the space switches to it, so a shaky
    /// click still counts; a moved space slides into its cell and the order is saved.
    override func mouseUp(with event: NSEvent) {
        guard let r = reorder else { return }
        let p = point(event)
        guard r.to != r.from else {
            reorder = nil
            if index(at: p) == r.from { store.focusSpace(r.id, window: ui.windowID) }
            hovered = index(at: p).map { order[$0] }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.15
                placeCells(animated: true)
            }
            refreshCells()
            return
        }
        // `moveSpace` indexes the full space order; land next to the space now in that cell.
        let target = store.spaceOrder.firstIndex(of: order[r.to]) ?? r.to
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            placeCells(animated: true, dragX: CGFloat(r.to - r.from) * pitch)
            cells[r.id]?.animator().frame.origin.x = (cellXs.first ?? 0) + CGFloat(r.to) * pitch
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.reorder = nil
                self.store.moveSpace(r.id, to: target)
                self.refreshCells()
            }
        }
    }

    /// Arc 1.172.2: the header's whole space menu, for the space whose icon was clicked (#339).
    /// Change Space Icon… points its popover down at that icon.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard !creating, let i = index(at: point(event)), let cell = cells[order[i]] else { return nil }
        return SpaceMenu.make(spaceID: order[i], store: store, ui: ui, actions: actions, anchor: cell, from: .dock)
    }
}

/// One space in the dock: its emoji or symbol, dimmed and desaturated unless selected, hovered or
/// pressed, or Arc's dot: for a space with no icon, and for every space but the one in the wide
/// cell when the dock is squeezed (#252): the open space, or the hovered one while there is one.
/// A tab dragged onto it moves there; held over it, Arc switches to that
/// space so the tab can be carried into its list.
final class SpaceCellView: NSView, ArcTooltipTarget {
    private let spaceID: UUID
    private let store: SidebarStore
    private let ui: SidebarUIState
    private let emoji = EmojiLabel.sidebar(size: 13)
    private let emojiHolder = NSView()
    /// An Icon-tab glyph (Space.symbol) in the emoji's place.
    private let symbol = NSImageView()
    private var symbolName: String?
    /// A picture the user chose (Space.iconImage) in the emoji's place. It sits in `emojiHolder`, so
    /// it gets the same dimming and desaturation as an emoji while the cell isn't lit, and shows in
    /// its own colours while it is.
    private let picture = NSImageView()
    private var pictureData: Data?
    /// Arc's dot, outside `emojiHolder` so its own ink sets how faint it is.
    private let dot = CALayer()
    private var icon = SpaceIcon.none
    private var mark = SpaceDockMark.dot(diameter: SpaceDock.dotDiameter)
    /// What the cell draws, for the dock's debug readout: the emoji, the symbol's name or `dot8`.
    var markLabel: String {
        switch mark {
        case .emoji(let e): return e
        // Arc's Ionicons glyph drawn for its stand-in (#944): "globe.americas.fill=planet".
        case .symbol(let s): return ArcSpaceIcon.ionicon(forSymbol: s).map { "\(s)=\(symbol.image?.accessibilityDescription == $0 ? $0 : "missing")" } ?? s
        case .image: return "image"
        case .dot(let d): return "dot\(Int(d))"
        }
    }
    private var title = ""
    /// Mark in the sidebar ▸ Face on the space (Discussion #1123): an agent works in one of the space's tabs; the tip
    /// says who and in how many.
    private var agentTip: String?
    private var agentFace: AgentFaceView?
    /// Scenarios (cra://debug?spaceDock): " agent" on a cell that wears the face.
    var agentLabel: String { agentTip == nil ? "" : "+agent" }
    private var selected = false
    private var colors = SidebarColors()
    private var state: (Bool, Bool, Bool)?
    private var targeted = false { didSet { if targeted != oldValue { refreshFill() } } }
    private var lit = false
    private var swipeInk: CGFloat?

    init(spaceID: UUID, store: SidebarStore, ui: SidebarUIState) {
        self.spaceID = spaceID
        self.store = store
        self.ui = ui
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        emojiHolder.wantsLayer = true
        emojiHolder.layerUsesCoreImageFilters = true
        emoji.alignment = .center
        emojiHolder.addSubview(emoji)
        addSubview(emojiHolder)
        dot.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull(), "hidden": NSNull(), "cornerRadius": NSNull()]
        layer?.addSublayer(dot)
        registerForDraggedTypes([.craSidebarItem])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(icon: SpaceIcon, title: String) {
        self.icon = icon
        self.title = title
        setAccessibilityLabel(title)
        needsLayout = true
    }

    /// `squeezed`: the dock is too narrow for icons, so every space but the one in the `wide` cell
    /// is a dot. `animated`: the hovered space took the wide cell, so the icon and dot cross-fade
    /// as the cells slide.
    func setState(selected: Bool, hovered: Bool, pressed: Bool, wide: Bool, squeezed: Bool, colors: SidebarColors,
                  animated: Bool = false) {
        self.selected = selected
        self.colors = colors
        lit = SpaceDock.isLit(isOpen: selected, hovered: hovered, pressed: pressed, isWide: wide, squeezed: squeezed)
        let mark = SpaceDock.mark(for: icon, isOpen: wide, squeezed: squeezed)
        if mark != self.mark {
            self.mark = mark
            needsLayout = true
            if animated {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.2
                layer?.add(fade, forKey: "mark")
            }
        }
        switch mark {
        case .emoji(let e):
            emoji.stringValue = e
            showSymbol(nil)
            showPicture(nil)
        case .symbol(let name):
            emoji.stringValue = ""
            showSymbol(name)
            showPicture(nil)
        case .image(let data):
            emoji.stringValue = ""
            showSymbol(nil)
            showPicture(data)
        case .dot:
            emoji.stringValue = ""
            showSymbol(nil)
            showPicture(nil)
        }
        emojiHolder.isHidden = { if case .dot = mark { return true } else { return false } }()
        dot.isHidden = !emojiHolder.isHidden
        symbol.contentTintColor = colors.textPrimary
        refreshInk()
        // Arc fills a hovered cell only when the dock has room; a squeezed one shows the icon instead.
        refreshFill(pressed || (hovered && !squeezed))
    }

    func setSwipeInk(_ ink: CGFloat?) {
        guard swipeInk != ink else { return }
        swipeInk = ink
        refreshInk(immediate: true)
    }

    private func refreshInk(immediate: Bool = false) {
        let ink = swipeInk ?? (lit ? 1 : 0)
        if emojiHolder.isHidden {
            let dim = SpaceDock.dotAlpha(dark: colors.isDark, lit: false)
            let full = SpaceDock.dotAlpha(dark: colors.isDark, lit: true)
            dot.backgroundColor = (colors.isDark ? NSColor.white : NSColor.black)
                .withAlphaComponent(dim + (full - dim) * ink).cgColor
        } else {
            // The samples already describe the animation. Do not have Core Animation lag behind the fingers.
            if immediate {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
            }
            emojiHolder.alphaValue = 0.45 + 0.55 * ink
            emojiHolder.layer?.filters = ink == 1 ? nil : [
                CIFilter(name: "CIColorControls", parameters: [kCIInputSaturationKey: 0.2 + 0.8 * ink])!
            ]
            if immediate { CATransaction.commit() }
        }
    }

    var debugInk: String {
        if emojiHolder.isHidden {
            return String(format: "dot=%.3f", dot.backgroundColor?.alpha ?? 0)
        }
        let saturation = emojiHolder.layer?.filters?.first
            .flatMap { ($0 as? CIFilter)?.value(forKey: kCIInputSaturationKey) as? NSNumber }?.doubleValue ?? 1
        return String(format: "icon=%.3f/%.3f", emojiHolder.alphaValue, saturation)
    }

    private func showSymbol(_ name: String?) {
        guard symbolName != name else { return }
        symbolName = name
        // Arc's planet, pizza and skull come from Ionicons (#944); an SF Symbol takes the view's configuration.
        symbol.image = name.flatMap { IoniconSpaceGlyph.image(forSymbol: $0, pointSize: 11) ?? NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        symbol.isHidden = name == nil
        // Down to fit a narrow sidebar's cell (#988); Arc's cells are wider than any icon, so it draws as is there.
        if symbol.superview == nil { symbol.imageScaling = .scaleProportionallyDown; emojiHolder.addSubview(symbol) }
    }

    private func showPicture(_ data: Data?) {
        guard pictureData != data else { return }
        pictureData = data
        picture.image = data.flatMap { SpaceIconImage.image($0, points: 16) }
        picture.isHidden = data == nil
        if picture.superview == nil { picture.imageScaling = .scaleProportionallyDown; emojiHolder.addSubview(picture) }
    }

    /// Arc's hovered/pressed cell on a dark space: white at ~7.8%, 6 pt corners.
    private func refreshFill(_ on: Bool? = nil) {
        let fill = colors.isDark ? NSColor.white.withAlphaComponent(0.078) : NSColor.black.withAlphaComponent(0.05)
        let show = targeted || (on ?? (lit && !selected))
        layer?.backgroundColor = (show ? fill : .clear).cgColor
    }

    override func layout() {
        super.layout()
        emojiHolder.frame = bounds
        // Arc's icon shows only in a cell of 22 pt or more (squeezed cells are dots), so it keeps its 13 pt there. A
        // narrow sidebar's dock (#988) keeps icons in narrower cells, drawn smaller, the emoji let out past the cell's
        // edges so the label doesn't clip its ink.
        let size = SpaceDock.iconSize(cellWidth: bounds.width)
        if emoji.font?.pointSize != size { emoji.font = .systemFont(ofSize: size) }
        let h = emoji.intrinsicContentSize.height
        let out: CGFloat = bounds.width < SpaceDock.openCellWidth ? 2 : 0
        emoji.frame = emoji.frameHoldingInk(NSRect(x: -out, y: (bounds.height - h) / 2, width: bounds.width + 2 * out, height: h))
        symbol.frame = bounds
        picture.frame = bounds
        symbol.symbolConfiguration = .init(pointSize: size - 2, weight: .medium)
        if case .dot(let d) = mark {
            dot.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            dot.cornerRadius = d / 2
            dot.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        // The agent's face on the space's icon, at its top right (Face on the space).
        if let face = agentFace, !face.isHidden {
            let side = face.frame.width > 0 ? face.frame.width : 12
            face.frame = NSRect(x: bounds.maxX - side + 2, y: bounds.maxY - side + 2, width: side, height: side)
        }
    }

    override func accessibilityPerformPress() -> Bool {
        store.focusSpace(spaceID, window: ui.windowID)
        return true
    }

    private func draggedID(_ info: NSDraggingInfo) -> UUID? {
        guard let data = info.draggingPasteboard.data(forType: .craSidebarItem),
              let d = try? JSONDecoder().decode(SidebarDragItem.self, from: data) else { return nil }
        return d.id
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard draggedID(sender) != nil else { return [] }
        targeted = true
        if !selected {
            let id = spaceID
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.targeted else { return }
                self.store.focusSpace(id, window: self.ui.windowID)
            }
        }
        return sender.draggingSourceOperationMask.contains(.move) ? .move : .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggedID(sender) == nil ? [] : (sender.draggingSourceOperationMask.contains(.move) ? .move : .copy)
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { targeted = false }
    override func draggingEnded(_ sender: NSDraggingInfo) { targeted = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        targeted = false
        guard let id = draggedID(sender) else { return false }
        // A picked tab takes the other picks along, as a drop in the list does.
        store.moveTabs(ui.group(for: id, in: store), toSpace: spaceID)
        if store.focusedSpaceID(window: ui.windowID) != spaceID { ui.clearPicks() }
        return true
    }

    // Arc's tip: the space's name, its profile in a pill, then Go to Space N's keys for the
    // space's place in the order (⌃1–⌃9, the user's own if rebound; none past the ninth).
    var text: String { agentTip ?? title }

    func showAgent(_ tip: String?) {
        guard tip != agentTip else { return }
        agentTip = tip
        if tip != nil, agentFace == nil {
            let face = AgentFaceView(side: 8, ownsPointer: false)
            addSubview(face)
            agentFace = face
        }
        agentFace?.isHidden = tip == nil
        if tip != nil { agentFace?.show(fill: colors.textPrimary) }
        needsLayout = true
    }
    var keys: [String] {
        guard let i = store.spaceOrder.firstIndex(of: spaceID), i < 9 else { return [] }
        return KeyBindingRegistry.shared.action("space\(i + 1)")?.primary?.caps ?? []
    }
    var badge: String? { store.profileName(store.space(spaceID)?.profileID) }
    // Arc 1.171: ~0.62 s after the pointer stops (two 120 Hz recordings, 3 Nov 2026), sooner
    // than a control's tip. Cra's panel takes ~0.07 s more to reach the screen.
    var idleDelay: TimeInterval { 0.55 }
    var placement: ArcTooltipPlacement { .above }
    var followsCursor: Bool { false }
    var subtitle: String? { nil }
    var optionText: String? { nil }
    var onShow: (() -> Void)? { nil }
    var screenFrame: NSRect { window?.convertToScreen(convert(bounds, to: nil)) ?? .zero }
    var hostWindow: NSWindow? { window }
}

/// The Library button (this fork: the `tray.full` symbol). Downloads show in the sidebar header's
/// card, not over this button.
final class LibraryButtonView: NSView {
    private let actions: SidebarActions
    private let glyph = NSImageView()
    private let tip: ArcTooltipAnchorView
    private var hovering = false { didSet { if hovering != oldValue { refresh() } } }
    var colors = SidebarColors() { didSet { if colors != oldValue { refresh() } } }

    init(ui: SidebarUIState, actions: SidebarActions) {
        self.actions = actions
        tip = ArcTooltipAnchorView(frame: .zero)
        super.init(frame: .zero)
        wantsLayer = true
        glyph.wantsLayer = true
        glyph.layer?.cornerRadius = 7
        glyph.layer?.cornerCurve = .continuous
        glyph.imageScaling = .scaleNone
        // This fork: a line symbol in the dock's glyph ink, like Settings beside it, instead of
        // Arc's drawn Library mark.
        glyph.image = SidebarSymbols.image("tray.full", size: 15, weight: .medium)
        addSubview(glyph)
        (tip.text, tip.keys) = ArcTooltipLabel.split("View Library (⇧⌘L)")
        tip.placement = .trailing
        addSubview(tip)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func refresh() {
        glyph.layer?.backgroundColor = (hovering ? colors.hoverFill : .clear).cgColor
        glyph.contentTintColor = colors.isDark ? NSColor.white.withAlphaComponent(0.55) : colors.glyph
    }

    override func layout() {
        super.layout()
        glyph.frame = bounds
        tip.frame = bounds
    }

    /// For `from://debug?downloadState`: whether the bin is up, and what a press on its right edge
    /// (outside the Library button) lands on, as the window's hit test finds it (#491).

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) {}
    /// Anywhere on it, the bin too: the Library, on Downloads while the bin is up. Cra's bin opened a Finder
    /// window, which Arc's never does (#1172).
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { actions.toggleLibrary() }
    }
}

/// An ArcMenu's colours from CraCore's tones (the + menu, the ••• menu, Back and Forward's history; #822).
extension SidebarCreationMenuColors {
    init(_ tones: ArcMenuTones) {
        func color(_ c: RGB) -> NSColor { NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1) }
        self.init(fill: color(tones.fill), hover: color(tones.hover), separator: color(tones.separator),
                  shortcut: color(tones.shortcut), disabled: color(tones.disabled), ink: color(tones.ink),
                  isDark: tones.ink == RGB(1, 1, 1))
    }
}
