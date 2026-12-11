import AppKit
import CraCEF
import SwiftUI

/// Dia's Profiles pane (and Arc's Profiles preferences): the profiles and how many spaces
/// use each, "Create Profile…" under the card. A space picks its profile in Edit Space.
/// Arc only deletes profiles no space uses, and never Default.
struct ProfilesPane: View {
    let nav: SettingsNavigation
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store

    @State private var spellCheckChanges = 0

    var body: some View {
        SettingsCardPane {
            SettingsHeader("Profiles")
            SettingsCard {
                row(name: store.profileName(nil), profileID: nil) { Button("Rename…") { rename(nil) } }
                archiveRow(profileID: nil)
                ForEach(store.profiles) { p in
                    SettingsCardDivider()
                    row(name: p.name, profileID: p.id) {
                        Button("Rename…") { rename(p.id) }
                        Button("Delete…") { delete(p) }
                            .disabled(!store.spaces(usingProfile: p.id).isEmpty)
                    }
                    archiveRow(profileID: p.id)
                }
            }
            HStack {
                Button("Create Profile…") { actions.newProfile() }
                Spacer()
            }
            .padding(.top, 7.5)
            SettingsFootnote("Profiles help keep your data separate across Spaces, like logins, cookies and site data. You can use any Profile across one or more Spaces: choose Spaces ▸ Change Profile, or Set Profile on a Space's menu. Spaces on the same Profile share their logins. Only Profiles not assigned to any Spaces can be deleted.")
            // Arc's per-profile Download location (DownloadLocationView: the folder, Ask
            // Where to Save, Other…), GitHub #190.
            SettingsHeader("Downloads").padding(.top, 20)
            SettingsCard {
                downloadRow(name: "Default", profileID: nil)
                ForEach(store.profiles) { p in
                    SettingsCardDivider()
                    downloadRow(name: p.name, profileID: p.id)
                }
            }
            SettingsFootnote("Where each Profile saves downloaded files. Choose Ask Where to Save Each File to pick a place every time.")
            // Each profile's own search engine, as in Arc (#1057).
            SettingsHeader("Search Engine").padding(.top, 20)
            SettingsCard {
                searchEngineRow(name: "Default", profileID: nil)
                ForEach(store.profiles) { p in
                    SettingsCardDivider()
                    searchEngineRow(name: p.name, profileID: p.id)
                }
            }
            SettingsFootnote("What each Profile searches when you type something that isn’t an address in the command bar.")
            // Chromium's per-profile website languages (#209); Arc leaves them to arc://settings/languages.
            SettingsHeader("Languages").padding(.top, 20)
            SettingsCard {
                languageRow(name: "Default", profileID: nil)
                spellCheckRow(profileID: nil)
                ForEach(store.profiles) { p in
                    SettingsCardDivider()
                    languageRow(name: p.name, profileID: p.id)
                    spellCheckRow(profileID: p.id)
                }
            }
            .id(nav.shown)  // read again each time Settings comes up: Chromium's page may have changed them
            SettingsFootnote("The languages websites show their pages in for each Profile, most wanted first. Change opens Chromium’s language settings for that Profile. OhMyBrowser itself stays in English.")
            // Arc's Profiles ▸ "Your Data and Settings": Chromium's pages for the profile.
            SettingsHeader("Your Data and Settings").padding(.top, 20)
            SettingsCard {
                ForEach(Array(Self.dataPages.enumerated()), id: \.offset) { i, page in
                    if i > 0 { SettingsCardDivider() }
                    dataRow(page)
                }
            }
        }
    }

    /// Arc's four rows, in its order, with the Chromium page each opens.
    static let dataPages: [(title: String, symbol: String, url: String)] = [
        ("Privacy and Security", "lock.fill", "chrome://settings/privacy"),
        ("Passwords", "key.fill", "chrome://password-manager/passwords"),
        ("Credit Cards", "creditcard.and.123", "chrome://settings/payments"),
        ("Notifications", "bell.fill", "chrome://settings/content/notifications"),
    ]

    private func dataRow(_ page: (title: String, symbol: String, url: String)) -> some View {
        SettingsCardRow {
            Label(page.title, systemImage: page.symbol).font(.system(size: 13))
        } trailing: {
            if store.profiles.isEmpty {
                Button("Open") { actions.openProfilePage(page.url, nil) }
            } else {
                // One set of pages per Profile: pick whose.
                Menu("Open") {
                    Button("Default") { actions.openProfilePage(page.url, nil) }
                    ForEach(store.profiles) { p in Button(p.name) { actions.openProfilePage(page.url, p.id) } }
                }
                .fixedSize()
            }
        }
    }

    private enum DownloadChoice: Hashable { case folder, ask, other }

    private func downloadRow(name: String, profileID: UUID?) -> some View {
        let location = store.settings.downloadLocation(profileID: profileID)
        let folder = DownloadDestinations.folder(profileID: profileID)
        let choice = Binding<DownloadChoice>(
            get: { location.askWhereToSave ? .ask : .folder },
            set: { picked in
                var l = store.settings.downloadLocation(profileID: profileID)
                switch picked {
                case .folder: l.askWhereToSave = false
                case .ask: l.askWhereToSave = true
                case .other:
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.canCreateDirectories = true
                    panel.directoryURL = folder
                    panel.prompt = "Select"
                    panel.message = "Choose where \(name) saves downloaded files."
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    l.folder = url.standardizedFileURL.path == DownloadDestinations.downloadsFolder.standardizedFileURL.path ? nil : url.path
                    l.askWhereToSave = false
                    // A new folder is where the save panel starts too, as Chrome's does (#1091).
                    l.lastSaveFolder = nil
                }
                store.settings.setDownloadLocation(l, profileID: profileID)
            })
        return SettingsCardRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13))
                Text("Download location").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        } trailing: {
            Picker("Download location", selection: choice) {
                Label(FileManager.default.displayName(atPath: folder.path), systemImage: "folder").tag(DownloadChoice.folder)
                Text("Ask Where to Save Each File").tag(DownloadChoice.ask)
                Divider()
                Text("Other…").tag(DownloadChoice.other)
            }
            .labelsHidden()
            .frame(width: 200)
            .help(folder.path)
        }
    }

    private func archiveRow(profileID: UUID?) -> some View {
        let choice = Binding(
            get: { store.settings.autoArchive(profileID: profileID) },
            set: { store.settings.setAutoArchive($0, profileID: profileID, otherProfiles: store.profiles.map(\.id)) })
        return SettingsCardRow {
            Text("Archive tabs after").font(.system(size: 13))
        } trailing: {
            SettingsInlinePicker(label: "Archive tabs after", selection: choice) {
                ForEach(AutoArchiveThreshold.allCases) { Text($0.label).tag(AutoArchiveChoice.after($0)) }
                Text("Never").tag(AutoArchiveChoice.never)
            }
        }
    }

    private func searchEngineRow(name: String, profileID: UUID?) -> some View {
        SettingsCardRow { Text(name).font(.system(size: 13)) } trailing: { SearchEnginePicker(store: store, profileID: profileID) }
    }

    private func languageRow(name: String, profileID: UUID?) -> some View {
        let summary = BrowserLanguages.summary(languages(profileID: profileID))
        let hasSpace = !store.spaces(usingProfile: profileID).isEmpty
        return SettingsCardRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13))
                Text(summary.isEmpty ? "Chromium’s default languages" : summary)
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    .help(summary)
            }
        } trailing: {
            Button("Change…") { actions.openProfilePage(BrowserLanguages.settingsPage, profileID) }
                .disabled(!hasSpace)
                .help(hasSpace ? "Open Chromium’s language settings for \(name)." : "Set \(name) on a Space first.")
        }
    }

    /// Chromium's "Spell check" (chrome://settings/languages), per profile: off, text fields stop
    /// underlining words their languages don't know (#715).
    private func spellCheckRow(profileID: UUID?) -> some View {
        let path = store.profilePath(profile: profileID)
        let hasSpace = !store.spaces(usingProfile: profileID).isEmpty
        _ = spellCheckChanges
        let on = Binding<Bool>(
            get: { SpellCheckSetting.isOn(profilePath: path) },
            set: { SpellCheckSetting.set($0, profilePath: path); spellCheckChanges += 1 })
        return SettingsCardRow {
            VStack(alignment: .leading, spacing: 2) {
                Text("Check spelling while typing").font(.system(size: 13))
                Text("Underlines misspelled words in text fields, in the website languages above.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } trailing: {
            Toggle("Check spelling while typing", isOn: on).toggleStyle(.switch).labelsHidden()
                .disabled(!hasSpace)
                .help(hasSpace ? "" : "Set this Profile on a Space first.")
        }
    }

    /// What Chromium holds for the profile now, else what its Preferences file saved (a profile no
    /// page has loaded in since launch).
    private func languages(profileID: UUID?) -> [String] {
        let path = store.profilePath(profile: profileID)
        if let json = CraCEFRuntime.preference(BrowserLanguages.pref, forProfile: path) {
            return BrowserLanguages.codes(json)
        }
        let folder = path.map { URL(fileURLWithPath: $0) } ?? AppPaths.chromiumCache.appendingPathComponent("Default")
        return (try? Data(contentsOf: folder.appendingPathComponent("Preferences")))
            .flatMap(BrowserLanguages.codes(preferencesFile:)) ?? []
    }

    private func rename(_ id: UUID?) {
        guard let window = AppDialog.parentWindow else { return }
        let dialog = AppDialog(title: "Rename your Profile",
                               message: "This won’t affect the names of any of the Spaces associated with this Profile.",
                               actions: [DialogAction("Save"), .cancel], input: store.profileName(id), placeholder: "Profile name", requiresInput: true,
                               icon: .none, width: 496, buttonSpacing: 30, buttonOutset: 0)
        dialog.present(over: window) { response in
            guard response == .alertFirstButtonReturn, let name = dialog.input else { return }
            store.renameProfile(id, to: name)
        }
    }

    private func delete(_ profile: BrowserProfile) {
        guard let window = AppDialog.parentWindow else { return }
        let dialog = AppDialog(title: "Delete “\(profile.name)”?",
                               message: "Deleting this Profile will permanently remove any cookies, history, preferences, and logins that belong to it.",
                               actions: [DialogAction("Delete Profile", role: .destructive), .cancel])
        dialog.present(over: window) { response in
            if response == .alertFirstButtonReturn { store.deleteProfile(profile.id) }
        }
    }

    private func row<Trailing: View>(name: String, profileID: UUID?, @ViewBuilder trailing: () -> Trailing) -> some View {
        let spaces = store.spaces(usingProfile: profileID)
        return SettingsCardRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13))
                Text(spaces.isEmpty ? "No Spaces" : spaces.map(\.labeled).joined(separator: ", "))
                    .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
        } trailing: {
            HStack(spacing: 6) { trailing() }
        }
    }
}
