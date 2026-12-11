import CraCEF
import SwiftUI

/// Settings ▸ Advanced: Dia's Advanced pane (Automatically update, Address Bar routing, When quitting) plus Arc's Advanced switches (sound effects, theme data, window dragging, Boosts)
/// and Cra's own (page engine, bookmark import and export, local agents). None of them changes how Cra
/// looks, so each is a plain row (name, what it does, control); About closes the pane.
struct AdvancedPane: View {
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store
    @State private var showsSiteEngines = false

    var body: some View {
        @Bindable var store = store
        @Bindable var updater = SoftwareUpdater.shared
        let newLittleWindow = KeyBindingRegistry.shared.action("newLittleWindow")?.primary?.display ?? "⌥⌘N"
        SettingsCardPane {
            SettingsHeader("From")
            SettingsFeatureCard {
                SettingsToggleRow("Automatic updates",
                                  detail: "From downloads new versions in the background and installs them the next time it opens.",
                                  isOn: $updater.automaticallyUpdates, enabled: updater.isAvailable) {
                    HStack(spacing: 8) {
                        Button("Check for Updates…") { updater.checkForUpdates(nil) }
                            .disabled(!updater.isAvailable)
                        Text(updater.lastCheckSummary).foregroundStyle(.secondary)
                    }
                }
                SettingsCardDivider()
                SettingsToggleRow("Chrome engine for pages",
                                  detail: "Pages run on Chromium, with Chrome extensions and Chrome DevTools. Takes effect when From restarts.",
                                  isOn: $store.settings.chromeEngine)
                SettingsCardDivider()
                // GitHub #1203, not in Arc: Chromium or Safari's engine for any site, set in its Site Control Center.
                SettingsPlainRow("Sites with their own engine",
                                 detail: "Sites you set to Safari’s engine, or back to Chromium, from their site controls or the command bar. Safari’s engine has no Chrome extensions.",
                                 trailing: { Button("Sites…") { showsSiteEngines = true } })
                SettingsCardDivider()
                // GitHub #1068, not in Arc: the see-through window's shadow kept macOS redrawing an idle window on some Macs.
                SettingsPlainRow("Power saving mode",
                                 detail: "See-through windows go without their shadow, so macOS doesn’t keep redrawing an idle window, and a page loading in a window behind shows its loading bar still. On some Macs that saves a few watts. The window loses its outline against what’s behind it. On battery does this only while the Mac runs on its battery.",
                                 trailing: {
                                     Picker("Power saving mode", selection: $store.settings.powerSaving) {
                                         ForEach(PowerSaving.allCases, id: \.self) { Text($0.title).tag($0) }
                                     }
                                     .labelsHidden().fixedSize()
                                 })
            }

            SettingsHeader("Videos").padding(.top, 20)
            SettingsFeatureCard {
                // Discord #ideas (9 Dec 2026), not in Arc: Arc takes the whole window full screen with the video.
                SettingsToggleRow("Full-screen videos in their own Space",
                                  detail: "A video you make full screen gets a Space of its own, and the browser window stays where it was. Swipe with three fingers or press ⌃← or ⌃→ to go between them. Its tab says where it is. Esc, the player’s exit button or closing the tab brings the video back.",
                                  isOn: $store.settings.fullscreenVideosOwnSpace)
            }

            SettingsHeader("Search").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Ask on Page",
                                  detail: AskOnPageModelAvailability.shared.modelAvailable
                                    ? "Use ⌘F to ask about the current page with Apple Intelligence on this Mac."
                                    : "Requires Apple Intelligence on this Mac. ⌘F opens Find while the model is unavailable.",
                                  isOn: $store.settings.askOnPage)
                SettingsCardDivider()
                SettingsPlainRow("Search engine",
                                   detail: "What you type in the command bar that isn’t an address is searched for here, in the Default Profile. Other Profiles pick theirs in Profiles.",
                                   trailing: { EmptyView() }) {
                    HStack(spacing: 8) {
                        SearchEnginePicker(store: store, profileID: nil)
                        Button("Manage Search Engines…") { actions.openURL(SearchEngines.settingsPage) }
                    }
                }
                SettingsCardDivider()
                SettingsToggleRow("Search suggestions",
                                  detail: "As you type, the command bar lists what your search engine suggests. What you type is sent to it.",
                                  isOn: $store.settings.searchSuggestions)
                SettingsCardDivider()
                // GitHub #1333, not in Arc: Arc's bar lists five recent tabs and fifteen results.
                SettingsPlainRow("Recent tabs",
                                 detail: "How many recent tabs the command bar lists before you type. Five show at once; scroll or use the arrow keys for the rest.",
                                 trailing: {
                                     Picker("Recent tabs", selection: $store.settings.commandBarRecentRows) {
                                         ForEach(CommandBarRowWindow.recentRowChoices, id: \.self) { Text("\($0)").tag($0) }
                                     }
                                     .labelsHidden().fixedSize()
                                 })
                SettingsCardDivider()
                SettingsPlainRow("Results",
                                 detail: "How many results the command bar lists once you type. Five show at once; scroll or use the arrow keys for the rest.",
                                 trailing: {
                                     Picker("Results", selection: $store.settings.commandBarRows) {
                                         ForEach(CommandBarRowWindow.rowChoices, id: \.self) { Text("\($0)").tag($0) }
                                     }
                                     .labelsHidden().fixedSize()
                                 })
                SettingsCardDivider()
                // GitHub #307, not in Arc: ⌘T finds tabs in the window's space only.
                SettingsToggleRow("Only this space’s tabs",
                                  detail: "The command bar finds open tabs in the space you’re in, not in all your spaces.",
                                  isOn: $store.settings.commandBarCurrentSpaceOnly)
            }

            SettingsHeader("Websites").padding(.top, 20)
            SettingsFeatureCard {
                // Arc: Settings ▸ Advanced "Allow websites to get your theme data" (--arc-palette-* variables).
                SettingsToggleRow("Share your theme with websites",
                                  detail: "Sites that ask can read your space’s colors and match their pages to them.",
                                  isOn: $store.settings.shareThemeWithWebsites)
                SettingsCardDivider()
                // Arc: "Allow window dragging from the top of webpages" (with the toolbar hidden).
                SettingsToggleRow("Drag the window by the page’s top",
                                  detail: "With the toolbar hidden, drag the top edge of a page to move the window.",
                                  isOn: $store.settings.pageTopWindowDrag)
                SettingsCardDivider()
                // Arc: "Enable Boosts on websites you visit".
                SettingsToggleRow("Boosts",
                                  detail: "Your Boosts restyle and change the sites they’re made for.",
                                  isOn: $store.settings.boostsEnabled)
                SettingsCardDivider()
                // Arc: "Show full URL when Toolbar is enabled".
                SettingsToggleRow("Show full URLs in the toolbar",
                                  detail: "The toolbar shows a page’s whole address instead of only its site.",
                                  isOn: $store.settings.toolbarShowsFullURL)
                SettingsCardDivider()
                // GitHub #1003, not in Arc: off, a sideways swipe over the sidebar (a Magic Mouse's drift) switches nothing.
                SettingsToggleRow("Swipe between spaces in the sidebar",
                                  detail: "A two-finger swipe sideways over the sidebar switches to the next or previous space.",
                                  isOn: $store.settings.swipeBetweenSpaces)
                SettingsCardDivider()
                // Arc: Settings ▸ Advanced "Play Arc sound effects".
                SettingsToggleRow("Sound effects",
                                  detail: "A camera shutter sounds when you capture a screenshot of a page.",
                                  isOn: $store.settings.soundEffects)
            }

            SettingsHeader("Opening and quitting").padding(.top, 20)
            SettingsFeatureCard {
                // Arc: Settings ▸ Advanced "When opening Arc, restore windows from previous session".
                SettingsToggleRow("Restore windows",
                                  detail: "When From opens, the windows you had open last time come back.",
                                  isOn: $store.settings.restoreWindows)
                SettingsCardDivider()
                // Not in Arc (X DM 7 Nov 2026): Arc opens on the tab in use last.
                SettingsToggleRow("Start on a new tab",
                                  detail: "When From opens, it starts on a new tab instead of the tab you used last.",
                                  isOn: $store.settings.startOnNewTab)
                SettingsCardDivider()
                SettingsToggleRow("Warn before quitting",
                                  detail: "⌘Q asks “Quit From?” first, so pressing it by mistake doesn’t close everything.",
                                  isOn: $store.settings.warnBeforeQuitting, enabled: !store.settings.keepInMenuBar)
                SettingsCardDivider()
                // GitHub #231, not in Arc: ⌘Q puts Cra in the menu bar instead of quitting.
                SettingsToggleRow("Keep From in the menu bar",
                                  detail: "⌘Q closes From’s windows and pages but leaves it running in the menu bar, so \(newLittleWindow) opens a Little Window at once. Quit it from the menu bar.",
                                  isOn: $store.settings.keepInMenuBar)
            }

            SettingsHeader("Your data").padding(.top, 20)
            SettingsFeatureCard {
                SettingsPlainRow("Import bookmarks",
                                   detail: "Bring the bookmarks of Chrome, Brave, Edge, Opera, Vivaldi, Chromium or Helium, or a bookmarks file Safari exported, onto the bookmarks bar.",
                                   trailing: { Button("Import…") { actions.importData() } })
                SettingsCardDivider()
                SettingsPlainRow("Export spaces and pinned tabs",
                                   detail: "Save every space’s favorites, pinned tabs and folders as a bookmarks file that Chrome, Safari, Firefox and other browsers can import.",
                                   trailing: { Button("Export…") { SidebarExport.run(store, in: NSApp.keyWindow) } })
            }

            SettingsHeader("Agents").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Allow local agents to control From",
                                  detail: "AI agents on this Mac can read pages and act using your signed-in sessions, through MCP.",
                                  isOn: Binding(get: { MCPServer.shared.enabled }, set: { MCPServer.shared.setEnabled($0) })) {
                    Text(MCPServer.shared.status)
                    if MCPServer.shared.enabled {
                        Text("Last tool: \(MCPServer.shared.lastTool.isEmpty ? "None" : MCPServer.shared.lastTool)")
                            .foregroundStyle(.secondary)
                    }
                }
                if MCPServer.shared.enabled {
                    SettingsCardDivider()
                    MCPAgentTiles()
                    SettingsCardDivider()
                    SettingsCardRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Let agents run JavaScript in pages").font(.system(size: 13))
                            Text("A script can read anything a page holds, including passwords From fills in.")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    } trailing: {
                        Toggle("Let agents run JavaScript in pages", isOn: Binding(
                            get: { MCPServer.shared.allowsScripts }, set: { MCPServer.shared.allowsScripts = $0 }))
                            .toggleStyle(.switch).labelsHidden()
                    }
                    SettingsCardDivider()
                    SettingsCardRow {
                        Text("Let agents read your history").font(.system(size: 13))
                    } trailing: {
                        Toggle("Let agents read your history", isOn: Binding(
                            get: { MCPServer.shared.allowsHistory }, set: { MCPServer.shared.allowsHistory = $0 }))
                            .toggleStyle(.switch).labelsHidden()
                    }
                    ForEach(MCPServer.shared.agents) { agent in
                        SettingsCardDivider()
                        SettingsCardRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(agent.via.isEmpty ? agent.name : "\(agent.name) in \(agent.via)").font(.system(size: 13))
                                Text(agent.allowed ? "Allowed" : "Not allowed").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        } trailing: {
                            Button("Forget") { MCPServer.shared.forget(agent) }
                        }
                    }
                }
            }

            SettingsHeader("About").padding(.top, 20)
            SettingsFeatureCard {
                HStack(spacing: 14) {
                    BrandMark(size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("From \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Chromium \(CraCEFRuntime.chromiumVersion()) · CEF \(CraCEFRuntime.cefVersion())")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        Text(AppPaths.supportDir.path).font(.system(size: 11)).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
            }
        }
        .sheet(isPresented: $showsSiteEngines) { SiteEnginesView() }
    }
}

/// Chromium's default search engine, the one chrome://settings/searchEngines sets (Arc: Settings ▸
/// Profiles ▸ Default Search Engine, beside "Search Settings"): its built-in engines and whichever is
/// the default. The page adds, edits and removes the rest.
struct SearchEnginePicker: View {
    let store: SidebarStore
    /// The profile whose card this is (nil is Default): the pick is that profile's own, as in Arc (#1057).
    let profileID: UUID?
    @State private var engines: [ChromiumSearchEngine] = []
    @State private var selected = ""
    /// The profile's engine as it searches now, for Kagi's key button (#1284).
    @State private var current: ChromiumSearchEngine?

    var body: some View {
        HStack(spacing: 6) {
            // Not in Arc: Orion's key beside Kagi, for Kagi's private session link (#1284).
            if let current, KagiSessionLink.offers(current) {
                let token = KagiSessionLink.token(of: current)
                Button { askForKagiLink(token: token) } label: {
                    Image(systemName: token == nil ? "key" : "key.fill").font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .help(token.map { "Kagi private session link \(KagiSessionLink.masked($0))" } ?? "Add a Kagi private session link…")
                .accessibilityLabel("Kagi Private Session Link")
            }
            Picker("Search engine", selection: Binding(get: { selected }, set: pick)) {
                ForEach(engines, id: \.keyword) { Text($0.name).tag($0.keyword) }
            }
            .labelsHidden()
            .fixedSize()
        }
        .onAppear(perform: reload)
        .onChange(of: profileID) { reload() }
    }

    private func reload() {
        let path = store.profilePath(profile: profileID)
        let current = SearchEngines.shared.defaultEngine(profilePath: path, legacy: store.settings.searchEngine)
        // A profile that never loaded has no list of its own yet: Default's built-in engines are the same ones.
        var list = SearchEngines.shared.keywords(profilePath: path).filter(\.isBuiltIn)
        if list.isEmpty { list = SearchEngines.shared.keywords(profilePath: nil).filter(\.isBuiltIn) }
        engines = ChromiumSearchEngine.settingsChoices(builtIn: list, current: current)
        selected = current.keyword
        self.current = current
    }

    private func pick(_ keyword: String) {
        guard let engine = engines.first(where: { $0.keyword == keyword }) else { return }
        SearchEngines.shared.setDefault(engine, profileID: profileID, store: store)
        selected = keyword
        reload()
    }

    /// The link from kagi.com ▸ Settings ▸ Account, in a field that doesn't show it, with Remove once one is set.
    private func askForKagiLink(token: String?) {
        guard let window = NSApp.keyWindow else { return }
        let alert = NSAlert()
        alert.messageText = "Kagi Private Session Link"
        alert.informativeText = "Paste the private session link from Kagi's Account settings. Searches from this profile, "
            + "its incognito spaces included, then use your Kagi account without signing in. Anyone with the link can search as you."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 22))
        field.placeholderString = token.map { "Set (\(KagiSessionLink.masked($0)))" } ?? "https://kagi.com/search?token=…"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        if token != nil { alert.addButton(withTitle: "Remove") }
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { response in
            switch response {
            case .alertFirstButtonReturn:
                guard let pasted = KagiSessionLink.token(in: field.stringValue) else {
                    let wrong = NSAlert()
                    wrong.messageText = "That isn't a Kagi session link"
                    wrong.informativeText = "Copy the private session link from kagi.com ▸ Settings ▸ Account and paste it whole."
                    wrong.beginSheetModal(for: window)
                    return
                }
                SearchEngines.shared.setKagiToken(pasted, profileID: profileID, store: store)
            case .alertThirdButtonReturn:
                SearchEngines.shared.setKagiToken(nil, profileID: profileID, store: store)
            default: return
            }
            reload()
        }
    }
}
