import Foundation

/// The Library's pages Cra has, in the order of Arc's rail (which also lists Easels and Boosts).
public enum LibraryPage: String, CaseIterable, Sendable {
    case downloads, easels, spaces, boosts, archive

    public var title: String {
        switch self {
        case .downloads: "Downloads"
        case .easels: "Easels"
        case .spaces: "Spaces"
        case .boosts: "Boosts"
        case .archive: "Archived Tabs"
        }
    }
    public var symbol: String {
        switch self {
        case .downloads: "arrow.down.circle"
        case .easels: "pencil.and.scribble"
        case .spaces: "square.on.square"
        case .boosts: "paintbrush.pointed"
        case .archive: "archivebox"
        }
    }
    /// Its icon on the rail (Cra's own drawing, moving as Arc's does).
    public var railIcon: LibraryRailIcon {
        switch self {
        case .downloads: .downloads
        case .easels: .easels
        case .spaces: .spaces
        case .boosts: .boosts
        case .archive: .archive
        }
    }
    public var searchPrompt: String {
        switch self {
        case .downloads: "Search Downloads…"
        case .easels: "Search Easels…"
        case .boosts: "Search Boosts…"
        default: "Search Archive…"
        }
    }

    public static func offered(incognito: Bool) -> [LibraryPage] {
        incognito ? [.easels] : allCases.filter { $0 != .downloads }
    }

    public static func shown(_ page: LibraryPage, incognito: Bool) -> LibraryPage {
        offered(incognito: incognito).contains(page) ? page : .easels
    }
}
