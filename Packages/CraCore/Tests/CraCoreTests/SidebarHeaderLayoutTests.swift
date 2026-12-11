import CraCore
import Testing

/// The sidebar header row: the traffic lights and the downloads button. Arc's header layouts
/// (issue #287: toggle and ← → ↻, or ← → ••• under 212 pt) are gone; the toolbar has the
/// navigation (ToolbarComposition).
struct SidebarHeaderLayoutTests {
    @Test func theRowHoldsOnlyDownloads() {
        #expect(SidebarHeaderLayout.items() == [.downloads])
        #expect(SidebarHeaderLayout.items(developerPage: true) == [.downloads], "a Developer Mode page adds no navigation")
        #expect(!SidebarHeaderLayout.isNarrow(width: 212) && SidebarHeaderLayout.isNarrow(width: 211))
    }

    /// The ••• popover's tones from Arc's "Lab" theme (shadedDark 0.437, 0.336, −0.080):
    /// fill (17, 13, 0) and hovered row (81, 70, 26), within a channel step.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/287"))
    func moreMenuTones() {
        let ink = RGB(0.437, 0.336, -0.080)
        func bytes(_ c: RGB) -> [Double] { [c.r, c.g, c.b].map { ($0 * 255).rounded() } }
        let fill = bytes(SidebarMoreMenu.fill(shadedDark: ink)), hi = bytes(SidebarMoreMenu.highlight(shadedDark: ink))
        for (got, want) in zip(fill + hi, [17, 13, 0, 81, 70, 26] as [Double]) { #expect(abs(got - want) <= 2) }
        #expect(SidebarMoreMenu.height(rows: 2) == 96)
    }

    /// #822: the ••• menu is Arc's ArcMenu, the + menu's, whose dark tones it measured ((17,13,0) and (81,70,26) on the
    /// gold space, (5,6,39) and (47,51,145) on JYSK, both the + menu's). In Light mode it takes the space's light palette
    /// with black titles, as the + menu does (Arc 1.174.2, 26 Nov 2026); in Dark mode it keeps what was measured.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/822"))
    func moreMenuFollowsTheMacsAppearance() {
        let gold = SpaceTheme(colors: ["#E9B300"], intensity: 0.5, noise: 0, appearance: "light")
        let light = SidebarMoreMenu.tones(theme: gold, dark: false)
        #expect(light == ArcMenuTones(theme: gold, dark: false))
        #expect(min(light.fill.r, light.fill.g, light.fill.b) > 0.9, "light fill: \(light.fill)")
        #expect(light.ink == .black)
        let dark = SidebarMoreMenu.tones(theme: gold, dark: true)
        #expect(dark.fill == SidebarMoreMenu.fill(shadedDark: gold.shadedDark))
        #expect(dark.hover == SidebarMoreMenu.highlight(shadedDark: gold.shadedDark))
        #expect(dark.ink == .white && dark.disabled == ArcMenuTones.disabledInk)
    }

    /// A sidebar under 212 pt folds the toggle and Reload into ••• as Arc 1.17x does (measured on Arc from 274 pt down to
    /// its 164 pt minimum, 9 Nov 2026). The report showed a sidebar about 186 pt wide (a 372 px 2x screenshot): Arc's
    /// narrow layout, kept on purpose (#1021). At 212 pt and wider the toggle and ← → ↻ show.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1021"))
    func aSkinnySidebarFoldsReloadIntoMoreAsArcDoes() {
        #expect(SidebarHeaderLayout.isNarrow(width: 186))
        #expect(SidebarHeaderLayout.isNarrow(width: 211))
        #expect(!SidebarHeaderLayout.isNarrow(width: 212))
    }

    /// Discussion #1336: on a Developer Mode page Arc's narrow ••• lists Reload ⌘R, Force Reload ⇧⌘R, Clear Cookies and
    /// Toggle Sidebar ⌘S (the reporter's Arc screenshot, 7 Dec 2026); elsewhere only Reload and Toggle Sidebar (Arc 1.17x,
    /// 9 Nov 2026). Rows are key-action ids with Arc's titles, so the shortcuts are the registry's. (The issues URL opens the discussion.)
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1336"))
    func developerModeAddsForceReloadAndClearCookiesToMore() {
        #expect(SidebarMoreMenu.rows(developerMode: false).map(\.action) == ["reload", "toggleSidebar"])
        let dev = SidebarMoreMenu.rows(developerMode: true)
        #expect(dev.map(\.action) == ["reload", "hardReload", "clearCookies", "toggleSidebar"])
        #expect(dev.map(\.title) == ["Reload", "Force Reload", "Clear Cookies", "Toggle Sidebar"])
        #expect(dev.map(\.needsTab) == [true, true, true, false], "the page rows dim with no tab, as Reload does")
        #expect(SidebarMoreMenu.height(rows: dev.count) == 176)
    }
}
