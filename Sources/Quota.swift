import CoreFoundation
import Foundation

// CodexBar 0.87.0 exposes WorkBuddy amounts in resetDescription or,
// without a primary meter, in the Credits section's Left and Total rows.
struct CreditBalance: Sendable {
    let left: Double
    let total: Double?
    var percent: Double? {
        guard let total, total > 0 else { return nil }
        return min(100, left / total * 100)
    }

    func display(_ lang: AppLanguage) -> String {
        func format(_ value: Double) -> String {
            value.formatted(.number.locale(Locale(identifier: "en_US_POSIX")).grouping(.never).precision(.fractionLength(0...2)))
        }
        let amount = format(left) + (total.map { " / " + format($0) } ?? "")
        return amount + (lang == .zh ? " 积分" : " credits")
    }

    static func parse(_ window: [String: Any], details: Any? = nil) -> Self? {
        func number(_ text: String?) -> Double? {
            guard let text, text.count <= 32,
                  text.range(of: #"^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]+)?$"#,
                             options: .regularExpression) != nil else { return nil }
            return Double(text.replacingOccurrences(of: ",", with: ""))
        }
        var left: Double?
        var total: Double?
        if let text = window["resetDescription"] as? String, text.hasSuffix(" credits left") {
            let parts = text.dropLast(" credits left".count).components(separatedBy: " / ")
            if parts.count <= 2 { left = number(parts.first) }
            if parts.count == 2 { total = number(parts.last) }
        }
        if left == nil, let sections = details as? [[String: Any]],
           let rows = sections.first(where: { $0["title"] as? String == "Credits" })?["rows"] as? [[String: Any]] {
            func field(_ label: String) -> Double? {
                number(rows.first { $0["label"] as? String == label }?["value"] as? String)
            }
            left = field("Left")
            total = field("Total")
        }
        guard let left else { return nil }
        return Self(left: left, total: total)
    }
}

struct QuotaWindow: Sendable {
    let baseName: String
    let windowMinutes: Int?
    let fallbackIndex: Int
    let isExtraFallback: Bool
    let remaining: Double?
    let reset: Date?
    let credits: CreditBalance?

    init(label: String, remaining: Double?, reset: Date?, credits: CreditBalance? = nil) {
        self.baseName = label
        self.windowMinutes = nil
        self.fallbackIndex = 1
        self.isExtraFallback = false
        self.remaining = remaining
        self.reset = reset
        self.credits = credits
    }

    init(baseName: String, windowMinutes: Int?, fallbackIndex: Int,
         isExtraFallback: Bool, remaining: Double?, reset: Date?) {
        self.baseName = baseName
        self.windowMinutes = windowMinutes
        self.fallbackIndex = fallbackIndex
        self.isExtraFallback = isExtraFallback
        self.credits = nil
        self.remaining = remaining
        self.reset = reset
    }

    var canonicalKey: String {
        if baseName.isEmpty && windowMinutes == nil {
            return "#\(isExtraFallback ? "extra" : "std")\(fallbackIndex)"
        }
        return "\(baseName)|\(windowMinutes.map(String.init) ?? "")"
    }

    func label(in lang: AppLanguage) -> String {
        if credits != nil {
            if baseName == "Rewards" { return lang == .zh ? "奖励" : "Rewards" }
            return lang == .zh ? "余额" : "Balance"
        }
        var text = baseName
        if let minutes = windowMinutes {
            let cadence = lang.cadence(minutes: minutes)
            if !text.contains(cadence) {
                text = text.isEmpty ? cadence : "\(text) \(cadence)"
            }
        }
        text = text.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? lang.fallbackQuotaLabel(index: fallbackIndex, extra: isExtraFallback) : text
    }

    var label: String { label(in: .zh) }

    func percentage(in lang: AppLanguage, precise: Bool = false) -> String {
        if let credits { return credits.display(lang) }
        guard let value = remaining else { return lang.unknownWord }
        if precise {
            if value > 0 && value < 0.1 { return "<0.1%" }
            if value > 99.9 && value < 100 { return ">99.9%" }
            return String(format: "%.1f%%", value)
        }
        if value > 0 && value < 1 { return "<1%" }
        if value > 99 && value < 100 { return ">99%" }
        return "\(Int(value.rounded()))%"
    }

    var percentage: String { percentage(in: .zh) }

    func countdown(in lang: AppLanguage, compact: Bool = false, now: Date = Date()) -> String {
        guard let reset else { return compact ? "—" : lang.resetUnknown }
        let minutes = Int(ceil(reset.timeIntervalSince(now) / 60))
        guard minutes > 0 else { return compact ? (lang == .zh ? "待更新" : "Due") : lang.dueReset }
        let days = minutes >= 1440
        let major = days ? minutes / 1440 : minutes / 60
        let minor = days ? minutes % 1440 / 60 : minutes % 60
        let units = days ? ("d", "h") : ("h", "m")
        if compact {
            return (major > 0 ? "\(major)\(units.0)" : "") + "\(minor)\(units.1)"
        }
        if lang == .zh {
            let first = major > 0 ? "\(major)" + (days ? "天" : "时") : ""
            let second = minor > 0 ? "\(minor)" + (days ? "时" : "分") : ""
            return first + second + "后重置"
        }
        let parts = [major > 0 ? "\(major)\(units.0)" : nil, minor > 0 ? "\(minor)\(units.1)" : nil]
        return "resets in " + parts.compactMap { $0 }.joined(separator: " ")
    }

    var countdown: String { countdown(in: .zh) }
}

struct QuotaSnapshot: Sendable {
    let provider: String
    let windows: [QuotaWindow]
    let measuredAt: Date?
    let receivedAt: Date
    let source: String
    var isStale: Bool {
        guard let date = measuredAt else { return true }
        return Date().timeIntervalSince(date) > 180 || date.timeIntervalSinceNow > 60 ||
            windows.contains { ($0.reset ?? .distantFuture) <= Date() }
    }
}

enum QuotaError: Error {
    case invalidResponse
    case providerFailed(String?)
    case ambiguousAccount
    case antigravityOffline(ErrorHint)
}

enum ErrorHint: Sendable, Equatable {
    case agyRequired
    case agyOffline
    case login
    case limited
    case timeout
    case network

    func message(in lang: AppLanguage) -> String {
        switch self {
        case .agyRequired:
            return lang == .zh ? "请安装或升级 agy 至 1.5.22 或更新版" : "Install or update agy to 1.5.22 or later"
        case .agyOffline:
            return lang == .zh ? "未获取实时额度，请在终端检查 agy usage" : "No live quota. Check agy usage in Terminal."
        case .login:
            return lang == .zh ? "未登录或登录已过期" : "Not signed in or session expired"
        case .limited:
            return lang == .zh ? "上游请求受限，请稍后重试" : "Provider rate limit reached; retry later"
        case .timeout:
            return lang == .zh ? "查询超时" : "Request timed out"
        case .network:
            return lang == .zh ? "网络连接失败，请检查网络或代理" : "Network error; check connection or proxy"
        }
    }

    var rawValue: String { message(in: .zh) }
}

func classifyErrorHint(_ raw: String?, isAntigravity: Bool = false) -> ErrorHint? {
    guard let raw, !raw.isEmpty else { return nil }
    let lower = raw.lowercased()
    if lower.contains("429") || lower.contains("rate limit") || lower.contains("too many requests") {
        return .limited
    }
    if isAntigravity {
        if lower.contains("antigravity cli not found") || lower.contains("update agy") { return .agyRequired }
        if lower.contains("signed out") { return .login }
    }
    if lower.contains("401") || lower.contains("403") || lower.contains("unauth") ||
       lower.contains("login") || lower.contains("sign in") || lower.contains("token") ||
       lower.contains("oauth") || lower.contains("credential") || lower.contains("expired") ||
       lower.contains("not logged") || lower.contains("cookie") || lower.contains("keychain") ||
       lower.contains("denied access") || lower.contains("permission denied") {
        return .login
    }
    if lower.contains("timeout") || lower.contains("timed out") {
        return .timeout
    }
    if lower.contains("network") || lower.contains("offline") || lower.contains("dns") ||
       lower.contains("connection") || lower.contains("could not connect") || lower.contains("proxy") ||
       lower.contains("unreachable") {
        return .network
    }
    return nil
}

func parseDate(_ value: Any?) -> Date? {
    guard let text = value as? String else { return nil }
    let formatter = ISO8601DateFormatter()
    if let date = formatter.date(from: text) { return date }
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.date(from: text)
}

func safeLabel(_ text: String) -> String {
    String(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(100))
}

func parseQuota(_ data: Data, provider: String, now: Date = Date()) throws -> QuotaSnapshot {
    let json = try JSONSerialization.jsonObject(with: data)
    let rows: [[String: Any]]
    if let list = json as? [[String: Any]] { rows = list }
    else if let row = json as? [String: Any] { rows = [row] }
    else { throw QuotaError.invalidResponse }
    let matches = rows.filter { $0["provider"] as? String == provider }
    guard !matches.isEmpty else { throw QuotaError.invalidResponse }
    guard matches.count == 1 else { throw QuotaError.ambiguousAccount }
    let row = matches[0]
    if let errObj = row["error"], !(errObj is NSNull) {
        let message = (errObj as? [String: Any])?["message"] as? String ?? (errObj as? String)
        throw QuotaError.providerFailed(message)
    }
    // CodexBar can exit successfully with only a conversation count and usedPercent=0.
    if provider == "antigravity", (row["source"] as? String)?.lowercased() == "offline" {
        let diagnostic = row["diagnostic"] as? String ?? ""
        let reason = diagnostic.components(separatedBy: "showing offline data. ").last
        throw QuotaError.antigravityOffline(classifyErrorHint(reason, isAntigravity: true) ?? .agyOffline)
    }
    guard let usage = row["usage"] as? [String: Any] else { throw QuotaError.providerFailed(nil) }
    let labels = row["rateWindowLabels"] as? [String: Any] ?? [:]

    var windows: [QuotaWindow] = []
    func append(_ object: [String: Any], title: String?, isExtra: Bool) {
        guard object["isSyntheticPlaceholder"] as? Bool != true else { return }
        if provider == "workbuddy" {
            if let balance = CreditBalance.parse(object, details: isExtra ? nil : usage["details"]) {
                windows.append(QuotaWindow(label: isExtra ? "Rewards" : "Credits", remaining: balance.percent,
                                           reset: parseDate(object["resetsAt"]), credits: balance))
            }
            return
        }
        var minutes: Int?
        if let number = object["windowMinutes"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(),
           number.doubleValue.isFinite, number.intValue > 0 {
            minutes = number.intValue
        }
        var base = safeLabel(title ?? object["title"] as? String ?? "")
            .replacingOccurrences(of: "Gemini Models", with: "Gemini")
            .replacingOccurrences(of: "Claude and GPT", with: "Claude/GPT")
        if base.range(of: "weekly", options: .caseInsensitive) != nil {
            if minutes == nil { minutes = 10080 }
            base = base.replacingOccurrences(of: "weekly", with: "", options: .caseInsensitive)
        }
        if base.range(of: "daily", options: .caseInsensitive) != nil {
            if minutes == nil { minutes = 1440 }
            base = base.replacingOccurrences(of: "daily", with: "", options: .caseInsensitive)
        }
        if base.range(of: "5-hour", options: .caseInsensitive) != nil {
            if minutes == nil { minutes = 300 }
            base = base.replacingOccurrences(of: "5-hour", with: "", options: .caseInsensitive)
        }
        base = base.trimmingCharacters(in: .whitespaces)
        if base == "Session" && minutes != nil { base = "" }

        var remaining: Double?
        if let number = object["usedPercent"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
           number.doubleValue >= 0, number.doubleValue <= 100 {
            remaining = 100 - number.doubleValue
        }
        let item = QuotaWindow(baseName: base,
                               windowMinutes: minutes,
                               fallbackIndex: windows.count + 1,
                               isExtraFallback: isExtra && base.isEmpty && minutes == nil,
                               remaining: remaining,
                               reset: parseDate(object["resetsAt"]))
        if let i = windows.firstIndex(where: { $0.canonicalKey == item.canonicalKey }) {
            if windows[i].remaining == nil { windows[i] = item }
        } else {
            windows.append(item)
        }
    }
    if provider == "workbuddy" {
        append(usage["primary"] as? [String: Any] ?? [:], title: nil, isExtra: false)
        guard !windows.isEmpty else { throw QuotaError.invalidResponse }
    }
    for key in ["primary", "secondary", "tertiary"] where provider != "workbuddy" {
        guard let object = usage[key] as? [String: Any] else { continue }
        append(object, title: labels[key] as? String, isExtra: false)
    }
    if let extra = usage["extraRateWindows"] as? [[String: Any]] {
        for entry in extra {
            guard let object = entry["window"] as? [String: Any] else { continue }
            if provider == "antigravity" && entry["id"] as? String == "antigravity-offline-conversations" { continue }
            if provider == "workbuddy" && entry["id"] as? String != "rewards" { continue }
            append(object, title: entry["title"] as? String ?? entry["label"] as? String, isExtra: true)
        }
    }
    guard !windows.isEmpty else { throw QuotaError.invalidResponse }
    return QuotaSnapshot(provider: provider, windows: windows,
                         measuredAt: parseDate(usage["updatedAt"]), receivedAt: now,
                         source: safeLabel(row["source"] as? String ?? ""))
}

