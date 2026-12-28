import AppKit

// Keep one Touch Bar item across transitions so the refresh and hide
// controls stay anchored while the quota area switches between overview and details.
final class QuotaStrip: NSView {
    let buttons = (0..<3).map { _ in QuotaButton() }
    private var cards = [QuotaCard]()
    private(set) var selection: QuotaGroup?

    override var intrinsicContentSize: NSSize { NSSize(width: 472, height: 30) }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 472, height: 30))
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let preferred = widthAnchor.constraint(equalToConstant: 472)
        preferred.priority = .defaultHigh
        NSLayoutConstraint.activate([preferred, widthAnchor.constraint(greaterThanOrEqualToConstant: 308),
                                     heightAnchor.constraint(equalToConstant: 30)])
        for button in buttons {
            button.isBordered = false
            button.title = ""
            button.target = self
            button.action = #selector(tapped(_:))
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    func update(_ cards: [QuotaCard]) {
        precondition(cards.count <= buttons.count)
        if !cards.contains(where: { $0.group == selection }) { selection = nil }
        self.cards = cards
        displayCards()
    }

    func reset() {
        selection = nil
        displayCards()
    }

    @objc private func tapped(_ sender: QuotaButton) {
        guard let card = sender.card else { return }
        selection = selection == nil ? card.group : nil
        displayCards()
    }

    private func displayCards() {
        let count = selection == nil ? cards.count : 2
        for (index, button) in buttons.enumerated() {
            button.isHidden = index >= count
            if button.isHidden { button.clear() }
        }
        if let card = cards.first(where: { $0.group == selection }) {
            buttons[0].configure(card, as: .back)
            buttons[1].configure(card, as: .details)
        } else {
            for (button, card) in zip(buttons, cards) { button.configure(card, as: .overview) }
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let gap: CGFloat = bounds.width < 420 ? 4 : 8
        let widths: [CGFloat]
        if selection != nil {
            let back = min(112, round(bounds.width * 0.28))
            widths = [back, bounds.width - gap - back]
        } else if cards.count == 3 {
            let names = cards.map { $0.group.labelWidth }
            let space = (bounds.width - 2 * gap - names.reduce(0, +)) / 3
            widths = names.map { $0 + space }
        } else if cards.count == 2 {
            widths = Array(repeating: (bounds.width - gap) / 2, count: 2)
        } else {
            widths = cards.isEmpty ? [] : [bounds.width]
        }
        var x: CGFloat = 0
        for (index, width) in widths.enumerated() {
            let end = index == widths.count - 1 ? bounds.width : ((x + width) * 2).rounded() / 2
            buttons[index].frame = NSRect(x: x, y: 0, width: end - x, height: bounds.height)
            x = end + gap
        }
    }
}

private extension QuotaGroup {
    var labelWidth: CGFloat {
        switch self {
        case .codex: return 45
        case .gemini: return 51
        case .claudeGPT: return 39
        case .claude: return 53
        case .workbuddy: return 56
        }
    }

    var color: NSColor {
        switch agent {
        case .codex: return NSColor(rgb: 0x086055)
        case .antigravity: return NSColor(rgb: 0x304899)
        case .claude: return NSColor(rgb: 0x65428c)
        case .workbuddy: return NSColor(rgb: 0x006580)
        }
    }
}

private extension NSColor {
    convenience init(rgb: Int) {
        self.init(srgbRed: CGFloat(rgb >> 16) / 255,
                  green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

final class QuotaButton: NSButton {
    enum Mode { case overview, back, details }
    private(set) var card: QuotaCard?
    private var mode = Mode.overview
    override var isFlipped: Bool { true }

    func clear() {
        card = nil
        setAccessibilityLabel(nil)
        needsDisplay = true
    }

    func configure(_ card: QuotaCard, as mode: Mode) {
        self.card = card
        self.mode = mode
        isEnabled = mode != .details
        setAccessibilityRole(mode == .details ? .staticText : .button)
        setAccessibilityLabel(mode == .back ? "\(card.language.backLabel) · \(card.group.name)" : card.accessibilityText(detail: mode == .details))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let card, !bounds.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).addClip()
        let neutral = NSColor(rgb: 0x505052)
        let base = card.group.color
        (mode == .back || card.stale || card.columns.isEmpty ? neutral : base).setFill()
        bounds.fill()
        if mode == .back {
            drawName("‹  " + card.group.name, in: bounds, size: 13, card: card)
        } else if card.columns.isEmpty {
            if mode == .overview {
                line(card.group.shortName, size: 12, in: bounds, y: 8)
                line(card.status, size: 11, in: bounds, y: 22, weight: .medium)
            } else {
                line(card.explanation, size: 12, in: bounds, y: 15, weight: .medium)
            }
        } else {
            drawColumns(card)
        }
        if isHighlighted {
            NSColor.white.withAlphaComponent(0.16).setFill()
            bounds.fill()
        }
    }

    private func drawName(_ name: String, in rect: NSRect, size: CGFloat, card: QuotaCard) {
        line(name, size: size, in: rect, y: card.stale ? 8 : 15)
        if card.stale {
            line(card.language.staleStatus, size: 10, in: rect, y: 22, weight: .medium)
        }
    }

    private func drawColumns(_ card: QuotaCard) {
        let detail = mode == .details
        let wide = bounds.width >= 205
        let narrow = bounds.width < 128
        let group = card.group
        let nameWidth: CGFloat = detail ? 0 : (wide ? min(116, bounds.width * 0.34) :
            (narrow ? 28 : group.labelWidth))
        if !detail {
            let name: String
            switch group {
            case .claude: name = wide ? group.name : (narrow ? "CC" : "Claude")
            case .workbuddy: name = wide ? group.name : (narrow ? "WB" : "Buddy")
            case .claudeGPT: name = wide ? group.name : group.shortName
            default: name = narrow ? String(group.name.prefix(1)) : group.name
            }
            let label = NSRect(x: 0, y: 0, width: nameWidth, height: 30)
            if !wide && !narrow && !card.stale && (group == .workbuddy || group == .claude) {
                line(group == .workbuddy ? "Work" : "Claude", size: 11.5, in: label, y: 8)
                line(group == .workbuddy ? "Buddy" : "Code", size: 11, in: label, y: 22)
            } else {
                drawName(name, in: label, size: wide ? 12.5 : 11.6, card: card)
            }
        }
        let width = (bounds.width - nameWidth) / CGFloat(card.columns.count)
        for (index, column) in card.columns.enumerated() {
            let rect = NSRect(x: nameWidth + CGFloat(index) * width, y: 0, width: width, height: 30)
            switch column.tone {
            case .warning: NSColor(rgb: 0xa94e06).setFill()
            case .critical: NSColor(rgb: 0xb22d36).setFill()
            case .unknown: NSColor(rgb: 0x505052).setFill()
            case .normal: break
            }
            if column.tone != .normal { rect.fill() }
            if rect.minX > 0 && (column.tone == .normal || index > 0 && card.columns[index - 1].tone == column.tone) {
                NSColor.white.withAlphaComponent(0.27).setFill()
                NSRect(x: rect.minX, y: 5, width: 0.5, height: 20).fill()
            }
            let period = text(column.period, detail ? 10.5 : 10, .medium, opacity: detail ? 1 : 0.92)
            let first = NSMutableAttributedString(attributedString: period)
            if !column.period.isEmpty { first.append(text(detail ? "  " : " ", 10, .medium)) }
            let amount = detail ? column.detailPercentage ?? column.percentage : column.percentage
            first.append(text(amount, 12.5, detail ? .semibold : .bold))
            center(first, in: rect, y: 8.5)
            let countdown = detail ? text(column.countdown, 11.5, .medium)
                                   : text(column.clock, 10.2, .regular, opacity: 0.86)
            center(countdown, in: rect, y: 22)
        }
    }

    private func text(_ value: String, _ size: CGFloat, _ weight: NSFont.Weight,
                      opacity: CGFloat = 1) -> NSAttributedString {
        NSAttributedString(string: value, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor.white.withAlphaComponent(opacity), .kern: -0.2
        ])
    }

    private func line(_ value: String, size: CGFloat, in rect: NSRect, y: CGFloat,
                      weight: NSFont.Weight = .semibold) {
        center(text(value, size, weight), in: rect, y: y)
    }

    // Compress only lines that would cross a divider (e.g. Wk >99%).
    private func center(_ value: NSAttributedString, in rect: NSRect, y: CGFloat) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let size = value.size()
        let scale = min(1, (rect.width - 3) / max(1, size.width))
        context.saveGState()
        context.translateBy(x: rect.midX, y: y)
        context.scaleBy(x: scale, y: 1)
        value.draw(at: NSPoint(x: -size.width / 2, y: -size.height / 2))
        context.restoreGState()
    }
}
