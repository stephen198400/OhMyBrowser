import Foundation

/// The menu bar's Cra menu between About Cra and Hide Cra, row for row as Arc's (read over
/// Accessibility, Arc 1.170, docs/arc-reverse-engineering.md "Check for Updates…"):
///
///     About Arc
///     ──
///     Settings…, Share Arc, Set as Default Browser
///     ──
///     Import from Another Browser…, Check for Updates…
///
/// Arc's Share Arc opens its "Share Arc with a friend" sheet on the window; Cra's Share Cra opens
/// Share Cra with a Friend (`ShareCra`), the sheet Settings' first tab and the Library's gift button
/// open. Rows are key-action identifiers, so the command bar finds each one too. Cra adds Clear
/// Browsing Data… (Chrome's row). OhMyBrowser has no import or agents, so the second section is
/// Check for Updates… alone.
public enum AppMenu {
    public static let sections: [[String]] = [
        ["settings", "shareCra", "setDefaultBrowser", "clearBrowsingData"],
        ["checkForUpdates"],
    ]
}
