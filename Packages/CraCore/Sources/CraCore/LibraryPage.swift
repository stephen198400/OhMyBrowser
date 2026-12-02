import Foundation

/// The Library's pages Cra has, in the order of Arc's rail (which also lists Easels and Boosts).
public enum LibraryPage: String, CaseIterable, Sendable {
    case media, downloads, easels, spaces, boosts, archive

    public var title: String {
        switch self {
        case .media: "Media"
        case .downloads: "Downloads"
        case .easels: "Easels"
        case .spaces: "Spaces"
        case .boosts: "Boosts"
        case .archive: "Archived Tabs"
        }
    }
    public var symbol: String {
        switch self {
        case .media: "photo.on.rectangle"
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
        case .media: .media
        case .downloads: .downloads
        case .easels: .easels
        case .spaces: .spaces
        case .boosts: .boosts
        case .archive: .archive
        }
    }
    public var searchPrompt: String {
        switch self {
        case .media: "Search Media…"
        case .downloads: "Search Downloads…"
        case .easels: "Search Easels…"
        case .boosts: "Search Boosts…"
        default: "Search Archive…"
        }
    }

    /// The pages a window's Library offers, in rail order. From keeps downloads in the sidebar header's card, so
    /// no window offers Downloads. An incognito window's has only Media and Easels, as Arc's does (#942): its
    /// spaces, Boosts and archive belong to the normal windows.
    public static func offered(incognito: Bool) -> [LibraryPage] {
        incognito ? [.media, .easels] : allCases.filter { $0 != .downloads }
    }

    /// The page a window shows when `page` is asked for: that one, or Media (the page a window starts on) when
    /// the window's Library doesn't offer it.
    public static func shown(_ page: LibraryPage, incognito: Bool) -> LibraryPage {
        offered(incognito: incognito).contains(page) ? page : .media
    }
}
