import CoreFoundation
import Foundation

struct QuotaWindow: Sendable {
    let baseName: String
    let windowMinutes: Int?
    let fallbackIndex: Int
    let isExtraFallback: Bool
    let remaining: Double?
    let reset: Date?

    init(label: String, remaining: Double?, reset: Date?) {
        self.baseName = label
        self.windowMinutes = nil
        self.fallbackIndex = 1
        self.isExtraFallback = false
        self.remaining = remaining
        self.reset = reset
    }

    init(baseName: String, windowMinutes: Int?, fallbackIndex: Int,
         isExtraFallback: Bool, remaining: Double?, reset: Date?) {
        self.baseName = baseName
        self.windowMinutes = windowMinutes
        self.fallbackIndex = fallbackIndex
        self.isExtraFallback = isExtraFallback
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

    func percentage(in lang: AppLanguage) -> String {
        guard let value = remaining else { return lang.unknownWord }
        if value > 0 && value < 1 { return "<1%" }
        if value > 99 && value < 100 { return ">99%" }
        return "\(Int(value.rounded()))%"
    }

    var percentage: String { percentage(in: .zh) }

    func countdown(in lang: AppLanguage) -> String {
        guard let reset else { return lang.resetUnknown }
        let minutes = Int(ceil(reset.timeIntervalSinceNow / 60))
        if minutes <= 0 { return lang.dueReset }
        if minutes >= 1440 {
            let days = minutes / 1440
            let hours = (minutes % 1440) / 60
            if lang == .zh {
                return hours > 0 ? "\(days)天\(hours)时后重置" : "\(days)天后重置"
            }
            return hours > 0 ? "resets in \(days)d \(hours)h" : "resets in \(days)d"
        }
        let hours = minutes / 60
        let rem = minutes % 60
        if lang == .zh {
            if hours > 0 { return rem > 0 ? "\(hours)时\(rem)分后重置" : "\(hours)时后重置" }
            return "\(rem)分后重置"
        }
        if hours > 0 { return rem > 0 ? "resets in \(hours)h \(rem)m" : "resets in \(hours)h" }
        return "resets in \(rem)m"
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
}

enum ErrorHint: Sendable, Equatable {
    case openApp
    case login
    case limited
    case timeout
    case network

    func message(in lang: AppLanguage) -> String {
        switch self {
        case .openApp:
            return lang == .zh ? "请先打开并登录 Antigravity" : "Open and sign in to Antigravity"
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
    if isAntigravity && (lower.contains("language_server") || lower.contains("not running") ||
                         (lower.contains("antigravity") && (lower.contains("open") || lower.contains("launch") ||
                          lower.contains("connect") || lower.contains("process")))) {
        return .openApp
    }
    if lower.contains("401") || lower.contains("403") || lower.contains("unauth") ||
       lower.contains("login") || lower.contains("sign in") || lower.contains("token") ||
       lower.contains("oauth") || lower.contains("credential") || lower.contains("expired") ||
       lower.contains("not logged") {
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
    guard let usage = row["usage"] as? [String: Any] else { throw QuotaError.providerFailed(nil) }
    let labels = row["rateWindowLabels"] as? [String: Any] ?? [:]

    var windows: [QuotaWindow] = []
    func append(_ object: [String: Any], title: String?, isExtra: Bool) {
        var minutes: Int?
        if let number = object["windowMinutes"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(),
           number.doubleValue.isFinite, number.intValue > 0 {
            minutes = number.intValue
        }
        var base = safeLabel(title ?? "")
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
    for key in ["primary", "secondary", "tertiary"] {
        guard let object = usage[key] as? [String: Any] else { continue }
        append(object, title: labels[key] as? String, isExtra: false)
    }
    if let extra = usage["extraRateWindows"] as? [[String: Any]] {
        for entry in extra {
            guard let object = entry["window"] as? [String: Any] else { continue }
            append(object, title: entry["title"] as? String ?? entry["label"] as? String, isExtra: true)
        }
    }
    guard !windows.isEmpty else { throw QuotaError.invalidResponse }
    return QuotaSnapshot(provider: provider, windows: windows,
                         measuredAt: parseDate(usage["updatedAt"]), receivedAt: now,
                         source: safeLabel(row["source"] as? String ?? ""))
}

