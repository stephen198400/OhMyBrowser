import CraCore
import Testing

struct AppMenuTests {
    @Test func updatesKeepTheirSection() {
        #expect(AppMenu.sections.count == 2)
        #expect(AppMenu.sections[1] == ["checkForUpdates"])
    }
}
