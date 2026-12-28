import AppKit

// Keep the original Touch Bar identifiers across the QuotaTouch rename.
let prefix = "org.agenttouchbar.quota."
let showNotification = Notification.Name(prefix + "show")
let diagnostic = CommandLine.arguments.contains("--check")
let cliLanguageOverride: LanguagePreference? = {
    guard let idx = CommandLine.arguments.firstIndex(of: "--lang"),
          idx + 1 < CommandLine.arguments.count else { return nil }
    return LanguagePreference(rawValue: CommandLine.arguments[idx + 1].lowercased())
}()

private let lockNotification = Notification.Name("com.apple.screenIsLocked")
private let unlockNotification = Notification.Name("com.apple.screenIsUnlocked")

@MainActor
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    lazy var status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let tray = NSCustomTouchBarItem(identifier: .init(prefix + "tray"))
    let bar = NSTouchBar()
    let strip = QuotaStrip()
    let reload = NSButton()
    let close = NSButton()
    var languagePreference = cliLanguageOverride ?? LanguagePreference.load()
    var lang: AppLanguage { AppLanguage.resolve(languagePreference) }
    var installed = false
    var supported = false
    var userHidden = false
    var state = PollingState()
    var pollTimer: Timer?
    let workers = DispatchGroup()
    var tasks = [Agent: RunningTask]()
    var snapshots = [Agent: QuotaSnapshot]()
    var failures = [Agent: ReadFailure]()

    var retries = [Agent: Timer]()
    private var pendingAGYRefresh = false
    var settings: ServiceSettings
    let defaults: UserDefaults
    let manager = ServiceWindow()
    var reader: @Sendable (Agent, RunningTask, Bool) -> Result<QuotaSnapshot, ReadFailure> = {
        fetch($0, using: $1, authorizeWeb: $2)
    }

    init(settings: ServiceSettings, defaults: UserDefaults = .standard) {
        self.settings = settings
        self.defaults = defaults
        super.init()
        manager.onToggle = { [weak self] in self?.setService($0, enabled: $1) }
        manager.onRetry = { [weak self] in self?.reconnect($0) }
        manager.onAssign = { [weak self] in self?.assign($0, to: $1) }
    }

    // Monochrome template icon (mini Touch Bar capsule with dual quota pills)
    // that adapts automatically to light/dark menu bars and the Control Strip.
    static func makeStatusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let frame = NSBezierPath(roundedRect: NSRect(x: 1.25, y: 4.25, width: 15.5, height: 9.5),
                                     xRadius: 3.2, yRadius: 3.2)
            frame.lineWidth = 1.6
            NSColor.black.setStroke()
            frame.stroke()

            let primary = NSBezierPath(roundedRect: NSRect(x: 3.4, y: 6.6, width: 6.2, height: 4.8),
                                       xRadius: 1.4, yRadius: 1.4)
            NSColor.black.setFill()
            primary.fill()

            let secondary = NSBezierPath(roundedRect: NSRect(x: 10.8, y: 6.6, width: 3.8, height: 4.8),
                                         xRadius: 1.4, yRadius: 1.4)
            NSColor.black.withAlphaComponent(0.45).setFill()
            secondary.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "QuotaTouch"
        return image
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        let symbol = Self.makeStatusIcon()
        status.button?.image = symbol
        tray.view = NSButton(image: symbol, target: self, action: #selector(show))
        status.button?.toolTip = lang.tooltip
        func item(_ name: String, _ button: NSButton, _ width: CGFloat, _ action: Selector) -> NSCustomTouchBarItem {
            let item = NSCustomTouchBarItem(identifier: .init(prefix + name))
            button.target = self
            button.action = action
            button.bezelStyle = .rounded
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            button.widthAnchor.constraint(equalToConstant: width).isActive = true
            item.view = button
            return item
        }
        close.title = lang.hideButton
        let quota = NSCustomTouchBarItem(identifier: .init(prefix + "quotas"))
        quota.view = strip
        render()
        let items = [quota,
                     item("refresh", reload, 48, #selector(refresh)),
                     item("hide", close, 58, #selector(hide))]
        bar.templateItems = Set<NSTouchBarItem>(items)
        bar.defaultItemIdentifiers = items.map(\.identifier)
        installed = ATInstallTrayItem(tray)
        let wsCenter = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            wsCenter.addObserver(self, selector: #selector(activityChanged(_:)), name: name, object: nil)
        }
        let distributed = DistributedNotificationCenter.default()
        for name in [lockNotification, unlockNotification] {
            distributed.addObserver(self, selector: #selector(activityChanged(_:)), name: name,
                                    object: nil, suspensionBehavior: .deliverImmediately)
        }
        distributed.addObserver(self, selector: #selector(show), name: showNotification, object: nil)
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        state.set(.locked, paused: session?["CGSSessionScreenIsLocked"] as? Bool == true)
        state.set(.inactiveSession, paused: session?["kCGSSessionOnConsoleKey"] as? Bool == false)
        state.set(.display, paused: CGDisplayIsAsleep(CGMainDisplayID()) != 0)
        if state.canPoll {
            if !settings.visible.isEmpty { show() }
            else if settings.enabled.isEmpty && !diagnostic { manage() }
            refresh()
        } else if diagnostic {
            print("Check skipped while session is inactive")
            quit()
        }
        if diagnostic && state.canPoll { checkDisplay() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    func stopPolling() {
        pendingAGYRefresh = false
        pollTimer?.invalidate()
        pollTimer = nil
        for timer in retries.values { timer.invalidate() }
        retries.removeAll()
        for runner in tasks.values { runner.cancel() }
        tasks.removeAll()
    }

    // Wake debounce replaces normal polling. Each service owns its retry timer.
    func schedule(after seconds: TimeInterval, action: Selector) {
        pollTimer?.invalidate()
        guard state.canPoll, !settings.enabled.isEmpty else { return }
        let timer = Timer(fireAt: Date().addingTimeInterval(seconds), interval: 0, target: self,
                          selector: action, userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    @objc func activityChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.willSleepNotification: state.set(.system, paused: true)
        case NSWorkspace.didWakeNotification: state.set(.system, paused: false)
        case NSWorkspace.screensDidSleepNotification: state.set(.display, paused: true)
        case NSWorkspace.screensDidWakeNotification: state.set(.display, paused: false)
        case NSWorkspace.sessionDidResignActiveNotification: state.set(.inactiveSession, paused: true)
        case NSWorkspace.sessionDidBecomeActiveNotification: state.set(.inactiveSession, paused: false)
        case lockNotification: state.set(.locked, paused: true)
        case unlockNotification: state.set(.locked, paused: false)
        default: return
        }
        stopPolling()
        render()
        guard state.canPoll else { return }
        if !userHidden && !settings.visible.isEmpty { show() }
        schedule(after: 4, action: #selector(afterWake))
    }

    @objc func manage() {
        render()
        NSApp.activate(ignoringOtherApps: true)
        manager.makeKeyAndOrderFront(nil)
    }

    func setService(_ agent: Agent, enabled: Bool) {
        guard settings.enabled.contains(agent) != enabled else { return }
        settings.set(agent, enabled: enabled)
        settings.save(to: defaults)
        if enabled {
            query([agent], authorizeWeb: agent == .workbuddy)
        } else {
            if agent == .antigravity { pendingAGYRefresh = false }
            tasks.removeValue(forKey: agent)?.cancel()
            retries.removeValue(forKey: agent)?.invalidate()
            snapshots[agent] = nil
            failures[agent] = nil
            if settings.enabled.isEmpty { stopPolling() }
        }
        layoutChanged()
    }

    func assign(_ group: QuotaGroup?, to index: Int) {
        settings.assign(group, to: index)
        settings.save(to: defaults)
        layoutChanged()
    }

    private func layoutChanged() {
        render()
        guard !settings.visible.isEmpty else {
            if bar.isVisible { ATDismissBar(bar) }
            return
        }
        if !userHidden && !bar.isVisible { show() }
    }

    func reconnect(_ agent: Agent) {
        guard settings.enabled.contains(agent), tasks[agent] == nil, state.canPoll else { return }
        let authorize = agent == .workbuddy && (failures[agent] != nil || snapshots[agent] == nil)
        guard !authorize || manager.confirm(agent, reconnect: true) else { return }
        query([agent], authorizeWeb: authorize)
    }

    @objc func afterWake() {
        query(settings.agents, retryOnFailure: true, scheduled: true)
    }

    private func scheduleRetry(_ agent: Agent, after seconds: TimeInterval = 12) {
        retries[agent]?.invalidate()
        let timer = Timer(fireAt: Date().addingTimeInterval(seconds), interval: 0, target: self,
                          selector: #selector(retryNetwork(_:)), userInfo: nil, repeats: false)
        retries[agent] = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func retryNetwork(_ timer: Timer) {
        guard let agent = retries.first(where: { $0.value === timer })?.key else { return }
        retries.removeValue(forKey: agent)?.invalidate()
        query([agent])
    }

    @objc func show() {
        guard state.canPoll else { return }
        userHidden = false
        guard !settings.visible.isEmpty else { manage(); return }
        if !bar.isVisible {
            strip.reset()
            supported = ATPresentBar(bar, tray.identifier.rawValue)
        }
    }

    @objc func hide() {
        userHidden = true
        ATDismissBar(bar)
        strip.reset()
    }

    @objc func refresh() {
        // A request already in progress may have sampled quota before the tap.
        // Coalesce taps into one follow-up, without running two agy processes at once.
        if tasks[.antigravity] != nil {
            guard !pendingAGYRefresh else { return }
            pendingAGYRefresh = true
        }
        query(settings.agents)
    }

    @objc func poll() { query(settings.agents, scheduled: true) }

    func query(_ agents: [Agent], retryOnFailure: Bool = false, authorizeWeb: Bool = false, scheduled: Bool = false) {
        guard state.canPoll, !settings.enabled.isEmpty else { return }
        if pollTimer?.isValid != true || agents == settings.agents {
            schedule(after: 60, action: #selector(poll))
        }
        for agent in agents where settings.enabled.contains(agent) && tasks[agent] == nil {
            // An expired or declined login waits for an explicit refresh.
            if scheduled && failures[agent]?.needsLogin == true { continue }
            retries.removeValue(forKey: agent)?.invalidate()
            let runner = RunningTask()
            tasks[agent] = runner
            let read = reader
            DispatchQueue.global(qos: .utility).async(group: workers) {
                let result = read(agent, runner, authorizeWeb)
                DispatchQueue.main.async { [weak self] in
                    self?.complete(agent, runner: runner, result: result, retryOnFailure: retryOnFailure)
                }
            }
        }
        render()
    }

    func complete(_ agent: Agent, runner: RunningTask, result: Result<QuotaSnapshot, ReadFailure>,
                  retryOnFailure: Bool) {
        guard settings.enabled.contains(agent), tasks[agent] === runner else { return }
        tasks[agent] = nil
        let followUp = agent == .antigravity && pendingAGYRefresh
        if agent == .antigravity { pendingAGYRefresh = false }
        switch result {
        case .success(let snapshot):
            let previousCheck = snapshots[agent]?.receivedAt ?? .distantPast
            snapshots[agent] = snapshot
            failures[agent] = nil
            if agent == .antigravity {
                // Recheck just after a reset if the next poll would be appreciably later.
                // Never infer a full bucket or retry a past deadline in a loop.
                if followUp { query([agent]); return }
                let now = Date()
                if let reset = snapshot.windows.compactMap(\.reset).min(),
                   let nextPoll = pollTimer?.fireDate {
                    if reset > now && nextPoll.timeIntervalSince(reset) > 10 {
                        scheduleRetry(agent, after: reset.timeIntervalSince(now) + 2)
                    } else if previousCheck < reset && reset <= now && nextPoll.timeIntervalSince(now) > 12 {
                        // The request straddled a rollover, or the provider is still catching up.
                        scheduleRetry(agent, after: 8)
                    }
                }
            }
        case .failure(let reason):
            failures[agent] = reason
            if reason.needsLogin || !reason.retryAfterWake { snapshots[agent] = nil }
            if followUp && reason.retryAfterWake { query([agent]); return }
            if retryOnFailure && reason.retryAfterWake { scheduleRetry(agent) }
        }
        render()
    }

    func stale(_ agent: Agent) -> Bool {
        failures[agent] != nil || snapshots[agent]?.isStale == true
    }

    func render() {
        let currentLang = lang
        close.title = currentLang.hideButton
        reload.title = tasks.isEmpty ? "↻" : "···"
        reload.isEnabled = !settings.enabled.isEmpty &&
            (tasks.isEmpty || (settings.enabled.contains(.antigravity) && !pendingAGYRefresh))
        let now = Date()
        strip.update(settings.visible.map { group in
            let agent = group.agent
            let error = failures[agent]
            return QuotaCard(group: group, snapshot: snapshots[agent], language: currentLang,
                             checking: tasks[agent] != nil, failure: error?.message(for: agent, in: currentLang),
                             shortFailure: error?.summary(in: currentLang), now: now)
        })
        var statuses = [Agent: String]()
        for agent in settings.agents {
            if !state.canPoll { statuses[agent] = currentLang == .zh ? "已暂停" : "Paused" }
            else if tasks[agent] != nil { statuses[agent] = currentLang.checkingShort }
            else if let error = failures[agent] { statuses[agent] = error.message(for: agent, in: currentLang) }
            else if let snapshot = snapshots[agent] {
                statuses[agent] = snapshot.isStale ? currentLang.staleStatus : currentLang.connected
            } else { statuses[agent] = currentLang == .zh ? "等待查询" : "Pending" }
        }
        manager.update(settings, in: currentLang, checking: Set(tasks.keys), statuses: statuses, canPoll: state.canPoll)
    }

    @objc func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let pref = LanguagePreference(rawValue: raw) else { return }
        languagePreference = pref
        pref.save()
        status.button?.toolTip = lang.tooltip
        render()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let currentLang = lang
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, _ key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm"
        let checked = DateFormatter()
        checked.dateFormat = "MM/dd HH:mm:ss"
        add(currentLang.serviceManagement + "…", #selector(manage), ",")
        menu.addItem(.separator())
        for agent in settings.agents {
            let label = agent.name
            if let snapshot = snapshots[agent] {
                let stamp = snapshot.measuredAt.map(checked.string(from:)) ?? currentLang.timeUnknown
                add("\(label)  ·  \(stale(agent) ? currentLang.staleStatus : currentLang.remainingStatus)  ·  \(stamp)")
                for window in snapshot.windows {
                    let time = window.reset.map { currentLang.menuResetTime(formatter.string(from: $0)) } ?? currentLang.resetUnknown
                    add("    \(window.label(in: currentLang))   \(window.percentage(in: currentLang, precise: agent == .antigravity))    \(time)")
                }
            } else { add(label) }
            if let error = failures[agent] { add("    " + error.message(for: agent, in: currentLang)) }
            if tasks[agent] != nil { add("    \(currentLang.checkingShort)") }
            menu.addItem(.separator())
        }
        if !settings.visible.isEmpty {
            if !supported || !bar.isVisible { add(currentLang.barHiddenNotice) }
            add(currentLang.showBarMenu, #selector(show), "s")
            add(currentLang.hideBarMenu, #selector(hide))
        }
        if !settings.enabled.isEmpty { add(currentLang.refreshMenu, #selector(refresh), "r") }
        let langItem = menu.addItem(withTitle: currentLang.languageMenu, action: nil, keyEquivalent: "")
        let langMenu = NSMenu()
        let choices: [(String, LanguagePreference)] = [
            (currentLang.systemLanguageItem, .system),
            ("简体中文", .zh),
            ("English", .en),
        ]
        for (title, pref) in choices {
            let entry = langMenu.addItem(withTitle: title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = pref.rawValue
            entry.state = languagePreference == pref ? .on : .off
        }
        langItem.submenu = langMenu
        add(currentLang.quitMenu, #selector(quit), "q")
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        stopPolling()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        ATDismissBar(bar)
        if installed { ATRemoveTrayItem(tray) }
        _ = workers.wait(timeout: .now() + 0.5)
    }

    // Optional on-device verification. No account identifiers or provider JSON are logged.
    func checkDisplay() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if !self.tasks.isEmpty { self.checkDisplay(); return }
            print("tray=\(self.installed) API=\(self.supported) visible=\(self.bar.isVisible) items=\(self.bar.templateItems.filter(\.isVisible).count)")
            self.strip.reset()
            for button in self.strip.buttons.prefix(self.settings.visible.count) {
                self.strip.layoutSubtreeIfNeeded()
                print(button.frame, button.accessibilityLabel() ?? "")
                button.performClick(nil)
                self.strip.layoutSubtreeIfNeeded()
                print("detail", self.strip.buttons[1].frame, self.strip.buttons[1].accessibilityLabel() ?? "")
                self.strip.buttons[0].performClick(nil)
            }
            guard !self.settings.visible.isEmpty else { self.quit(); return }
            self.hide()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                print("dismissed=\(!self.bar.isVisible)")
                self.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    print("reopened=\(self.bar.isVisible)")
                    self.quit()
                }
            }
        }
    }
}
