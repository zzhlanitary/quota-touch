import AppKit

// Exercise the AppKit constraints without needing a Touch Bar or a signed-in account.
@main
struct LayoutTest {
    @MainActor static func main() {
        _ = NSApplication.shared
        let host = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 40),
                            styleMask: .borderless, backing: .buffered, defer: false)
        let root = host.contentView!
        let container = NSView()
        root.addSubview(container)
        container.translatesAutoresizingMaskIntoConstraints = false
        let available = container.widthAnchor.constraint(equalToConstant: 464)
        NSLayoutConstraint.activate([available, container.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            container.heightAnchor.constraint(equalToConstant: 30), container.centerYAnchor.constraint(equalTo: root.centerYAnchor)])
        let left = QuotaButton()
        let right = QuotaButton()
        for button in [left, right] {
            container.addSubview(button)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            button.centerYAnchor.constraint(equalTo: container.centerYAnchor).isActive = true
        }
        left.configureWidth(194, minimum: 138)
        right.configureWidth(270, minimum: 170)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            left.trailingAnchor.constraint(equalTo: right.leadingAnchor),
            right.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
        left.display(["Codex  5h 100% 周 97%", "Codex 97%"])
        right.display(["过期 AGY Gemini 85% C/G 100% +2", "过期 AGY 最低 85%"])
        for width in [464, 308, 464] {
            available.constant = CGFloat(width)
            root.layoutSubtreeIfNeeded()
            let allocated = [left, right].map { $0.alignmentRect(forFrame: $0.frame).width }
            print(width, allocated, left.title, "|", right.title)
            fflush(stdout)
            precondition(allocated.reduce(0, +) == CGFloat(width))
            precondition(left.title.contains("97%") && right.title.contains("过期") && right.title.contains("85%"))
            precondition(right.title.contains("Gemini") == (width == 464))
            for button in [left, right] {
                let measured = (button.title as NSString).size(withAttributes: [.font: button.font!]).width
                precondition(measured <= button.bounds.width - 26)
            }
        }
    }
}
