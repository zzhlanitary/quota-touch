import Foundation

extension QuotaGroup {
    // Primary and extra windows may arrive in any order. Never infer a
    // model from its position, or mistake an extra pool for a missing 5h.
    func windows(in snapshot: QuotaSnapshot?) -> [QuotaWindow] {
        guard let snapshot, snapshot.provider == agent.rawValue else { return [] }
        if self == .workbuddy { return Array(snapshot.windows.prefix(1)) }
        let matching = snapshot.windows.filter { window in
            if agent != .antigravity { return true }
            return window.baseName.caseInsensitiveCompare(name) == .orderedSame
        }
        let periods = [300, 10080, 1440]
        let standard = periods.compactMap { period in
            matching.first { $0.windowMinutes == period && ($0.baseName.isEmpty || agent == .antigravity) }
                ?? matching.first { $0.windowMinutes == period }
        }
        let other = matching.filter { !periods.contains($0.windowMinutes ?? 0) }
        return Array((standard + other).prefix(2))
    }
}

enum QuotaTone {
    case normal, warning, critical, unknown

    init(_ remaining: Double?) {
        guard let remaining else { self = .unknown; return }
        self = remaining <= 10 ? .critical : remaining <= 25 ? .warning : .normal
    }
}

struct QuotaCard {
    struct Column {
        let period: String
        let percentage: String
        let clock: String
        let countdown: String
        let tone: QuotaTone
        var detailPercentage: String? = nil
    }

    let group: QuotaGroup
    let columns: [Column]
    let stale: Bool
    let status: String
    let explanation: String
    let language: AppLanguage

    init(group: QuotaGroup, snapshot: QuotaSnapshot?, language: AppLanguage,
         checking: Bool = false, failure: String? = nil, shortFailure: String? = nil, now: Date = Date()) {
        self.group = group
        self.language = language
        let windows = group.windows(in: snapshot)
        stale = !windows.isEmpty && (failure != nil || snapshot?.isStale == true)
        let loading = checking && snapshot == nil
        status = loading ? language.checkingShort : shortFailure ?? language.unavailableShort
        explanation = failure ?? (loading ? language.loadingDetail : language.checkMenuBar)
        columns = windows.map { window in
            if let balance = window.credits {
                let time = window.reset == nil ? "—" : window.countdown(in: language, now: now)
                return Column(period: "", percentage: balance.display(language), clock: time, countdown: time,
                              tone: QuotaTone(balance.percent ?? 100))
            }
            let period = window.windowMinutes.map(language.cadence) ??
                (window.baseName == group.name ? "—" : String(window.label(in: language).prefix(5)))
            return Column(period: period, percentage: window.percentage(in: language),
                          clock: window.countdown(in: language, compact: true, now: now),
                          countdown: window.countdown(in: language, now: now),
                          tone: QuotaTone(window.remaining),
                          detailPercentage: group.agent == .antigravity
                              ? window.percentage(in: language, precise: true) : nil)
        }
    }

    func accessibilityText(detail: Bool = false) -> String {
        var parts = [group.name]
        if stale { parts.append(language.staleStatus) }
        if columns.isEmpty { parts.append(explanation) }
        for column in columns {
            let amount = detail ? column.detailPercentage ?? column.percentage : column.percentage
            parts.append("\(column.period) \(language.remainingStatus) \(amount), \(column.countdown)")
        }
        return parts.joined(separator: ", ")
    }
}
