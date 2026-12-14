import AppKit

// AppKit assigns the available width after reserving the system Control Strip.
final class QuotaButton: NSButton {
    private var choices = [String]()
    private var preferred: CGFloat = 0
    private var lastLayoutWidth: CGFloat = -1

    func configureWidth(_ width: CGFloat, minimum: CGFloat) {
        preferred = width
        let ideal = widthAnchor.constraint(equalToConstant: width)
        ideal.priority = .defaultHigh
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([ideal, widthAnchor.constraint(greaterThanOrEqualToConstant: minimum)])
    }

    func display(_ options: [String]) {
        choices = options
        updateTitle()
    }

    func fittingTitle(for width: CGFloat) -> String {
        let attributes: [NSAttributedString.Key: Any] = [.font: font ?? NSFont.systemFont(ofSize: 13)]
        return choices.first { ($0 as NSString).size(withAttributes: attributes).width <= width - 26 }
            ?? choices.last ?? ""
    }

    private func updateTitle() {
        let next = fittingTitle(for: bounds.width > 0 ? bounds.width : preferred)
        if title != next { title = next }
    }

    override func layout() {
        if abs(bounds.width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = bounds.width
            updateTitle()
        }
        super.layout()
    }
}
