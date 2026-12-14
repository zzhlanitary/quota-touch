import CoreFoundation
import Foundation

struct QuotaWindow {
    let label: String
    let remaining: Double?
    let reset: Date?
    var percentage: String {
        guard let value = remaining else { return "未知" }
        if value > 0 && value < 1 { return "<1%" }
        if value > 99 && value < 100 { return ">99%" }
        return "\(Int(value.rounded()))%"
    }
    var countdown: String {
        guard let reset else { return "重置时间未知" }
        let minutes = Int(ceil(reset.timeIntervalSinceNow / 60))
        if minutes <= 0 { return "待更新" }
        if minutes >= 1440 {
            let days = minutes / 1440
            let hours = (minutes % 1440) / 60
            return hours > 0 ? "\(days)天\(hours)时后重置" : "\(days)天后重置"
        }
        let hours = minutes / 60
        let rem = minutes % 60
        if hours > 0 { return rem > 0 ? "\(hours)时\(rem)分后重置" : "\(hours)时后重置" }
        return "\(rem)分后重置"
    }
}

struct QuotaSnapshot {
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

enum ErrorHint: String {
    case openApp = "请先打开并登录 Antigravity"
    case login = "未登录或登录已过期"
    case limited = "上游请求受限，请稍后重试"
    case timeout = "查询超时"
    case network = "网络连接失败，请检查网络或代理"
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
    func window(_ object: [String: Any], label: String) -> QuotaWindow {
        var remaining: Double?
        if let number = object["usedPercent"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite,
           number.doubleValue >= 0, number.doubleValue <= 100 {
            remaining = 100 - number.doubleValue
        }
        return QuotaWindow(label: safeLabel(label), remaining: remaining, reset: parseDate(object["resetsAt"]))
    }
    var windows: [QuotaWindow] = []
    func append(_ object: [String: Any], title: String) {
        var minutes: Int?
        if let number = object["windowMinutes"] as? NSNumber,
           CFGetTypeID(number) != CFBooleanGetTypeID(),
           number.doubleValue.isFinite, number.intValue > 0 {
            minutes = number.intValue
        }
        let cadence = minutes == 10080 ? "周" : minutes == 1440 ? "日" : minutes == 300 ? "5h" : minutes.map { "\($0)分钟" }
        var label = title.replacingOccurrences(of: "Gemini Models", with: "Gemini")
            .replacingOccurrences(of: "Claude and GPT", with: "Claude/GPT")
            .replacingOccurrences(of: "weekly", with: "周", options: .caseInsensitive)
            .replacingOccurrences(of: "5-hour", with: "5h", options: .caseInsensitive)
        if label == "Session" && cadence != nil { label = "" }
        if let cadence, !label.contains(cadence) { label += " " + cadence }
        label = label.trimmingCharacters(in: .whitespaces)
        let item = window(object, label: label.isEmpty ? "额度\(windows.count + 1)" : label)
        if let i = windows.firstIndex(where: { $0.label == item.label }) {
            if windows[i].remaining == nil { windows[i] = item }
        } else { windows.append(item) }
    }
    for key in ["primary", "secondary", "tertiary"] {
        guard let object = usage[key] as? [String: Any] else { continue }
        append(object, title: labels[key] as? String ?? (provider == "codex" ? "" : "额度\(windows.count + 1)"))
    }
    if let extra = usage["extraRateWindows"] as? [[String: Any]] {
        for entry in extra {
            guard let object = entry["window"] as? [String: Any] else { continue }
            append(object, title: entry["title"] as? String ?? entry["label"] as? String ?? "其他额度\(windows.count + 1)")
        }
    }
    guard !windows.isEmpty else { throw QuotaError.invalidResponse }
    return QuotaSnapshot(provider: provider, windows: windows,
                         measuredAt: parseDate(usage["updatedAt"]), receivedAt: now,
                         source: safeLabel(row["source"] as? String ?? "未知"))
}

