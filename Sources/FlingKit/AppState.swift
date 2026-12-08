import Foundation
import Combine

/// Android TV pairing progress, driven by AppState and rendered by the panel.
public enum TVPairing: Equatable {
    case idle
    /// `startPairing` in flight — the TV shows its PIN when this completes.
    case starting
    case waitingForPIN
    case verifying
    case failed(String)
}

@MainActor
public final class AppState: ObservableObject {

    @Published public private(set) var panel: PanelState
    @Published public private(set) var status: CastStatus = .empty
    @Published public var tab: TabRef?
    @Published public var devices: [DeviceInfo] = []
    @Published public var selectedDevice: DeviceInfo?
    @Published public var volume: Int = 50
    /// True while a `catt cast` subprocess is loading media onto the TV.
    @Published public private(set) var castInFlight = false
    @Published public var lastError: String?
    /// Browsers present on this Mac, running or not. Drives picker visibility.
    @Published public var installedBrowsers: [Browser] = Browser.installed
    /// Which browser the panel is currently reading from.
    @Published public var activeBrowser: Browser?
    /// True when the selected device has completed Android TV Remote pairing.
    @Published public private(set) var tvPaired = false
    @Published public private(set) var tvPairing: TVPairing = .idle
    /// nil until a remote session has reported power state.
    @Published public private(set) var tvIsOn: Bool?
    /// Foreground app package the TV last reported, nil when unknown.
    @Published public private(set) var tvCurrentApp: String?
    /// The TV's own volume as it reports it; nil when it doesn't
    /// (sound through a soundbar / receiver, some makers).
    @Published public private(set) var tvVolume: TVVolume?
    /// Where the slider asked the TV volume to go while the walk runs.
    @Published public private(set) var tvVolumeTarget: Int?
    private var tvVolumeTask: Task<Void, Never>?
    /// True while the Mac microphone is streaming to the TV's voice search.
    @Published public private(set) var tvVoiceActive = false
    /// Which known TVs answer right now (ip → online); absent = not checked yet.
    @Published public private(set) var tvOnline: [String: Bool] = [:]
    /// Another known TV that answers while the chosen one is offline.
    @Published public private(set) var suggestedDevice: DeviceInfo?
    private var switchAdvisor = SwitchAdvisor()
    private var lastOnlineCheck: Date?
    private var checkingOnline = false
    /// The TV search succeeded once this run; until then it is retried.
    private var scanned = false
    private var lastScanTry: Date?
    private let deviceMemory: DeviceMemory?

    /// A newer released version, when the update check found one.
    @Published public private(set) var availableUpdate: String?
    @Published public private(set) var updating = false
    private let updateFeed: UpdateFeed?
    private let updateDefaults: UserDefaults?
    private let installedVersion: String?
    private let updateRunner: ProcessRunning
    private var checkingForUpdate = false
    private static let checksForUpdatesKey = "checksForUpdates"
    private static let lastUpdateCheckKey = "lastUpdateCheck"
    /// What the current tab's page is actually playing, from the in-page probe.
    @Published public private(set) var tabMedia: TabMedia?
    /// Browser whose "Allow JavaScript from Apple Events" toggle is off.
    @Published public private(set) var probeHint: Browser?
    /// Favourite apps, scenes, the sleep timer and explicit on / off.
    public private(set) lazy var remoteExtras = RemoteExtras(state: self)

    private let catt: CattClient?
    private let browsers: BrowserReader
    private let prober: TabProber?
    private let atv: AndroidTVRemote?
    private var atvEvents: Task<Void, Never>?
    private var voiceCapture: VoiceCapture?
    private var voiceFeed: AsyncStream<Data>.Continuation?
    private var voiceSendTask: Task<Void, Never>?
    private var lastUsedBrowser: Browser?
    private var refreshing = false
    /// Bumped by explicit user choices (device/browser switch); an in-flight
    /// refresh that started before the bump discards its results.
    private var interactionGeneration = 0
    private var volumeTask: Task<Void, Never>?

    /// How long the volume slider settles before a command is sent. Dragging
    /// emits an event per pixel, and each one would spawn a `catt` subprocess.
    public static let volumeDebounce = Duration.milliseconds(180)

    /// Seek step in seconds; UI labels derive from it so they can't drift.
    public static let seekStep = 30

    /// `deviceMemory` keeps the chosen and known TVs across launches; the
    /// default is nil outside the app bundle, so tests never touch the user's.
    public init(catt: CattClient?, browsers: BrowserReader, atv: AndroidTVRemote? = nil,
                prober: TabProber? = nil, deviceMemory: DeviceMemory? = .standard,
                updateFeed: UpdateFeed? = nil, updateDefaults: UserDefaults? = nil,
                installedVersion: String? = nil,
                updateRunner: ProcessRunning = SystemProcessRunner()) {
        self.updateFeed = updateFeed
        self.updateDefaults = updateDefaults
        self.installedVersion = installedVersion
        self.updateRunner = updateRunner
        self.catt = catt
        self.browsers = browsers
        self.atv = atv
        self.prober = prober
        self.deviceMemory = deviceMemory
        self.panel = catt == nil ? .setupNeeded : .idleNotCastable(reason: "No page open")
        // The TV chosen before a restart (an update) is still the one in use.
        if let saved = deviceMemory?.load() {
            devices = DeviceMemory.merge(found: nil, known: saved.known, selected: saved.selected).devices
            selectedDevice = saved.selected ?? saved.known.first
            refreshTVPaired()
        }
    }

    // MARK: - updates

    /// On unless turned off in the right-click menu.
    public var checksForUpdates: Bool {
        get { updateDefaults?.object(forKey: Self.checksForUpdatesKey) as? Bool ?? true }
        set {
            updateDefaults?.set(newValue, forKey: Self.checksForUpdatesKey)
            if !newValue { availableUpdate = nil }
            objectWillChange.send()
        }
    }

    /// Asks GitHub for the released version at most once per
    /// `AppUpdate.checkInterval`; a failed check stays silent.
    public func checkForUpdate(now: Date = Date()) async {
        guard let updateFeed, let updateDefaults, checksForUpdates, !checkingForUpdate else { return }
        let last = updateDefaults.object(forKey: Self.lastUpdateCheckKey) as? Date
        guard AppUpdate.isDue(lastCheck: last, now: now) else { return }
        checkingForUpdate = true
        defer { checkingForUpdate = false }
        guard let remote = try? await updateFeed.latestVersion() else { return }
        updateDefaults.set(now, forKey: Self.lastUpdateCheckKey)
        availableUpdate = AppUpdate.newerVersion(remote: remote, installed: installedVersion)
    }

    /// Runs the installer, which quits this copy and opens the new one; this
    /// returns only when the installer failed before that.
    public func installUpdate() async {
        guard !updating else { return }
        updating = true
        defer { updating = false }
        let runner = updateRunner
        let result = await Task.detached { try? AppUpdate.runInstaller(runner: runner) }.value
        if result?.succeeded != true {
            ATVLog.shared.log("app", "update failed: exit \(result.map { String($0.exitCode) } ?? "not started")")
            lastError = Self.updateFailed
        }
    }

    public static let updateFailed = "Fling couldn't download the update. Check the connection and try again."

    /// Setter for previews and tests.
    public func applyAvailableUpdate(_ version: String?) { availableUpdate = version }

    // MARK: - derived labels

    public var elapsedLabel: String { Self.clock(status.elapsed) }
    public var remainingLabel: String {
        guard let r = status.remaining else { return "" }
        return "−" + Self.clock(r)
    }
    public var progress: Double {
        guard let e = status.elapsed, let d = status.duration, d > 0 else { return 0 }
        return min(1, e / d)
    }

    private static func clock(_ t: TimeInterval?) -> String {
        guard let t, t.isFinite, t >= 0 else { return "0:00" }
        let total = Int(t.rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s)
                     : String(format: "%d:%02d", m, s)
    }

    // MARK: - state transitions

    /// Setter for previews and tests. In production these values arrive only
    /// from pairing and the remote session's event stream.
    public func applyTVRemote(paired: Bool, isOn: Bool?, currentApp: String?) {
        tvPaired = paired
        tvIsOn = isOn
        tvCurrentApp = currentApp
    }

    /// Pure transition, separated from I/O so it can be tested directly.
    public func apply(tab: TabRef?, status: CastStatus) {
        self.tab = tab
        self.status = status
        if let v = status.volume { self.volume = v }

        guard catt != nil else { panel = .setupNeeded; return }

        // hasMedia, not isPlaying — a paused video is still casting.
        if status.hasMedia {
            panel = .casting
        } else if let tab, CastPlanner.plan(tab: tab, media: tabMedia).kind.isCastable {
            // Planner, not tab.kind: the in-page probe can make a "not a video
            // page" castable by finding its actual stream.
            panel = .idleCastable
        } else if case .notCastable(let reason)? = tab?.kind {
            panel = .idleNotCastable(reason: reason)
        } else {
            panel = .idleNotCastable(reason: "No page open")
        }
    }

    // MARK: - refresh

    /// Every call here is blocking subprocess I/O, so it runs off the main
    /// actor. Two phases: the browser/tab/status read applies as soon as it
    /// lands, and the ~10s first-run device scan lands separately — the panel
    /// must never wait on discovery to show the current tab.
    public func refresh() async {
        guard let catt, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        let gen = interactionGeneration

        let browsers = self.browsers
        let prober = self.prober
        let lastUsed = self.lastUsedBrowser
        // catt takes an IP directly and skips mDNS discovery; targeting by
        // name re-resolves every call and intermittently misses.
        let knownDevice = self.selectedDevice?.ip
        // Known TVs from the last run don't skip the search; a failed one is
        // retried, at most every 30 s.
        let needsScan = !scanned && (devices.isEmpty || lastScanTry.map { Date().timeIntervalSince($0) > 30 } ?? true)

        let fast = await Task.detached(priority: .userInitiated) { () -> RefreshResult in
            let running = Browser.allCases.filter { browsers.isRunning($0) }
            let choice = BrowserResolver.resolve(running: running,
                                                 frontmostApp: browsers.frontmostApp(),
                                                 lastUsed: lastUsed)
            // With no frontmost signal, a guess beats a blank panel; the
            // source picker corrects a wrong guess in one click.
            var newTab: TabRef?
            switch choice {
            case .single(let browser):
                newTab = try? browsers.readTab(browser)
            case .ambiguous(let candidates):
                if let browser = lastUsed ?? candidates.first {
                    newTab = try? browsers.readTab(browser)
                }
            case .none:
                break
            }
            let (media, hint) = Self.probe(newTab, with: prober)
            let status = knownDevice.flatMap { try? catt.status(device: $0) } ?? .empty
            return RefreshResult(tab: newTab, status: status, media: media, probeHint: hint)
        }.value

        // A device or browser the user switched mid-read owns the panel now.
        guard gen == interactionGeneration else { return }
        if let browser = fast.tab?.browser { activeBrowser = browser }
        tabMedia = fast.media
        probeHint = fast.probeHint
        apply(tab: fast.tab, status: fast.status)
        Task { await self.checkOnline() }

        guard needsScan else { return }
        lastScanTry = Date()
        let found = await Task.detached(priority: .userInitiated) { try? catt.scan() }.value
        guard gen == interactionGeneration else { return }
        // A failed search keeps the known TVs; a chosen TV that didn't answer
        // stays chosen (shown offline).
        if let found, !found.isEmpty { scanned = true }
        let merged = DeviceMemory.merge(found: found, known: devices, selected: selectedDevice)
        guard !merged.devices.isEmpty else { return }
        if let old = selectedDevice, let new = merged.selected, old.name == new.name, old.ip != new.ip {
            await atv?.movePairing(from: old.ip, to: new.ip)
            guard gen == interactionGeneration else { return }
        }
        devices = merged.devices
        if merged.selected == nil, selectedDevice != nil {
            // Another TV answers on the chosen TV's old address: nothing is
            // chosen until the user picks, and nothing from before carries over.
            tvVolumeTask?.cancel()
            tvVolume = nil
            tvVolumeTarget = nil
            tvIsOn = nil
            tvCurrentApp = nil
            await atv?.disconnect()
            guard gen == interactionGeneration else { return }
        }
        selectedDevice = merged.selected
        deviceMemory?.save(selected: selectedDevice, known: devices)
        refreshTVPaired()
        Task { await self.checkOnline(force: true) }
        if knownDevice == nil, let ip = selectedDevice?.ip {
            let status = await Task.detached(priority: .userInitiated) {
                try? catt.status(device: ip)
            }.value
            guard gen == interactionGeneration else { return }
            apply(tab: tab, status: status ?? .empty)
        }
    }

    /// Cheap poll for the menu-bar clock while the panel is closed: one catt
    /// status call, no browser reads, no probing.
    public func refreshStatus() async {
        guard let catt, let ip = selectedDevice?.ip else { return }
        let gen = interactionGeneration
        let status = await Task.detached(priority: .utility) {
            try? catt.status(device: ip)
        }.value
        guard gen == interactionGeneration else { return }
        apply(tab: tab, status: status ?? .empty)
    }

    /// Best-effort: a failed probe never blocks casting by URL.
    private nonisolated static func probe(_ tab: TabRef?, with prober: TabProber?)
        -> (TabMedia?, Browser?) {
        guard let prober, let tab else { return (nil, nil) }
        do { return (try prober.probe(tab.browser), nil) }
        catch TabProbeError.jsFromAppleEventsDisabled(let browser) { return (nil, browser) }
        catch { return (nil, nil) }
    }

    private struct RefreshResult: Sendable {
        let tab: TabRef?
        let status: CastStatus
        let media: TabMedia?
        let probeHint: Browser?
    }

    // MARK: - actions

    public func select(browser: Browser) async {
        interactionGeneration += 1
        lastUsedBrowser = browser
        activeBrowser = browser

        // Read the chosen browser directly: refresh() would let
        // frontmost-resolution override the explicit choice.
        let reader = self.browsers
        let prober = self.prober
        let (tab, media, hint) = await Task.detached(priority: .userInitiated)
            { () -> (TabRef?, TabMedia?, Browser?) in
            let tab = try? reader.readTab(browser)
            let (media, hint) = Self.probe(tab, with: prober)
            return (tab, media, hint)
        }.value
        tabMedia = media
        probeHint = hint
        apply(tab: tab, status: status)
    }

    public func select(device: DeviceInfo) async {
        interactionGeneration += 1
        let switching = device.ip != selectedDevice?.ip
        // Cleared before the switch: a watcher may post a notice about it.
        lastError = nil
        if switching {
            // Nothing aimed at the previous TV may reach this one: its volume
            // walk, a pending cast-volume command, a pairing in progress, the
            // mic, and its session's state (power, foreground app, volume).
            tvVolumeTask?.cancel()
            tvVolumeTask = nil
            volumeTask?.cancel()
            volumeTask = nil
            tvVolume = nil
            tvVolumeTarget = nil
            tvIsOn = nil
            tvCurrentApp = nil
            if tvVoiceActive { await endVoiceSearch() }
            if case .idle = tvPairing {} else { await cancelTVPairing() }
        }
        selectedDevice = device
        // The previous TV's session and any retry wait end now; the choice
        // survives a restart.
        if switching { await atv?.disconnect() }
        switchAdvisor.reset()
        suggestedDevice = nil
        deviceMemory?.save(selected: device, known: devices)
        refreshTVPaired()
        await refresh()
    }

    /// Global-shortcut path: reads the frontmost browser's tab directly so an
    /// in-flight poll refresh can never serve a stale page.
    public func castFrontmostTab() async {
        let browsers = self.browsers
        let lastUsed = self.lastUsedBrowser
        let fresh = await Task.detached(priority: .userInitiated) { () -> TabRef? in
            let running = Browser.allCases.filter { browsers.isRunning($0) }
            let choice = BrowserResolver.resolve(running: running,
                                                 frontmostApp: browsers.frontmostApp(),
                                                 lastUsed: lastUsed)
            switch choice {
            case .single(let browser): return try? browsers.readTab(browser)
            case .ambiguous(let candidates):
                return (lastUsed ?? candidates.first).flatMap { try? browsers.readTab($0) }
            case .none: return nil
            }
        }.value
        guard let fresh else { lastError = "No page open"; return }
        tab = fresh
        lastUsedBrowser = fresh.browser
        let plan = CastPlanner.plan(tab: fresh, media: nil)
        await cast(plan.url, kind: plan.kind, seekTo: plan.seekTo)
    }

    public func castCurrentTab() async {
        guard let tab else { lastError = "No page open"; return }
        lastUsedBrowser = tab.browser
        let plan = CastPlanner.plan(tab: tab, media: tabMedia)
        await cast(plan.url, kind: plan.kind, seekTo: plan.seekTo)
    }

    /// Seek position the next cast would start at, nil when starting fresh.
    public var resumeAt: TimeInterval? {
        guard let tab else { return nil }
        return CastPlanner.plan(tab: tab, media: tabMedia).seekTo
    }

    public var resumeLabel: String? {
        resumeAt.map { "Resume on TV at " + Self.clock($0) }
    }

    public func castClipboard() async {
        guard let raw = ClipboardReader.read() else { lastError = "There's no link on the clipboard."; return }
        await cast(raw, kind: URLClassifier.classify(raw))
    }

    public func togglePlayPause() async {
        let playing = status.isPlaying
        await send { catt, device in
            playing ? try catt.pause(device: device) : try catt.play(device: device)
        }
    }

    public func seek(by seconds: Int) async {
        await send { catt, device in try catt.seek(by: seconds, device: device) }
    }

    public func stopCasting() async {
        await send { catt, device in try catt.stop(device: device) }
    }

    public func wakeTV() async {
        await send { catt, device in try catt.wake(device: device) }
    }

    // MARK: - TV power (Android TV Remote)

    public func startTVPairing() async {
        guard let atv else { return }
        guard let host = selectedDevice?.ip else { lastError = TVConnectionText.noTV; return }
        tvPairing = .starting
        do {
            try await atv.startPairing(host: host)
            tvPairing = .waitingForPIN
        } catch {
            tvPairing = .failed(Self.atvMessage(error) ?? TVConnectionText.generic)
        }
    }

    public func submitTVPIN(_ pin: String) async {
        guard let atv else { return }
        tvPairing = .verifying
        do {
            try await atv.finishPairing(pin: pin)
            tvPairingSucceeded()
        } catch {
            tvPairing = .failed(Self.atvMessage(error) ?? TVConnectionText.generic)
        }
    }

    /// The TV now trusts this Mac, so a "pair with the TV" notice is stale.
    func tvPairingSucceeded() {
        tvPairing = .idle
        clearPairingNotice()
        refreshTVPaired()
    }

    private func clearPairingNotice() {
        if lastError == TVConnectionText.forgotten || lastError == TVConnectionText.notPaired {
            lastError = nil
        }
    }

    public func cancelTVPairing() async {
        await atv?.cancelPairing()
        tvPairing = .idle
    }

    public func toggleTVPower() async {
        // The .powerChanged event delivers the resulting state; reading isOn
        // eagerly here would race the TV's async RemoteStart push.
        await sendATV { atv, host in try await atv.togglePower(host: host) }
    }

    /// True when the TV took the launch request.
    @discardableResult
    public func launchTVApp(_ app: TVApp) async -> Bool {
        await sendATV { atv, host in try await atv.launchApp(link: app.link, host: host) }
    }

    /// Opens the remote session without sending anything, so the TV reports
    /// its state (power, foreground app, volume).
    public func connectTV() async {
        await sendATV { atv, host in try await atv.connect(host: host) }
    }

    /// Stops a volume walk in progress (a scene was stopped).
    public func cancelTVVolumeWalk() {
        tvVolumeTask?.cancel()
        tvVolumeTask = nil
        tvVolumeTarget = nil
    }

    public func pressTVKey(_ code: Int32) async {
        await sendATV { atv, host in try await atv.pressKey(code, host: host) }
    }

    /// Walk the TV volume to `level` with
    /// VOLUME_UP / VOLUME_DOWN — the remote protocol has no "set level". One
    /// step per answer from the TV so a slow TV doesn't overshoot; a newer
    /// target replaces the walk; stops if the TV ignores three steps.
    public func setTVVolume(_ level: Int) {
        guard let v = tvVolume else { return }
        let target = min(v.max, max(0, level))
        tvVolumeTarget = target
        tvVolumeTask?.cancel()
        tvVolumeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.volumeSliderSettle)
            guard !Task.isCancelled else { return }
            await self?.walkTVVolume(to: target)
        }
    }

    /// Slider drags arrive in bursts; the walk starts once they pause.
    static let volumeSliderSettle: Duration = .milliseconds(150)
    /// How long one press may take to show up as a new level from the TV.
    static let volumeAnswerPoll: Duration = .milliseconds(20)
    static let volumeAnswerPolls = 20

    private func walkTVVolume(to target: Int) async {
        // Every exit but a newer drag clears the target, so the slider never
        // stays on a level the TV isn't at.
        defer { if !Task.isCancelled { tvVolumeTarget = nil } }
        var stuck = 0
        var previousUp: Bool?
        for _ in 0..<TVVolumeWalk.maxPresses {
            guard !Task.isCancelled, let now = tvVolume?.level,
                  case .press(let up) = TVVolumeWalk.next(now: now, target: target, previousUp: previousUp)
            else { return }
            previousUp = up
            await pressTVKey(up ? ATVKeyCode.volumeUp : ATVKeyCode.volumeDown)
            var moved = false
            for _ in 0..<Self.volumeAnswerPolls {
                try? await Task.sleep(for: Self.volumeAnswerPoll)
                if Task.isCancelled { return }
                if tvVolume?.level != now { moved = true; break }
            }
            stuck = moved ? 0 : stuck + 1
            if stuck >= 3 { return }   // at the limit, or the TV ignores the keys
        }
    }

    public func sendTVText(_ text: String) async {
        guard !text.isEmpty else { return }
        await sendATV { atv, host in try await atv.sendText(text, host: host) }
    }

    /// One press opens voice search on the TV and starts streaming the Mac
    /// microphone; the next press ends the utterance.
    public func toggleVoiceSearch() async {
        if tvVoiceActive { await endVoiceSearch(); return }
        guard let atv else { return }
        guard let host = selectedDevice?.ip else { lastError = TVConnectionText.noTV; return }
        watchATVEvents()
        do {
            try await atv.beginVoice(host: host)
        } catch {
            reportATVSessionError(error)
            return
        }
        let capture = VoiceCapture()
        let (chunks, feed) = AsyncStream<Data>.makeStream()
        do {
            try capture.start { feed.yield($0) }
        } catch {
            // The TV is already listening; leaving the session open would wedge
            // every later mic press on voiceSessionActive.
            feed.finish()
            try? await atv.endVoice()
            lastError = error.localizedDescription
            return
        }
        // A single consumer keeps chunks in utterance order; a Task per chunk
        // would let them interleave.
        voiceSendTask = Task {
            for await chunk in chunks { try? await atv.sendVoice(pcm: chunk) }
        }
        voiceCapture = capture
        voiceFeed = feed
        tvVoiceActive = true
        lastError = nil
    }

    public func endVoiceSearch() async {
        guard tvVoiceActive else { return }
        let tail = voiceCapture?.stop() ?? Data()
        if !tail.isEmpty { voiceFeed?.yield(tail) }
        voiceFeed?.finish()
        await voiceSendTask?.value
        voiceCapture = nil
        voiceFeed = nil
        voiceSendTask = nil
        tvVoiceActive = false
        if let atv { try? await atv.endVoice() }
    }

    private func refreshTVPaired() {
        guard let atv, let host = selectedDevice?.ip else { tvPaired = false; return }
        tvPaired = atv.hasPairing(host: host)
    }

    /// Counterpart of `send` for the remote session: resolves the host, starts
    /// consuming the event stream, and routes failures into `lastError`.
    /// True when the command reached the TV.
    @discardableResult
    private func sendATV(_ body: (AndroidTVRemote, String) async throws -> Void) async -> Bool {
        guard let atv else { return false }
        guard let host = selectedDevice?.ip else { lastError = TVConnectionText.noTV; return false }
        watchATVEvents()
        do {
            try await body(atv, host)
            lastError = nil
            if !tvPaired { refreshTVPaired() }       // the TV still trusted us: mark restored
            return true
        } catch {
            reportATVSessionError(error)
            return false
        }
    }

    /// A remote-session failure. When the TV refuses this Mac's certificate
    /// (AndroidTVRemote has already retried a TV that was just waking up),
    /// the remote stops presenting as paired so the panel offers pairing. The
    /// stored pairing is kept: a re-pair overwrites it, and a later successful
    /// connect restores the remote if this was a one-off.
    func reportATVSessionError(_ error: Error) {
        lastError = Self.atvMessage(error)
        switch error {
        case ATVError.tlsHandshakeFailed: tvPaired = false
        case ATVError.notPaired: refreshTVPaired()
        default: break
        }
    }

    // MARK: - connection health

    /// A remote key while the panel shows "Pair with TV". Nothing is sent into
    /// the void: one attempt only when the TV may still trust this Mac,
    /// otherwise say (once) what to press.
    public func pressTVKeyUnpaired(_ code: Int32) async {
        guard let atv, let host = selectedDevice?.ip else { lastError = TVConnectionText.noTV; return }
        if await atv.mayTry(host: host) {
            await pressTVKey(code)
        } else if lastError != TVConnectionText.notPaired {
            lastError = TVConnectionText.notPaired
        }
    }

    /// Which known TVs answer: the footer dot and the one-click switch offer.
    /// At most every 6 s (the panel refreshes every 2 s while open).
    public func checkOnline(force: Bool = false) async {
        guard !checkingOnline else { return }
        if !force, let last = lastOnlineCheck, Date().timeIntervalSince(last) < 6 { return }
        let hosts = devices.map(\.ip)
        guard !hosts.isEmpty else { return }
        checkingOnline = true
        defer { checkingOnline = false }
        lastOnlineCheck = Date()
        let results = await withTaskGroup(of: (String, Bool).self) { group -> [String: Bool] in
            for host in hosts {
                group.addTask { (host, await TVReachability.isReachable(host: host)) }
            }
            var online: [String: Bool] = [:]
            for await (host, ok) in group { online[host] = ok }
            return online
        }
        tvOnline.merge(results) { $1 }
        let paired = Set(hosts.filter { atv?.hasPairing(host: $0) == true })
        let alt = switchAdvisor.suggestion(current: selectedDevice, devices: devices,
                                           online: tvOnline, preferred: paired)
        if alt != suggestedDevice {
            if let alt, let cur = selectedDevice {
                ATVLog.shared.log("app", "\(cur.name) is offline, \(alt.name) answers: offering it")
            }
            suggestedDevice = alt
        }
    }

    private func atvSessionConnected() {
        if lastError == TVConnectionText.reconnecting { lastError = nil }
        clearPairingNotice()        // a session opened, so the TV trusts this Mac
        if !tvPaired { refreshTVPaired() }
        if let ip = selectedDevice?.ip { tvOnline[ip] = true }
    }

    /// The TV pushes power flips over the open session; without this the row
    /// label would update only after a toggle sent from here.
    private func watchATVEvents() {
        guard atvEvents == nil, let atv else { return }
        atvEvents = Task { [weak self] in
            for await event in await atv.events() {
                switch event {
                case .connected: self?.atvSessionConnected()
                case .powerChanged(let on): self?.tvIsOn = on
                case .appChanged(let package): self?.tvCurrentApp = package
                case .volumeChanged(let level, let max, let muted):
                    self?.tvVolume = max > 0 ? TVVolume(level: level, max: max, muted: muted) : nil
                    if self?.tvVolumeTarget == level { self?.tvVolumeTarget = nil }
                case .disconnected:
                    self?.tvVolume = nil
                    self?.tvVolumeTarget = nil
                    self?.tvIsOn = nil
                    self?.tvCurrentApp = nil
                }
            }
            // The stream ends with the session; without this reset the next
            // command would never re-subscribe and power state would freeze.
            self?.atvEvents = nil
        }
    }

    /// Plain words instead of raw errors (the details go to the log); nil
    /// when there is nothing to say (a press dropped while reconnecting).
    private static func atvMessage(_ error: Error) -> String? {
        let message = TVConnectionText.message(for: error)
        ATVLog.shared.log("app", "panel shows: \(message ?? "nothing") (\(Self.errorName(error)))")
        return message
    }

    /// The error's case name without its payload, which the remote layer
    /// has already logged.
    nonisolated static func errorName(_ error: Error) -> String {
        String(describing: error).split(separator: "(").first.map(String.init) ?? "error"
    }

    /// Updates the slider immediately and sends the command once dragging
    /// settles. Synchronous because the UI binding must not await.
    public func setVolume(_ level: Int) {
        volume = min(100, max(0, level))
        let target = volume
        volumeTask?.cancel()
        volumeTask = Task { [weak self] in
            try? await Task.sleep(for: Self.volumeDebounce)
            guard !Task.isCancelled, let self else { return }
            await self.send { catt, device in try catt.setVolume(target, device: device) }
        }
    }

    /// Awaits any in-flight debounced volume command. For tests and for shutdown.
    public func flushVolume() async {
        await volumeTask?.value
    }

    // MARK: - plumbing

    private func cast(_ url: String, kind: CastKind, seekTo: TimeInterval? = nil) async {
        if case .notCastable(let reason) = kind { lastError = reason; return }
        // A second cast while yt-dlp is still resolving the first would kill
        // the loading session and race the error display.
        guard !castInFlight else { return }
        castInFlight = true
        defer { castInFlight = false }
        await send { catt, device in
            try catt.cast(url, kind: kind, device: device, seekTo: seekTo)
        }
    }

    /// Runs a blocking `catt` command off the main actor, then reports the
    /// outcome back on it.
    private func send(_ body: @escaping @Sendable (CattClient, String) throws -> Void) async {
        guard let catt else { lastError = "catt is not installed"; return }
        guard let device = selectedDevice?.ip else { lastError = "No device selected"; return }

        let failure = await Task.detached(priority: .userInitiated) { () -> String? in
            do { try body(catt, device); return nil }
            catch let error as CattError { return error.message }
            catch { return error.localizedDescription }
        }.value

        lastError = failure
    }
}
