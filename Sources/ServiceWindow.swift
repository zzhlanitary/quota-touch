import AppKit

extension AppLanguage {
    var serviceManagement: String { self == .zh ? "服务管理" : "Manage Services" }
    var reconnect: String { self == .zh ? "重新连接" : "Reconnect" }
    var connected: String { self == .zh ? "已连接" : "Connected" }
    var enable: String { self == .zh ? "允许并启用" : "Allow and Enable" }
}

@MainActor
final class ServiceWindow: NSWindow {
    var onToggle: ((Agent, Bool) -> Void)?
    var onRetry: ((Agent) -> Void)?
    var onAssign: ((QuotaGroup?, Int) -> Void)?
    private(set) var detected = Agent.discover()
    private let intro = NSTextField(labelWithString: "")
    private let scan = NSButton()
    private let placement = NSTextField(labelWithString: "")
    private let hint = NSTextField(labelWithString: "")
    private let footer = NSTextField(labelWithString: "")
    private let slotLabels = (0..<3).map { _ in NSTextField(labelWithString: "") }
    let pickers = (0..<3).map { _ in NSPopUpButton(frame: .zero, pullsDown: false) }
    let switches = Agent.allCases.map { _ in NSSwitch() }
    private let names = Agent.allCases.map { _ in NSTextField(labelWithString: "") }
    private let presence = Agent.allCases.map { _ in NSTextField(labelWithString: "") }
    let states = Agent.allCases.map { _ in NSTextField(wrappingLabelWithString: "") }
    let retries = Agent.allCases.map { _ in NSButton() }
    private var language = AppLanguage.zh
    private var settings = ServiceSettings()
    private var options = [QuotaGroup]()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 620, height: 488),
                   styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        center()
        func place(_ view: NSView, _ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            view.frame = NSRect(x: x, y: 488 - y - h, width: w, height: h)
            contentView?.addSubview(view)
        }
        func rule(_ y: Int) {
            let divider = NSBox()
            divider.boxType = .separator
            place(divider, 22, y, 576, 1)
        }
        for label in presence + slotLabels + [hint, footer] {
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
        }
        for heading in [intro, placement] { heading.font = .systemFont(ofSize: 15, weight: .semibold) }
        place(intro, 24, 22, 400, 22)
        place(scan, 461, 15, 140, 32)
        scan.bezelStyle = .rounded
        scan.target = self
        scan.action = #selector(rescan)
        place(hint, 24, 49, 576, 18)
        for (index, agent) in Agent.allCases.enumerated() {
            let y = 76 + index * 65
            rule(y)
            names[index].font = .systemFont(ofSize: 13, weight: .semibold)
            place(names[index], 24, y+11, 176, 19)
            place(presence[index], 24, y+33, 176, 18)
            states[index].font = .systemFont(ofSize: 12)
            states[index].maximumNumberOfLines = 3
            place(states[index], 211, y+12, 224, 49)
            let retry = retries[index]
            retry.bezelStyle = .rounded
            retry.target = self
            retry.action = #selector(retry(_:))
            retry.tag = index
            place(retry, 441, y+16, 105, 32)
            let toggle = switches[index]
            toggle.target = self
            toggle.action = #selector(toggleService(_:))
            toggle.tag = index
            toggle.setAccessibilityLabel(agent.name)
            place(toggle, 554, y+19, 44, 26)
        }
        rule(336)
        place(placement, 24, 353, 565, 22)
        place(footer, 24, 378, 580, 18)
        for (i, picker) in pickers.enumerated() {
            let x = 22 + i * 196
            place(slotLabels[i], x+3, 408, 180, 18)
            picker.target = self
            picker.action = #selector(selectSlot(_:))
            picker.tag = i
            place(picker, x, 428, 186, 30)
        }
    }

    func update(_ value: ServiceSettings, in lang: AppLanguage, checking: Set<Agent>,
                statuses: [Agent: String], canPoll: Bool) {
        let zh = lang == .zh
        let rebuild = language != lang || options != value.available || pickers[0].numberOfItems == 0
        settings = value
        language = lang
        title = "QuotaTouch · " + lang.serviceManagement
        intro.stringValue = zh ? "额度服务" : "Quota services"
        scan.title = zh ? "重新检测" : "Detect again"
        hint.stringValue = zh ? "仅检测应用和命令行工具。启用前会请求授权，未检测到的服务也可手动启用。" :
            "Detection checks apps and tools only. You can enable any service after confirmation."
        placement.stringValue = zh ? "触控栏布局" : "Touch Bar layout"
        footer.stringValue = zh ? "选择已占用的项目会互换位置。移出触控栏后，仍可在菜单栏查看额度。" :
            "Choose an assigned item to swap slots. Unassigned services stay in the menu bar."
        for (i, agent) in Agent.allCases.enumerated() {
            let on = value.enabled.contains(agent)
            let busy = checking.contains(agent)
            switches[i].state = on ? .on : .off
            names[i].stringValue = agent.name + (agent == .workbuddy ? (zh ? " · 实验性" : " · Preview") : "")
            let status = statuses[agent] ?? (zh ? "未启用" : "Off")
            states[i].stringValue = status
            states[i].toolTip = status
            let height = min(49, ceil(states[i].sizeThatFits(NSSize(width: 224, height: 49)).height))
            states[i].frame = NSRect(x: 211, y: 379.5 - CGFloat(i * 65) - height / 2, width: 224, height: height)
            states[i].textColor = !on ? .secondaryLabelColor : status == lang.connected ? .systemGreen : .labelColor
            retries[i].isHidden = !on
            retries[i].isEnabled = canPoll && !busy
            retries[i].title = status == lang.connected ? (zh ? "刷新" : "Refresh") : lang.reconnect
            retries[i].setAccessibilityLabel(agent.name + " " + retries[i].title)
        }
        refreshPresence()
        options = value.available
        for (i, picker) in pickers.enumerated() {
            let label = (zh ? ["左栏", "中栏", "右栏"] : ["Left", "Center", "Right"])[i]
            slotLabels[i].stringValue = label
            picker.setAccessibilityLabel(label)
            if rebuild {
                picker.removeAllItems()
                picker.addItem(withTitle: zh ? "不显示" : "None")
                picker.addItems(withTitles: options.map { $0.agent == .antigravity ? "AGY · " + $0.name : $0.name })
            }
            picker.selectItem(at: value.slots[i].flatMap { options.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
            picker.isEnabled = !options.isEmpty
        }
    }

    private func refreshPresence() {
        for (i, agent) in Agent.allCases.enumerated() {
            presence[i].stringValue = detected.contains(agent)
                ? (language == .zh ? "检测到本机应用或工具" : "App or CLI detected")
                : (language == .zh ? "未检测到本机工具" : "Not detected locally")
        }
    }

    @objc func rescan() {
        detected = Agent.discover()
        refreshPresence()
        scan.title = language == .zh ? "已检测 · \(detected.count) 项" : "Detected \(detected.count)"
    }

    func confirm(_ agent: Agent, reconnect: Bool = false) -> Bool {
        let alert = NSAlert()
        alert.messageText = (language == .zh ? "允许查询 " : "Allow checks for ") + agent.name + "?"
        let tail = language == .zh ? "\n\n启用后每 60 秒查询一次，可随时在服务管理中关闭。" :
            "\n\nChecks run every 60 seconds. Turn the service off here at any time."
        alert.informativeText = agent.consent(language) + tail
        alert.addButton(withTitle: reconnect ? language.reconnect : language.enable)
        alert.addButton(withTitle: language == .zh ? "取消" : "Cancel").keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }

    @objc private func toggleService(_ sender: NSSwitch) {
        let agent = Agent.allCases[sender.tag]
        let on = sender.state == .on
        sender.state = settings.enabled.contains(agent) ? .on : .off
        if !on || confirm(agent) { onToggle?(agent, on) }
    }

    @objc private func retry(_ sender: NSButton) { onRetry?(Agent.allCases[sender.tag]) }

    @objc private func selectSlot(_ sender: NSPopUpButton) {
        let index = sender.indexOfSelectedItem - 1
        onAssign?(options.indices.contains(index) ? options[index] : nil, sender.tag)
    }
}
