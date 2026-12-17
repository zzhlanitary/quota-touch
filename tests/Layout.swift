import AppKit

// Exercise the same buttons as the Touch Bar, without installing the tray
// item or reading an account. Save a 2x contact sheet for visual inspection.
@main
struct LayoutTest {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 40),
                            styleMask: .borderless, backing: .buffered, defer: false)
        let root = host.contentView!
        let strip = QuotaStrip()
        root.addSubview(strip)
        strip.translatesAutoresizingMaskIntoConstraints = false
        let available = strip.widthAnchor.constraint(equalToConstant: 472)
        NSLayoutConstraint.activate([available, strip.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                                     strip.centerYAnchor.constraint(equalTo: root.centerYAnchor)])
        let now = Date()
        let classic: [QuotaGroup] = [.codex, .gemini, .claudeGPT]
        func cards(_ lang: AppLanguage = .zh, full: Bool = false, weekly: Bool = false,
                   stale: Bool = false, warning: Bool = false) -> [QuotaCard] {
            let samples = [[85, warning ? 20 : 72, 150, 9960],
                           [warning ? 8 : 95, 68, warning ? 42 : 257, 9960],
                           [100, 32, 200, 7920]]
            return classic.map { group in
                let row = samples[classic.firstIndex(of: group)!]
                let single = group == .codex && weekly
                let indices: [Int] = single ? [1] : [0, 1]
                let windows = indices.map { i -> QuotaWindow in
                    let value: Double = full ? 100 : (single ? 98 : Double(row[i]))
                    let minutes: Int = full ? [299, 10020][i] : row[2+i]
                    let reset = now.addingTimeInterval(Double(minutes * 60))
                    return QuotaWindow(baseName: group.name, windowMinutes: i == 0 ? 300 : 10080,
                                fallbackIndex: i, isExtraFallback: false,
                                remaining: value, reset: reset)
                }
                let snapshot = QuotaSnapshot(provider: group == .codex ? "codex" : "antigravity",
                                             windows: windows, measuredAt: now, receivedAt: now, source: "")
                return QuotaCard(group: group, snapshot: snapshot, language: lang,
                                 failure: stale ? "Offline" : nil, now: now)
            }
        }

        let rowCount = 19
        let sheet = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 944, pixelsHigh: 80 * rowCount,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: sheet)!
        context.cgContext.scaleBy(x: 2, y: 2)
        context.cgContext.setFillColor(NSColor.black.cgColor)
        context.cgContext.fill(CGRect(x: 0, y: 0, width: 472, height: 40 * rowCount))
        var row = 0
        var expectedCount = 3
        func capture(_ width: CGFloat = 472) {
            available.constant = width
            root.layoutSubtreeIfNeeded()
            let visible = strip.buttons.filter { !$0.isHidden }
            precondition(visible.count == (strip.selection == nil ? expectedCount : 2))
            precondition(visible.last!.frame.maxX == width)
            precondition(visible.allSatisfy { $0.frame.height == 30 && $0.frame.width > 80 })
            if width == 472 && (strip.selection != nil || row < 12) {
                let expected: [CGFloat] = strip.selection == nil ? [152, 158, 146] : [112, 352]
                precondition(visible.map { $0.frame.width } == expected)
            }
            context.cgContext.saveGState()
            context.cgContext.translateBy(x: 0, y: CGFloat((rowCount - row) * 40 - 35))
            strip.displayIgnoringOpacity(strip.bounds, in: context)
            context.cgContext.restoreGState()
            row += 1
        }
        strip.update(cards())
        capture()
        strip.update(cards(warning: true))
        capture()
        strip.update(cards(weekly: true))
        capture()
        strip.update(cards(full: true))
        capture()
        strip.update(cards())
        for group in classic {
            strip.buttons[classic.firstIndex(of: group)!].performClick(nil)
            precondition(strip.selection == group && !strip.buttons[1].isEnabled)
            strip.update(cards())
            precondition(strip.selection == group && strip.buttons[1].card?.group == group)
            capture()
            strip.buttons[0].performClick(nil)
            precondition(strip.selection == nil)
        }
        strip.update(cards(.en, full: true))
        capture()
        capture(308)
        strip.update(cards(stale: true, warning: true))
        capture(400)
        strip.update(classic.map { QuotaCard(group: $0, snapshot: nil, language: .en,
                                                         checking: $0 == .codex, failure: nil) })
        capture()
        strip.buttons[2].performClick(nil)
        capture()
        strip.reset()
        precondition(strip.selection == nil && !strip.buttons[2].isHidden)
        strip.update([])
        root.layoutSubtreeIfNeeded()
        precondition(strip.buttons.allSatisfy { $0.isHidden && $0.card == nil })
        func example(_ lang: AppLanguage) -> [QuotaCard] {
            let balance = CreditBalance(left: 450, total: 500)
            let credit = QuotaWindow(label: "Credits", remaining: balance.percent,
                                     reset: now.addingTimeInterval(18*86400), credits: balance)
            let claude = [300,10080].enumerated().map { i, minutes in
                QuotaWindow(baseName: "", windowMinutes: minutes, fallbackIndex: i, isExtraFallback: false,
                            remaining: i == 0 ? 22 : 64, reset: now.addingTimeInterval(i == 0 ? 4320 : 288000))
            }
            func make(_ group: QuotaGroup, _ windows: [QuotaWindow]) -> QuotaCard {
                let snapshot = QuotaSnapshot(provider: group.agent.rawValue, windows: windows,
                                             measuredAt: now, receivedAt: now, source: "")
                return QuotaCard(group: group, snapshot: snapshot, language: lang, now: now)
            }
            return [cards(lang)[2], make(.workbuddy, [credit]), make(.claude, claude)]
        }
        let exampleCards = example(.zh)
        strip.update(exampleCards)
        capture()
        strip.buttons[1].performClick(nil)
        precondition(strip.selection == .workbuddy)
        capture()
        strip.update([exampleCards[2]])
        precondition(strip.selection == nil)
        expectedCount = 1
        capture()
        strip.buttons[0].performClick(nil)
        capture()
        strip.buttons[0].performClick(nil)
        strip.update(Array(exampleCards.dropFirst()))
        expectedCount = 2
        capture()
        strip.update(example(.en))
        expectedCount = 3
        capture()
        capture(308)
        precondition(row == rowCount)
        try sheet.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/layout.png"))
        print("PASS: dual-row widths, details, refresh, back, reset and status views")
    }
}
