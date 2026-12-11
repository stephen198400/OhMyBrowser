import AppKit
import UniformTypeIdentifiers

/// Chromium-family browsers on this Mac, by their "User Data" folder: where File ▸ Import
/// Bookmarks… reads Bookmarks files (BookmarkImport) and where NativeMessagingHosts finds the
/// manifests desktop apps install.
struct ChromiumBrowser {
    let id: String
    let name: String
    let bundleID: String
    let dataDir: URL

    private static func at(_ id: String, _ name: String, _ bundleID: String, _ path: String) -> ChromiumBrowser {
        let support = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return ChromiumBrowser(id: id, name: name, bundleID: bundleID, dataDir: support.appendingPathComponent(path, isDirectory: true))
    }

    /// Chrome first: it is where every app installs its native messaging hosts.
    static let all: [ChromiumBrowser] = [
        at("chrome", "Chrome", "com.google.Chrome", "Google/Chrome"),
        at("brave", "Brave", "com.brave.Browser", "BraveSoftware/Brave-Browser"),
        at("edge", "Edge", "com.microsoft.edgemac", "Microsoft Edge"),
        at("opera", "Opera", "com.operasoftware.Opera", "com.operasoftware.Opera"),
        at("operagx", "Opera GX", "com.operasoftware.OperaGX", "com.operasoftware.OperaGX"),
        at("vivaldi", "Vivaldi", "com.vivaldi.Vivaldi", "Vivaldi"),
        at("chromium", "Chromium", "org.chromium.Chromium", "Chromium"),
        at("helium", "Helium", "net.imput.helium", "net.imput.helium"),
    ]

    /// Arc and Dia keep their Chromium profiles a level down; only their native messaging hosts
    /// are read.
    static let arc = at("arc", "Arc", "company.thebrowser.Browser", "Arc/User Data")
    static let dia = at("dia", "Dia", "company.thebrowser.dia", "Dia/User Data")

    var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }
}
