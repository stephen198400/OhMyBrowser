import Foundation
import CraCore
import Testing

struct SFSymbolCatalogTests {
    private let catalog = SFSymbolCatalog(platform: .macOS, version: OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0))

    @Test func curatedCatalogLoadsAndSearches() {
        #expect(catalog.symbols.count >= 50)
        #expect(catalog.symbols.contains("folder"))
        #expect(catalog.symbols.contains("house"))
        #expect(catalog.search("home").contains("house"))
        #expect(catalog.search("star").first == "star")
        #expect(!catalog.categories.isEmpty)
    }
}
