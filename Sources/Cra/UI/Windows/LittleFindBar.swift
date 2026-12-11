import AppKit
import CraCEF

/// Plain Find-in-page bar for a Little Window or Peek.
@MainActor
final class LittleFindBar {
    let overlay = OverlayState()
    private var findState = PageFind.State()
    private var panel: FindBarPanel?
    private var findView: NSView?
    private let window: () -> NSWindow?
    private let browser: () -> CraBrowser?
    private let pageArea: () -> (rect: NSRect, cover: CGFloat)?
    private let clock: Scheduler?
    private var selectionWait: ScheduledWork?

    init(window: @escaping () -> NSWindow?, browser: @escaping () -> CraBrowser?, page: @escaping () -> (rect: NSRect, cover: CGFloat)?,
         store: SidebarStore? = nil, clock: Scheduler? = nil,
         spaceID: @escaping () -> UUID? = { nil }, tone: @escaping () -> String = { "#DDDDDD" }) {
        self.window = window
        self.browser = browser
        self.pageArea = page
        self.clock = clock
        overlay.onFindQueryChange = { [weak self] query in
            guard let self, self.overlay.findVisible else { return }
            self.find(query, forward: true)
        }
    }

    var isShown: Bool { overlay.findVisible }

    func perform(_ command: FindCommand) {
        switch command.effect(barShown: overlay.findVisible) {
        case .showBar where command.showsBarWithSelection(barHasKeys: panel?.isKeyWindow == true): showSearchingSelection()
        case .showBar: show()
        case .search(let forward): find(overlay.findQuery, forward: forward)
        case .searchSelection: useSelection()
        }
    }

    func show(focus: Bool = true) {
        guard let window = window() else { return }
        let opening = !overlay.findVisible
        if opening { stop(clearSelection: false) }
        overlay.findVisible = true
        if opening, !overlay.findQuery.isEmpty { find(overlay.findQuery, forward: true) }
        if focus { overlay.findFocusToken += 1 }
        let panel = self.panel ?? makePanel()
        if panel.parent !== window { window.addChildWindow(panel, ordered: .above) }
        refit()
        if focus { panel.makeKeyAndOrderFront(nil) } else { panel.orderFront(nil) }
    }

    func hide(refocus: Bool = true) {
        guard overlay.findVisible else { return }
        overlay.findVisible = false
        overlay.findMatchCount = nil
        stop(clearSelection: true)
        guard let panel else { return }
        let hadKeys = panel.isKeyWindow
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        if refocus, hadKeys, let window = window() {
            window.makeKey()
            if let b = browser() {
                if let host = b.hostWindow, host.parent === window { host.makeKey() }
                else if let render = EmbeddedPages.renderView(in: b.containerView) { window.makeFirstResponder(render) }
                b.setFocused(true)
            }
        }
    }

    func refit() {
        guard overlay.findVisible, let panel, let page = pageArea() else { return }
        let frame = FindBarPlacement.frame(page: page.rect, size: CraMetrics.findBarSize, inset: CraMetrics.findBarInset, toolbarOverPage: page.cover)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    func pageChanged() {
        stop(clearSelection: false)
        overlay.findMatchCount = nil
        overlay.findActiveMatch = 0
    }

    func addressChanged() {}
    func pageUpdated() {}

    func close() {
        hide(refocus: false)
        panel = nil
        findView = nil
    }

    func find(_ query: String, forward: Bool) {
        guard !query.replacingOccurrences(of: "\r", with: "").isEmpty else { stop(clearSelection: true); return }
        guard let b = browser() else { return }
        let request = findState.begin(query, matchCase: false)
        b.findText(query, forward: forward, matchCase: false, findNext: true, generation: request.id, quote: false)
    }

    func accept(count: Int, activeMatch: Int, generation: UUID, quote: Bool, identifier: Int, finalUpdate: Bool) {
        guard findState.accept(generation, quote: quote, identifier: identifier, count: count, activeMatch: activeMatch, finalUpdate: finalUpdate),
              overlay.findVisible else { return }
        overlay.findMatchCount = findState.count
        overlay.findActiveMatch = findState.activeMatch
    }

    private func useSelection() {
        readSelection { [weak self] selection in
            let text = (selection ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard let self, !text.isEmpty else { return }
            let pb = NSPasteboard(name: .find)
            pb.clearContents()
            pb.setString(text, forType: .string)
            self.show(searching: text)
        }
    }

    private func showSearchingSelection() {
        selectionWait?.cancel()
        let wait = (clock ?? LiveScheduler.shared).after(FindCommand.selectionWait) { [weak self] in
            self?.selectionWait = nil
            self?.show()
        }
        selectionWait = wait
        let asked = readSelection(params: FindCommand.selectionParams) { [weak self] selection in
            guard let self, self.selectionWait === wait else { return }
            wait.cancel()
            self.selectionWait = nil
            if let query = selection.flatMap(FindCommand.query(fromSelection:)) { self.show(searching: query) } else { self.show() }
        }
        if !asked {
            wait.cancel()
            selectionWait = nil
            show()
        }
    }

    private func show(searching text: String) {
        let needsSearch = overlay.findVisible && overlay.findQuery == text
        overlay.findQuery = text
        show()
        if needsSearch { find(text, forward: true) }
    }

    @discardableResult
    private func readSelection(params: String = #"{"expression":"getSelection().toString()","returnByValue":true}"#,
                               _ done: @escaping (String?) -> Void) -> Bool {
        guard let b = browser() else { return false }
        b.sendDevToolsMethod("Runtime.evaluate", params: params) { [weak self, weak b] result, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let b, self.browser() === b else { done(nil); return }
                let o = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                done((o?["result"] as? [String: Any])?["value"] as? String ?? "")
            }
        }
        return true
    }

    private func stop(clearSelection: Bool) {
        findState.clear()
        browser()?.stopFinding(clearSelection)
    }

    private func makePanel() -> FindBarPanel {
        let panel = FindBarPanel()
        let view = FindBarView(overlay: overlay, onFind: { [weak self] q, forward in
                                   self?.find(q, forward: forward)
                               },
                               onClose: { [weak self] in self?.hide() })
        view.frame = panel.contentView!.bounds
        view.autoresizingMask = [.width, .height]
        panel.contentView!.addSubview(view)
        findView = view
        panel.appearance = window()?.appearance
        self.panel = panel
        return panel
    }
}
