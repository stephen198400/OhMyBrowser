import SwiftUI

/// System integration (Dia asks for these in onboarding and shows the default-browser prompt at
/// the top of its Account pane): default browser, Dock, login, each with what it does under its
/// name; then Sync and App Icon.
struct GeneralPane: View {
    private let system = SystemIntegration.shared

    var body: some View {
        SettingsCardPane {
            SettingsHeader("System")
            SettingsFeatureCard {
                SettingsPlainRow("Default browser",
                                   detail: system.isDefaultBrowser
                                       ? "Links you click in other apps open in From."
                                       : "Links you click in other apps open in \(system.defaultBrowserName ?? "another browser"). From works best as your default browser.",
                                   trailing: {
                    if system.isDefaultBrowser {
                        Label("Default", systemImage: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.secondary)
                    } else {
                        Button(system.isPromptingDefault ? "Confirm in the Dialog…" : "Make Default") {
                            Task { await system.makeDefaultBrowser() }
                        }
                        .disabled(system.isPromptingDefault)
                    }
                })
                SettingsCardDivider()
                SettingsPlainRow("Dock",
                                   detail: system.isInDock ? "From is in the Dock." : "Keep From in the Dock to open it with one click.",
                                   trailing: {
                    if system.isInDock {
                        Label("In the Dock", systemImage: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.secondary)
                    } else {
                        Button("Add to Dock") { if !system.addToDock() { error = "From could not be added to the Dock." } }
                    }
                })
                SettingsCardDivider()
                SettingsToggleRow("Open From at login",
                                  detail: "From opens by itself when you log in to your Mac.",
                                  isOn: Binding(get: { system.launchesAtLogin }, set: { error = system.setLaunchAtLogin($0) }))
            }
            if let error { SettingsFootnote(error).foregroundStyle(.red) }
            SyncSection().padding(.top, 20)

            SettingsHeader("Web engine").padding(.top, 20)
            SettingsFeatureCard {
                SettingsPlainRow("Engine", detail: webEngine == .chromium
                                     ? "Pages open in Chromium. Streaming sites like Netflix and Spotify open in WebKit to play protected video."
                                     : "Pages open in WebKit, Safari’s engine. Extensions don’t run there.",
                                 trailing: {
                    WebEngineMenu(engine: Binding(get: { webEngine }, set: { webEngine = $0; PageEngines.setDefaultEngine($0) }))
                        .fixedSize()
                })
            }
        }
        .onAppear { system.refresh() }
    }

    @State private var webEngine = PageEngines.defaultEngine
    @State private var error: String?
}
