import AppKit

// No tray registration, helper process or access to a provider account.
@main
struct ManagementTest {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let key = "management-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: key)!
        defer { defaults.removePersistentDomain(forName: key) }
        let controller = Controller(settings: ServiceSettings(), defaults: defaults)
        controller.reader = { _, _, _ in .failure(.invalid) }
        controller.userHidden = true
        controller.languagePreference = .zh
        let manager = controller.manager
        let menu = NSMenu()
        controller.render()
        controller.refresh()
        manager.rescan()
        controller.menuNeedsUpdate(menu)
        precondition(controller.tasks.isEmpty && controller.pollTimer == nil)
        precondition(menu.items.first?.title == "服务管理…" && !manager.pickers[0].isEnabled)
        func sample(_ agent: Agent) -> QuotaSnapshot {
            let now = Date()
            let windows = [QuotaWindow(baseName: agent == .antigravity ? "Gemini" : "", windowMinutes: 300,
                                       fallbackIndex: 1, isExtraFallback: false, remaining: 8, reset: nil)]
            return QuotaSnapshot(provider: agent.rawValue, windows: windows, measuredAt: now, receivedAt: now, source: "")
        }
        func finish(_ agent: Agent, _ result: Result<QuotaSnapshot, ReadFailure>, retry: Bool = false) {
            controller.complete(agent, runner: controller.tasks[agent]!, result: result, retryOnFailure: retry)
        }
        for agent in Agent.allCases { controller.setService(agent, enabled: true) }
        precondition(controller.tasks.count == 4 && controller.settings.available.count == 5)
        let initial = controller.tasks[.antigravity]!
        precondition(controller.reload.isEnabled)
        controller.refresh()
        controller.refresh()
        precondition(controller.tasks[.antigravity] === initial && !controller.reload.isEnabled)
        finish(.codex, .success(sample(.codex)))
        finish(.antigravity, .success(sample(.antigravity)))
        precondition(controller.tasks[.antigravity] != nil && controller.tasks[.antigravity] !== initial)
        func gemini(_ remaining: Double, reset: Date?) -> QuotaSnapshot {
            let window = QuotaWindow(baseName: "Gemini", windowMinutes: 300, fallbackIndex: 1,
                                     isExtraFallback: false, remaining: remaining, reset: reset)
            return QuotaSnapshot(provider: "antigravity", windows: [window], measuredAt: Date(),
                                 receivedAt: Date(), source: "cli")
        }
        let deadline = Date().addingTimeInterval(20)
        finish(.antigravity, .success(gemini(57.81, reset: deadline)))
        precondition(controller.tasks[.antigravity] == nil)
        let rollover = controller.retries[.antigravity]!
        precondition(abs(rollover.fireDate.timeIntervalSince(deadline) - 2) < 0.2)
        controller.menuNeedsUpdate(menu)
        precondition(menu.items.contains { $0.title.contains("57.8%") })
        controller.retryNetwork(rollover)
        precondition(controller.tasks[.antigravity] != nil && controller.tasks[.codex] == nil)
        finish(.antigravity, .success(gemini(100, reset: nil)))
        precondition(controller.retries[.antigravity] == nil)
        precondition(controller.strip.buttons[1].card?.columns.first?.percentage == "100%")
        finish(.claude, .failure(.providerFailed(.login)))
        finish(.workbuddy, .failure(.providerFailed(.network)), retry: true)
        precondition(manager.states[0].stringValue == "已连接")
        precondition(manager.states[2].stringValue.contains("claude auth login"))
        let retry = controller.retries[.workbuddy]!
        controller.setService(.workbuddy, enabled: false)
        controller.retryNetwork(retry)
        precondition(!retry.isValid && controller.tasks.isEmpty)
        let picker = manager.pickers[0]
        picker.selectItem(at: 3)
        _ = picker.sendAction(picker.action!, to: picker.target)
        precondition(controller.settings.visible == [.claudeGPT, .gemini, .codex])
        controller.assign(.claude, to: 2)
        let saved = controller.settings
        manager.rescan()
        precondition(controller.settings == saved && controller.tasks.isEmpty)
        controller.menuNeedsUpdate(menu)
        precondition(menu.items.contains { $0.title.hasPrefix("Codex") })
        precondition(!menu.items.contains { $0.title.contains("WorkBuddy") })
        let view = manager.contentView!
        view.layoutSubtreeIfNeeded()
        func capture(_ name: String) throws {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1240, pixelsHigh: 976,
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            let ctx = NSGraphicsContext(bitmapImageRep: rep)!
            ctx.cgContext.scaleBy(x: 2, y: 2)
            manager.appearance = NSAppearance(named: .aqua)
            ctx.cgContext.setFillColor(NSColor(white: 0.965, alpha: 1).cgColor)
            ctx.cgContext.fill(view.bounds)
            view.displayIgnoringOpacity(view.bounds, in: ctx)
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/" + name + ".png"))
        }
        try capture("services")
        controller.languagePreference = .en
        controller.render()
        try capture("services-en")
        controller.languagePreference = .zh
        controller.poll()
        precondition(controller.tasks[.claude] == nil)
        finish(.codex, .success(sample(.codex)))
        finish(.antigravity, .success(sample(.antigravity)))
        controller.reconnect(.claude)
        finish(.claude, .success(sample(.claude)))
        precondition(manager.states[2].stringValue == "已连接")
        controller.activityChanged(Notification(name: NSWorkspace.willSleepNotification))
        controller.refresh()
        precondition(controller.tasks.isEmpty && controller.pollTimer == nil)
        controller.activityChanged(Notification(name: NSWorkspace.didWakeNotification))
        precondition(controller.tasks.isEmpty && (controller.pollTimer?.fireDate.timeIntervalSinceNow ?? 0) > 3)
        controller.afterWake()
        finish(.antigravity, .failure(.timeout), retry: true)
        precondition(controller.stale(.antigravity) && controller.snapshots[.antigravity] != nil)
        finish(.claude, .failure(.providerFailed(.login)), retry: true)
        precondition(controller.snapshots[.claude] == nil && controller.retries.count == 1)
        finish(.codex, .success(sample(.codex)))
        controller.retryNetwork(controller.retries[.antigravity]!)
        precondition(controller.tasks.count == 1)
        let previous = controller.tasks[.antigravity]!
        controller.setService(.antigravity, enabled: false)
        controller.setService(.antigravity, enabled: true)
        controller.complete(.antigravity, runner: previous, result: .success(sample(.antigravity)), retryOnFailure: false)
        precondition(previous.isCancelled && controller.snapshots[.antigravity] == nil)
        precondition(controller.tasks[.antigravity] != nil)
        let expired = Date().addingTimeInterval(-5)
        finish(.antigravity, .success(gemini(17, reset: expired)))
        precondition(controller.stale(.antigravity))
        controller.retryNetwork(controller.retries[.antigravity]!)
        finish(.antigravity, .success(gemini(17, reset: expired)))
        precondition(controller.retries[.antigravity] == nil, "Expired response caused repeated retries")
        controller.refresh()
        controller.refresh()
        controller.activityChanged(Notification(name: NSWorkspace.willSleepNotification))
        controller.activityChanged(Notification(name: NSWorkspace.didWakeNotification))
        controller.afterWake()
        finish(.antigravity, .success(sample(.antigravity)))
        precondition(controller.tasks[.antigravity] == nil, "Manual refresh survived pause")
        for agent in Agent.allCases { controller.setService(agent, enabled: false) }
        precondition(controller.tasks.isEmpty && controller.retries.isEmpty && controller.pollTimer == nil)
        precondition(controller.snapshots.isEmpty && controller.settings.visible.isEmpty)
        controller.languagePreference = .en
        controller.render()
        precondition(manager.title.contains("Manage Services") && manager.pickers[0].title == "None")
        print("PASS: management, slot swap, menu-only quotas, wake retries, login recovery, cancellation and late results")
    }
}
