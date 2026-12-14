import AppKit

// Keep the original Touch Bar identifiers across the QuotaTouch rename.
private let prefix = "org.agenttouchbar.quota."
private let showNotification = Notification.Name(prefix + "show")
private let diagnostic = CommandLine.arguments.contains("--check")

private let lockNotification = Notification.Name("com.apple.screenIsLocked")
private let unlockNotification = Notification.Name("com.apple.screenIsUnlocked")

@MainActor
final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let tray = NSCustomTouchBarItem(identifier: .init(prefix + "tray"))
    let bar = NSTouchBar()
    let left = QuotaButton()
    let right = QuotaButton()
    let reload = NSButton()
    var installed = false
    var supported = false
    var userHidden = false
    var state = PollingState()
    var pollTimer: Timer?
    let workers = DispatchGroup()
    var tasks = [Agent: RunningTask]()
    var snapshots = [Agent: QuotaSnapshot]()
    var failures = [Agent: ReadFailure]()
    var detail: Agent?
    var page = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        let symbol = NSImage(systemSymbolName: "gauge.with.dots.needle.67percent", accessibilityDescription: "QuotaTouch")
        if let symbol {
            status.button?.image = symbol
            tray.view = NSButton(image: symbol, target: self, action: #selector(show))
        } else {
            status.button?.title = "QT"
            tray.view = NSButton(title: "QT", target: self, action: #selector(show))
        }
        status.button?.toolTip = "QuotaTouch · 剩余额度"
        func item(_ name: String, _ button: NSButton, _ width: CGFloat, _ action: Selector) -> NSCustomTouchBarItem {
            let item = NSCustomTouchBarItem(identifier: .init(prefix + name))
            button.target = self
            button.action = action
            button.bezelStyle = .rounded
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            if let quota = button as? QuotaButton {
                quota.configureWidth(width, minimum: button === left ? 138 : 170)
            } else {
                button.widthAnchor.constraint(equalToConstant: width).isActive = true
            }
            item.view = button
            return item
        }
        let close = NSButton(title: "收起", target: nil, action: nil)
        let items = [item("left", left, 194, #selector(tapLeft)),
                     item("right", right, 270, #selector(tapRight)),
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
            show()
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
        pollTimer?.invalidate()
        pollTimer = nil
        for runner in tasks.values { runner.cancel() }
        tasks.removeAll()
    }

    // A single timer is shared by normal polling, wake debounce and network retry.
    func schedule(after seconds: TimeInterval, action: Selector) {
        pollTimer?.invalidate()
        guard state.canPoll else { return }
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
        guard state.canPoll else { return }
        render()
        if !userHidden { show() }
        schedule(after: 4, action: #selector(afterWake))
    }

    @objc func afterWake() {
        query(Agent.allCases, retryOnFailure: true)
    }

    @objc func retryNetwork() {
        query(Agent.allCases.filter { failures[$0]?.retryAfterWake == true })
    }

    @objc func show() {
        guard state.canPoll else { return }
        userHidden = false
        if !bar.isVisible {
            if detail != nil { detail = nil; page = 0; render() }
            supported = ATPresentBar(bar, tray.identifier.rawValue)
        }
    }
    @objc func hide() { userHidden = true; ATDismissBar(bar); detail = nil; page = 0; render() }
    @objc func tapLeft() { detail = detail == nil ? .codex : nil; page = 0; render() }
    @objc func tapRight() {
        if let agent = detail {
            page += 1
            if page >= snapshots[agent]?.windows.count ?? 0 { detail = nil; page = 0 }
        } else { detail = .antigravity; page = 0 }
        render()
    }

    @objc func refresh() { query(Agent.allCases) }

    func query(_ agents: [Agent], retryOnFailure: Bool = false) {
        guard state.canPoll else { return }
        schedule(after: 60, action: #selector(refresh))
        for agent in agents where tasks[agent] == nil {
            let runner = RunningTask()
            tasks[agent] = runner
            DispatchQueue.global(qos: .utility).async(group: workers) {
                let result = fetch(agent, using: runner)
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.tasks[agent] === runner else { return }
                    self.tasks[agent] = nil
                    switch result {
                    case .success(let snapshot):
                        self.snapshots[agent] = snapshot
                        self.failures[agent] = nil
                    case .failure(let reason):
                        self.failures[agent] = reason
                        if retryOnFailure && reason.retryAfterWake {
                            self.schedule(after: 12, action: #selector(self.retryNetwork))
                        }
                    }
                    self.render()
                }
            }
        }
        render()
    }

    func stale(_ agent: Agent) -> Bool {
        failures[agent] != nil || snapshots[agent]?.isStale == true
    }

    func paint(_ button: QuotaButton, _ agent: Agent, _ text: String, remaining: Double?, compact: [String] = []) {
        let old = stale(agent) && snapshots[agent] != nil
        button.display(([text] + compact).map { (old ? "过期 " : "") + $0 })
        if let remaining, remaining <= 10 { button.bezelColor = .systemRed }
        else if let remaining, remaining <= 25 { button.bezelColor = .systemOrange }
        else if old || remaining == nil { button.bezelColor = .darkGray }
        else {
            button.bezelColor = agent == .codex
                ? NSColor(srgbRed: 0.03, green: 0.38, blue: 0.33, alpha: 1)
                : NSColor(srgbRed: 0.18, green: 0.28, blue: 0.60, alpha: 1)
        }
    }

    func summary(_ agent: Agent, button: QuotaButton) {
        guard let snapshot = snapshots[agent] else {
            let state = tasks[agent] == nil ? "不可用" : "查询中…"
            paint(button, agent, "\(agent.name)  \(state)", remaining: nil)
            return
        }
        let windows = snapshot.windows
        let common = ["5h", "周"].first { period in
            windows.count >= 2 && windows.prefix(2).allSatisfy { $0.label.hasSuffix(" " + period) }
        }
        let firstTwo = windows.prefix(2).map { window in
            let label = common.map { String(window.label.dropLast($0.count + 1)) } ?? window.label
            return label.replacingOccurrences(of: "Claude/GPT", with: "C/G") + " " + window.percentage
        }.joined(separator: "  ")
        var title = agent.name + (common.map { " " + $0 } ?? "") + "  " + firstTwo
        if windows.count > 2 { title += " +\(windows.count - 2)" }
        let first = windows[0]
        let more = windows.count > 1 ? " +\(windows.count - 1)" : ""
        let minimum = windows.compactMap(\.remaining).min()
        let lowest = windows.first { $0.remaining == minimum } ?? first
        var compact = ["\(agent.name) \(first.label) \(first.percentage)\(more)"]
        if windows.count > 1 {
            compact.append("\(agent.name) 最低 \(lowest.percentage)")
        }
        compact.append("\(agent.name) \(lowest.percentage)")
        paint(button, agent, title, remaining: minimum, compact: compact)
    }

    func render() {
        reload.title = tasks.isEmpty ? "↻" : "···"
        reload.isEnabled = tasks.isEmpty
        guard let agent = detail else {
            summary(.codex, button: left)
            summary(.antigravity, button: right)
            return
        }
        left.bezelColor = .darkGray
        guard let windows = snapshots[agent]?.windows else {
            left.display(["‹  \(agent.name)  返回"])
            right.display([failures[agent]?.message ?? "正在读取…", "请查看菜单栏"])
            right.bezelColor = .darkGray
            return
        }
        page = min(page, windows.count - 1)
        let window = windows[page]
        let position = "\(page + 1)/\(windows.count) ›"
        left.display(["‹  \(agent.name)  \(window.label)", "‹ \(window.label)", "‹ \(window.label.prefix(8))…"])
        paint(right, agent, "\(window.percentage)  ·  \(window.countdown)   \(position)",
              remaining: window.remaining, compact: ["\(window.percentage) \(window.countdown)",
                                                     "\(window.percentage)  \(position)"])
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector? = nil, _ key: String = "") {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm"
        for agent in Agent.allCases {
            let label = agent == .codex ? "Codex" : "Antigravity"
            if let snapshot = snapshots[agent] {
                let stamp = snapshot.measuredAt.map(formatter.string(from:)) ?? "时间未知"
                add("\(label)  ·  \(stale(agent) ? "已过期" : "剩余")  ·  \(stamp)")
                for window in snapshot.windows {
                    let time = window.reset.map { formatter.string(from: $0) + " 重置" } ?? "重置时间未知"
                    add("    \(window.label)   \(window.percentage)    \(time)")
                }
            } else { add(label) }
            if let error = failures[agent] { add("    " + error.message) }
            if tasks[agent] != nil { add("    查询中…") }
            menu.addItem(.separator())
        }
        if !supported || !bar.isVisible { add("触控栏未显示") }
        add("显示额度栏", #selector(show), "s")
        add("收起额度栏", #selector(hide))
        add("立即刷新", #selector(refresh), "r")
        add("退出 QuotaTouch", #selector(quit), "q")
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
            print(self.left.title, "|", self.right.title)
            print("widths", self.left.bounds.width, self.right.bounds.width)
            print("compact", self.left.fittingTitle(for: 138), "|", self.right.fittingTitle(for: 170))
            self.left.performClick(nil)
            print(self.left.title, "|", self.right.title)
            self.tapLeft()
            self.right.performClick(nil)
            for _ in 0..<(self.snapshots[.antigravity]?.windows.count ?? 1) {
                print(self.left.title, "|", self.right.title)
                self.tapRight()
            }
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

// Acquire ownership before creating the status item, registering with the
// Control Strip or launching a helper. --check observes the same lock.
// Share the lock with Agent Touch Bar so old and new builds cannot run together.
let lockDirectory = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/AgentTouchBar", isDirectory: true)
do {
    guard let owner = try InstanceLock(directory: lockDirectory) else {
        if diagnostic {
            print("请先退出已运行的 QuotaTouch，再执行自检。")
            exit(1)
        }
        DistributedNotificationCenter.default().postNotificationName(
            showNotification, object: nil, userInfo: nil, deliverImmediately: true)
        exit(0)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let controller = Controller()
    app.delegate = controller
    withExtendedLifetime((owner, controller)) { app.run() }
} catch {
    NSLog("无法取得 QuotaTouch 实例锁，已停止启动。")
    exit(1)
}
