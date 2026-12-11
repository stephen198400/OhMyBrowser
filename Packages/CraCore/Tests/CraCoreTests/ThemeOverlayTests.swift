import CraCore
import Foundation
import Testing

/// Arc's grain dial has a texture as well as an amount: a click on its centre goes fine grain → sand → denim, and Arc
/// saves it as the theme's `modifiers.overlay` beside `noiseFactor`. Cra had the grain only (GitHub #1293).
struct ThemeOverlayTests {
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1293"))
    func theDialsCentreGoesThroughArcsThreeTextures() {
        #expect(ThemeOverlay.grain.next == .sand)
        #expect(ThemeOverlay.sand.next == .denim)
        #expect(ThemeOverlay.denim.next == .grain)
        // Tweed (in Arc's files, not on its dial) goes on to grain like the last one.
        #expect(ThemeOverlay.tweed.next == .grain)
        #expect(ThemeOverlay.dial == [.grain, .sand, .denim])
    }

    /// A theme saved before has no overlay and reads as grain; grain is saved as nothing, so every existing file
    /// reads and saves as it did (CLAUDE.md rule 4), and only a sand, denim or tweed theme carries the key.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1293"))
    func grainIsWhatAThemeWithoutOneHasAndIsntWritten() throws {
        let old = try JSONDecoder().decode(SpaceTheme.self, from: Data(##"{"colors":["#111111","#222222"],"intensity":0.5,"noise":0.3,"appearance":"dark"}"##.utf8))
        #expect(old.texture == .grain)
        var t = old
        t.texture = .grain
        let saved = String(decoding: try JSONEncoder().encode(t), as: UTF8.self)
        #expect(!saved.contains("overlay"))
        t.texture = .denim
        let denim = try JSONEncoder().encode(t)
        #expect(String(decoding: denim, as: UTF8.self).contains(#""overlay":"denim""#))
        #expect(try JSONDecoder().decode(SpaceTheme.self, from: denim).texture == .denim)
        // One this Cra doesn't know reads as grain, not a failed sidebar.json.
        let unknown = ##"{"colors":["#111111"],"intensity":0.5,"noise":0.3,"appearance":"dark","overlay":"velvet"}"##
        #expect(try JSONDecoder().decode(SpaceTheme.self, from: Data(unknown.utf8)).texture == .grain)
    }

    /// A grain layer under one 8-bit step changes no pixel but still costs a full-window blend every frame (#1068).
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1068"))
    func grainUnderOneStepIsntDrawn() {
        #expect(!ThemeOverlay.isVisible(opacity: 0))
        #expect(!ThemeOverlay.isVisible(opacity: 0.5 / 255))
        #expect(ThemeOverlay.isVisible(opacity: 1.0 / 255))
        #expect(ThemeOverlay.isVisible(opacity: 0.1))
    }
}
