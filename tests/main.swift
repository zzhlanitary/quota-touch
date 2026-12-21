import Foundation


func quotaSelfTest() throws {
    func sample(_ usage: String, _ extra: String = "") -> Data {
        Data("{\"provider\":\"codex\",\"usage\":{\(usage)}\(extra)}".utf8)
    }
    let weekly = try parseQuota(sample("\"primary\":null,\"secondary\":{\"usedPercent\":28,\"windowMinutes\":10080}"), provider: "codex")
    precondition(weekly.windows.count == 1 && weekly.windows[0].remaining == 72 && weekly.windows[0].label == "周")
    precondition(weekly.isStale, "Missing measurement timestamp must be marked stale")
    for value in ["null", "true", "-1", "101", "\"28\""] {
        let result = try parseQuota(sample("\"primary\":{\"usedPercent\":\(value)}"), provider: "codex")
        precondition(result.windows[0].remaining == nil)
    }
    for (used, remaining) in [(0, 100.0), (100, 0.0)] {
        let result = try parseQuota(sample("\"primary\":{\"usedPercent\":\(used)}"), provider: "codex")
        precondition(result.windows[0].remaining == remaining)
    }
    let agy = Data("{\"provider\":\"antigravity\",\"rateWindowLabels\":{\"primary\":\"Gemini Models\"},\"usage\":{\"primary\":{\"usedPercent\":88.412783},\"extraRateWindows\":[{\"label\":\"Extra\",\"window\":{\"usedPercent\":50}}]}}".utf8)
    let parsed = try parseQuota(agy, provider: "antigravity")
    precondition(parsed.windows.count == 2 && parsed.windows[0].label == "Gemini")
    precondition(parsed.windows[0].percentage == "12%")
    let both = Data("""
    [{"provider":"antigravity","rateWindowLabels":{"primary":"Gemini Models","secondary":"Claude and GPT"},
    "usage":{"primary":{"windowMinutes":300,"usedPercent":3.01},"secondary":{"windowMinutes":300,"usedPercent":0},
    "extraRateWindows":[
       {"title":"Gemini 5-hour","window":{"windowMinutes":300,"usedPercent":3.01}},
       {"title":"Gemini weekly","window":{"windowMinutes":10080,"usedPercent":0.19}},
       {"title":"Claude/GPT 5-hour","window":{"windowMinutes":300,"usedPercent":0}},
       {"title":"Claude/GPT weekly","window":{"windowMinutes":10080,"usedPercent":99.9}}
    ]}}]
    """.utf8)
    let grouped = try parseQuota(both, provider: "antigravity")
    precondition(grouped.windows.map(\.label) == ["Gemini 5h", "Claude/GPT 5h", "Gemini 周", "Claude/GPT 周"])
    precondition(grouped.windows.map(\.percentage) == ["97%", "100%", ">99%", "<1%"])
    for invalid in ["[]", "{}", "{\"provider\":\"codex\",\"error\":{\"message\":\"failed\"}}", "[{\"provider\":\"codex\"},{\"provider\":\"codex\"}]"] {
        do { _ = try parseQuota(Data(invalid.utf8), provider: "codex"); preconditionFailure("Accepted invalid response") }
        catch { }
    }
    let boolMinutes = try parseQuota(sample("\"primary\":{\"usedPercent\":10,\"windowMinutes\":true}"), provider: "codex")
    precondition(boolMinutes.windows[0].label == "额度1", "Boolean windowMinutes must be ignored")
    let daily = try parseQuota(sample("\"primary\":{\"usedPercent\":20,\"windowMinutes\":1440}"), provider: "codex")
    precondition(daily.windows[0].label == "日")
    let exactTwoHours = QuotaWindow(label: "5h", remaining: 50, reset: Date().addingTimeInterval(7190))
    precondition(exactTwoHours.countdown == "2时后重置", "Got: \(exactTwoHours.countdown)")
    let exactOneDay = QuotaWindow(label: "周", remaining: 50, reset: Date().addingTimeInterval(86390))
    precondition(exactOneDay.countdown == "1天后重置", "Got: \(exactOneDay.countdown)")
    do {
        _ = try parseQuota(Data("{\"provider\":\"codex\",\"error\":{\"message\":\"401 Unauthorized token expired\"}}".utf8), provider: "codex")
        preconditionFailure("Expected providerFailed")
    } catch QuotaError.providerFailed(let msg) {
        precondition(classifyErrorHint(msg)?.rawValue == "未登录或登录已过期")
    }
    do {
        _ = try parseQuota(Data("[{\"provider\":\"codex\"},{\"provider\":\"codex\"}]".utf8), provider: "codex")
        preconditionFailure("Expected ambiguousAccount")
    } catch QuotaError.ambiguousAccount { }
    let noCLI = classifyErrorHint("Antigravity CLI not found. Install agy v1.5.22 or later and sign in with agy.",
                                  isAntigravity: true)
    precondition(noCLI?.message(in: .zh) == "请安装或升级 agy 至 1.5.22 或更新版")
    precondition(noCLI?.message(in: .en) == "Install or update agy to 1.5.22 or later")
    precondition(classifyErrorHint("HTTP 429 rate limit")?.rawValue == "上游请求受限，请稍后重试")
    precondition(classifyErrorHint("HTTP 429 rate limit")?.message(in: .en) == "Provider rate limit reached; retry later")
    precondition(classifyErrorHint("network connection offline")?.rawValue == "网络连接失败，请检查网络或代理")
    precondition(classifyErrorHint("secret@example.com opaque error") == nil)
    precondition(parseDate("2026-12-11T10:00:00.123Z") != nil)

    // Bilingual localization checks (independent of host OS locale)
    precondition(AppLanguage.systemDefault(preferred: ["zh-Hans-CN", "en-US"]) == .zh)
    precondition(AppLanguage.systemDefault(preferred: ["en-US", "zh-Hans-CN"]) == .en)
    precondition(AppLanguage.systemDefault(preferred: ["ja-JP"]) == .en)
    precondition(AppLanguage.resolve(.en, preferred: ["zh-Hans-CN"]) == .en)
    precondition(AppLanguage.resolve(.zh, preferred: ["en-US"]) == .zh)
    precondition(weekly.windows[0].label(in: .en) == "Wk")
    precondition(daily.windows[0].label(in: .en) == "Day")
    precondition(boolMinutes.windows[0].label(in: .en) == "Quota 1")
    precondition(grouped.windows.map { $0.label(in: .en) } == ["Gemini 5h", "Claude/GPT 5h", "Gemini Wk", "Claude/GPT Wk"])
    precondition(exactTwoHours.countdown(in: .en) == "resets in 2h", "Got: \(exactTwoHours.countdown(in: .en))")
    precondition(exactOneDay.countdown(in: .en) == "resets in 1d", "Got: \(exactOneDay.countdown(in: .en))")
    let twoUnnamed = try parseQuota(sample("\"primary\":{\"usedPercent\":10},\"secondary\":{\"usedPercent\":20}"), provider: "codex")
    precondition(twoUnnamed.windows.count == 2)
    precondition(twoUnnamed.windows.map { $0.label(in: .en) } == ["Quota 1", "Quota 2"])
    print("PASS: quota parsing, missing values, boundaries, model labels, bilingual formatting, timestamps, countdowns, error hints and account ambiguity")
}

try quotaSelfTest()

func dualRowTest() throws {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    for (seconds, compact, full) in [(1, "1m", "1分后重置"), (2520, "42m", "42分后重置"),
                                     (7200, "2h0m", "2时后重置"), (9000, "2h30m", "2时30分后重置"),
                                     (597600, "6d22h", "6天22时后重置"), (0, "待更新", "待更新")] {
        let window = QuotaWindow(label: "test", remaining: 100, reset: now.addingTimeInterval(Double(seconds)))
        precondition(window.countdown(in: .zh, compact: true, now: now) == compact)
        precondition(window.countdown(in: .zh, now: now) == full)
    }
    let data = Data("""
    {"provider":"antigravity","rateWindowLabels":{"primary":"Claude and GPT","secondary":"Gemini Models"},
     "usage":{"primary":{"windowMinutes":300,"usedPercent":0},"secondary":{"windowMinutes":300,"usedPercent":92},
     "extraRateWindows":[{"title":"Other weekly","window":{"usedPercent":100}},
                         {"title":"Claude/GPT weekly","window":{"usedPercent":68}},
                         {"title":"Gemini weekly","window":{"usedPercent":32}}]}}
    """.utf8)
    let agy = try parseQuota(data, provider: "antigravity")
    let gemini = QuotaCard(group: .gemini, snapshot: agy, language: .zh)
    let claude = QuotaCard(group: .claudeGPT, snapshot: agy, language: .en)
    precondition(gemini.stale && gemini.columns.map(\.tone) == [.critical, .normal])
    precondition(gemini.columns.map(\.percentage) == ["8%", "68%"])
    precondition(claude.columns.map(\.percentage) == ["100%", "32%"])
    precondition(claude.columns.map(\.period) == ["5h", "Wk"])
    precondition(claude.columns.allSatisfy { $0.clock == "—" && $0.countdown == "Reset unknown" })
    let weekly = try parseQuota(Data("""
    {"provider":"codex","usage":{"secondary":{"windowMinutes":10080,"usedPercent":2}}}
    """.utf8), provider: "codex")
    let codex = QuotaCard(group: .codex, snapshot: weekly, language: .zh)
    precondition(codex.columns.map(\.period) == ["周"] && codex.columns[0].percentage == "98%")
    precondition(QuotaGroup.gemini.windows(in: weekly).isEmpty)
    precondition(QuotaTone(nil) == .unknown && QuotaTone(10) == .critical && QuotaTone(10.1) == .warning)
    precondition(QuotaTone(25) == .warning && QuotaTone(25.1) == .normal)
    print("PASS: dual-row pairing, weekly-only layout, warning thresholds and reset formats")
}

try dualRowTest()

func multiServiceTests() throws {
    let key = "QuotaTouchTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: key)!
    defer { defaults.removePersistentDomain(forName: key) }
    let clean = ServiceSettings.load(legacy: false, from: defaults)
    precondition(clean.enabled.isEmpty && clean.visible.isEmpty)
    precondition(ServiceSettings.load(legacy: true, from: defaults) == clean)
    defaults.removeObject(forKey: ServiceSettings.key)
    var settings = ServiceSettings.load(legacy: true, from: defaults)
    precondition(settings.agents == [.codex, .antigravity] && settings.visible == [.codex, .gemini, .claudeGPT])
    settings.assign(.workbuddy, to: 1)
    precondition(settings.visible[1] == .gemini)
    settings.set(.codex, enabled: false)
    settings.set(.workbuddy, enabled: true)
    settings.set(.claude, enabled: true)
    precondition(settings.available.count == 4 && settings.visible.count == 3)
    settings.assign(.claudeGPT, to: 0)
    precondition(settings.visible == [.claudeGPT, .gemini, .workbuddy])
    settings.assign(.workbuddy, to: 1)
    settings.assign(.claude, to: 2)
    precondition(settings.visible == [.claudeGPT, .workbuddy, .claude])
    settings.assign(nil, to: 0)
    settings.assign(.workbuddy, to: 0)
    precondition(settings.slots == [.workbuddy, nil, .claude] && settings.enabled.contains(.antigravity))
    settings.save(to: defaults)
    LanguagePreference.en.save(to: defaults)
    precondition(ServiceSettings.load(legacy: false, from: defaults) == settings && LanguagePreference.load(from: defaults) == .en)
    defaults.set(Data("invalid".utf8), forKey: ServiceSettings.key)
    precondition(ServiceSettings.load(legacy: true, from: defaults).enabled.isEmpty)
    let claude = try parseQuota(Data("""
    {"provider":"claude","rateWindowLabels":{"primary":"Session","secondary":"Weekly"},"usage":{
      "primary":{"windowMinutes":300,"usedPercent":0,"isSyntheticPlaceholder":true},
      "secondary":{"windowMinutes":10080,"usedPercent":36}}}
    """.utf8), provider: "claude")
    precondition(QuotaGroup.claude.windows(in: claude).map(\.percentage) == ["64%"])
    precondition(QuotaGroup.claudeGPT.windows(in: claude).isEmpty)
    precondition(QuotaGroup.claude.windows(in: claude).first?.label == "周")
    let now = Date()
    let reset = ISO8601DateFormatter().string(from: now.addingTimeInterval(18*86400))
    func work(_ desc: String) throws -> QuotaSnapshot {
        try parseQuota(Data("""
        {"provider":"workbuddy","usage":{"primary":{"usedPercent":10,"resetDescription":"\(desc)","resetsAt":"\(reset)"},
        "extraRateWindows":[{"id":"rewards","title":"Rewards","window":{"resetDescription":"10 / 100 credits left"}}]}}
        """.utf8), provider: "workbuddy")
    }
    let workbuddy = try work("450 / 500 credits left")
    precondition(workbuddy.windows.count == 2 && workbuddy.windows[0].percentage == "450 / 500 积分")
    let card = QuotaCard(group: .workbuddy, snapshot: workbuddy, language: .zh, now: now)
    precondition(card.columns.count == 1 && card.columns[0].clock == "18天后重置")
    for (label, tone) in [("2,000.5 / 2,500", QuotaTone.normal), ("50 / 500", .critical),
                          ("125 / 500", .warning), ("600 / 500", .normal), ("2", .normal)] {
        let sample = try work(label + " credits left")
        let column = QuotaCard(group: .workbuddy, snapshot: sample, language: .en).columns[0]
        precondition(column.tone == tone && column.percentage == label.replacingOccurrences(of: ",", with: "") + " credits")
    }
    for total in ["", #",{"label":"Total","value":"0"}"#] {
        let snapshot = try parseQuota(Data("""
        {"provider":"workbuddy","usage":{"details":[{"title":"Credits","rows":[{"label":"Left","value":"0"}\(total)]}]}}
        """.utf8), provider: "workbuddy")
        let column = QuotaCard(group: .workbuddy, snapshot: snapshot, language: .zh).columns[0]
        precondition(column.tone == .normal && column.clock == "—" && snapshot.windows[0].remaining == nil)
    }
    do { _ = try work("0%"); preconditionFailure("A percentage is not a credit balance") }
    catch QuotaError.invalidResponse {}
    print("PASS: clean install, migration, slot persistence, independent Claude quotas and WorkBuddy credits")
}
try multiServiceTests()
