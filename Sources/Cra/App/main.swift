import AppKit
import CraCEF

if CommandLine.arguments.dropFirst().first == ChromiumFilterLists.origin { ChromiumFilterLists.watch() }
// Chromium's DevTools pipe (extension buttons' popups) can only use descriptors 3 and 4: hold them before AppKit
// or anything else opens a file, and let go just before Chromium starts (#752).
let pipeDescriptorsAtLaunch = DevToolsPipeDescriptors.reserve()

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--mcp" {
    MCPConnection.bridge(path: CommandLine.arguments[2])
}
// The agent tools from a shell, one command per connection (MCPCommandLine), on the browser's own socket.
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "--cli" {
    MCPConnection.command(Array(CommandLine.arguments.dropFirst(2)), path: AppPaths.file("mcp.sock").path)
}

MainActor.assumeIsolated {
    // Start-up phases count from here, before AppDelegate decodes the data folder's files.
    Perf.launch()
    // Order matters: the CefAppProtocol NSApplication must exist before Chromium
    // initializes, and Chromium must be initialized before any browser is made.
    let app = CraApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    Perf.phase("storeLoaded")

    // The newest copy of Cra runs: an older install opens a newer one, and an older
    // Cra holding the profile quits rather than receiving this launch (NewestCopy).
    NewestCopy.openNewerInstalledCopy()
    NewestCopy.replaceOlderRunningCopy()

    // The icon picked in Settings, before the Dock first shows the running app.
    AppIconManager.shared.applyAtLaunch()

    // Profile work below runs while no Chromium has the profile open: before initializing,
    // and only when no other Cra runs. The run loop has not started, so the list can still
    // hold a Cra that just quit.
    let me = ProcessInfo.processInfo.processIdentifier
    // No other Cra runs at all: Cra's Keychain item and the performance recorder are the Mac's, not a folder's.
    let noOtherCra = !NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains(where: { $0.processIdentifier != me && kill($0.processIdentifier, 0) == 0 })
    // No other Cra has this data folder open (Chromium's profile lock in it): another Cra with a folder of its own,
    // such as a test copy while the installed Cra runs, leaves it to this one (DataFolderOwner, #299).
    let lockTarget = try? FileManager.default.destinationOfSymbolicLink(atPath: AppPaths.chromiumCache.appendingPathComponent("SingletonLock").path)
    var hostBytes = [CChar](repeating: 0, count: 256)
    let host = gethostname(&hostBytes, hostBytes.count) == 0 ? String(cString: hostBytes) : ""
    let profileIsFree = DataFolderOwner.isFree(lockTarget: lockTarget, host: host, me: me) { kill($0, 0) == 0 }
    CraLog.startSession(owner: profileIsFree)
    // Cookies and passwords move from the mock keychain to Cra's Keychain item first,
    // staged imports included, so everything below writes with the key Chromium reads.
    SafeStorage.prepare(profileIsFree: profileIsFree && noOtherCra)
    if profileIsFree {
        // WebKit's data for a deleted profile goes with its Chromium folder (PageEngines).
        ProfileCleanup.removed = { name in MainActor.assumeIsolated { WebKitStores.removeProfile(folderName: name) } }
        ProfileCleanup.run()
        // Agents' empty profiles (tab_open clean=true) from an earlier run: Chromium held them open until it quit.
        ProfileCleanup.remove(MCPCleanProfile.leftovers(in: ProfileCleanup.chromiumFolders))
    }

    // Claude in Chrome pauses while only some profiles are open to agents (Discussion #1183).
    NativeMessagingHosts.setProfileAccess(MCPServer.shared.profileAccess)
    NativeMessagingHosts.link(into: AppPaths.chromiumCache)

    let extensions = ExtensionStore.loadList(profileIsFree: profileIsFree)
    var paths = extensions.paths
    var scopes = extensions.profiles
    if profileIsFree && EngineFramework.isChromiumEngine {
        do {
            paths.append(try ChromiumFilterLists.install())
            scopes = scopes.map { $0 + ",*" }
        } catch { CraLog.note("network filter setup failed: " + error.localizedDescription) }
    }
    // Static content CSS reaches the first layout, including synchronous layout in page scripts.
    let scrollbarExtension = EngineFramework.isChromiumEngine
        ? ExtensionStore.scrollbarExtension : nil
    if let scrollbarExtension {
        paths.append(scrollbarExtension.path)
        scopes = scopes.map { $0 + ",*" }
    }
    CraCEFRuntime.setExtensionPaths(paths, profiles: scopes)
    if let p = extensions.profiles { CraLog.note("extension profiles: \(p)") }

    // Chromium's language follows macOS as in Chrome and Arc: it picks the voice for speech
    // without a lang (#167), Chromium's own pages and dialogs, and pages' default date format.
    let framework = EngineFramework.bundleURL
    let locale = ChromiumLocale.pick(available: framework.flatMap { Bundle(url: $0) }?.localizations ?? [],
                                     preferredLanguages: Locale.preferredLanguages)
    CraLog.note("chromium locale: \(locale ?? "en-US (default)") for \(Locale.preferredLanguages.prefix(3).joined(separator: ","))")
    let useChromeStyle = ProcessInfo.processInfo.environment["CRA_CHROME_STYLE"] == "1"
    // Freed last, right before the pipe is made (in initialize on CEF, as runMessageLoop starts on the engine).
    let freed = DevToolsPipeDescriptors.release()
    CraLog.note(DevToolsPipeDescriptors.logLine(found: pipeDescriptorsAtLaunch, freed: freed))
    let started = CraCEFRuntime.initialize(withCachePath: AppPaths.chromiumCache.path,
                                           userAgentProduct: "",
                                           logPath: AppPaths.log.path,
                                           locale: locale,
                                           useChromeStyle: useChromeStyle,
                                           useMockKeychain: !SafeStorage.usesKeychain)
    // Chromium didn't start: another Cra is running and got our command line (just activate it), or it failed.
    @MainActor func didNotStart() -> Never {
        if CraCEFRuntime.anotherInstanceWasNotified() {
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "dk.kildahl.cra")
                .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }?
                .activate()
            exit(0)
        }
        let alert = AppDialog(title: "From could not start Chromium",
                              message: "Chromium failed to initialize. See \(AppPaths.log.path).")
        alert.runModal()
        exit(1)
    }
    if !started { didNotStart() }

    // Once Chromium is up: at once with CEF, inside runMessageLoop with Chrome's framework.
    var ready = false
    CraCEFRuntime.whenReady {
        ready = true
        // Command-line extensions start disabled in private windows. Opt in only the app's
        // CSS-only resource through the framework's private pipe, before opening its windows.
        if let scrollbarExtension,
           let data = try? JSONSerialization.data(withJSONObject: ["path": scrollbarExtension.path, "enableInIncognito": true]) {
            CraCEFRuntime.sendBrowserDevToolsMethod("Extensions.loadUnpacked", params: String(decoding: data, as: UTF8.self)) { _, error in
                if let error { CraLog.note("private scrollbar stylesheet: \(error)") }
            }
        }
        ChromiumFilterLists.finishStartupProfileInstall()
        ChromiumBluetoothCache.install()
        ChromiumDockTile.install()
        ChromiumHistorySwipe.install()
        ChromiumQuitCancel.install { delegate.quitWasCancelled() }

        // Only now: the "another Cra is running" and failed-start exits above leave no session marker.
        Perf.phase("chromiumStarted")
        let info = Bundle.main.infoDictionary
        PerfRecorder.configure(owner: profileIsFree,
                               recording: PerfSessionRules.recording(setting: delegate.store.settings.perfRecording,
                                                                     environment: ProcessInfo.processInfo.environment),
                               config: .init(folder: AppPaths.file("Perf"), chromiumFolder: AppPaths.chromiumCache),
                               craVersion: "\(info?["CFBundleShortVersionString"] as? String ?? "dev") (\(info?["CFBundleVersion"] as? String ?? "?"))",
                               chromiumVersion: CraCEFRuntime.chromiumVersion(), onboarding: false)

        // Belt and braces: Chromium's run loop drives NSApplication and should call
        // applicationDidFinishLaunching, but bootstrapping is idempotent either way.
        DispatchQueue.main.async { delegate.bootstrapIfNeeded() }
        HitchMonitor.startIfRequested()
    }
    // Chromium features for this macOS (ChromiumStartFeatures): no occlusion checker on 27 (#848), macOS's share
    // picker from 15 (#1194).
    let productVersion: String = {
        var size = 0
        guard sysctlbyname("kern.osproductversion", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osproductversion", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }()
    let macOS = ChromiumStartFeatures.macOSMajor(environment: ProcessInfo.processInfo.environment,
                                                 actual: ChromiumStartFeatures.major(productVersion: productVersion)
                                                     ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    CraCEFRuntime.setEnabledFeatures(ChromiumStartFeatures.atStart(macOSMajor: macOS))
    CraCEFRuntime.runMessageLoop()
    if !ready { didNotStart() }
    PerfRecorder.quit()
    // A log that ends without this line ended in a crash or a forced quit.
    CraLog.note("Cra quits")
    CraLog.flush()
    delegate.applicationWillShutdown()
    CraCEFRuntime.shutdown()
}
