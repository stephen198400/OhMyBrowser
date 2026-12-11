import AppKit
import CraCEF

/// A page Cra draws itself (an Easel) instead of a website.
@MainActor
protocol NativePage: AnyObject {
    func owns(_ url: String) -> Bool
}

/// Chromium-only page engine factory (with NativePage hook for Easels).
@MainActor
enum PageEngines {
    static var nativePage: ((_ frame: NSRect, _ url: String, _ delegate: CraBrowserDelegate?, _ incognito: Bool, _ profilePath: String?) -> CraBrowser?)?
    static var isNativePage: ((_ url: String) -> Bool)?

    static func engine(for url: String, tab: UUID? = nil) -> PageEngine { .chromium }
    static func engine(of browser: CraBrowser) -> PageEngine { .chromium }
    static func protectedMediaService(of browser: CraBrowser) -> String? { nil }
    static func isInOwnFullscreen(_ browser: CraBrowser) -> Bool { false }
    static func savesHistory(_ browser: CraBrowser) -> Bool { !(browser is NativePage) }

    static func makeBrowser(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool,
                            profilePath: String?, opener: CraBrowser? = nil, history: PageHistory? = nil, tab: UUID? = nil) -> CraBrowser {
        if let url, let page = nativePage?(frame, url, delegate, incognito, profilePath) { return page }
        let restored = url.flatMap { u in history.flatMap { !incognito && $0.restores(into: .chromium, at: u) ? $0 : nil } }
        guard let url, let restored else {
            return CraBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
        return CraBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath,
                          history: ["history": restored.state.base64EncodedString(), "index": restored.index])
    }

    static func spareFill(url: String, incognito: Bool, history: PageHistory?, tab: UUID? = nil) -> (canTake: Bool, history: [String: Any]?) {
        guard SparePage.canTake(engine: .chromium, isEasel: isNativePage?(url) ?? false, incognito: incognito) else { return (false, nil) }
        let restored = history.flatMap { $0.restores(into: .chromium, at: url) ? $0 : nil }
        return (true, restored.map { ["history": $0.state.base64EncodedString(), "index": $0.index] })
    }

    static func handoffTarget(from browser: CraBrowser, to url: String, method: String, tab: UUID? = nil) -> PageEngine? {
        if let page = browser as? NativePage { return page.owns(url) ? nil : .chromium }
        return nil
    }
}
