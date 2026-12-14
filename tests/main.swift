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
    precondition(classifyErrorHint("language_server not running", isAntigravity: true)?.rawValue == "请先打开并登录 Antigravity")
    precondition(classifyErrorHint("HTTP 429 rate limit")?.rawValue == "上游请求受限，请稍后重试")
    precondition(classifyErrorHint("network connection offline")?.rawValue == "网络连接失败，请检查网络或代理")
    precondition(classifyErrorHint("secret@example.com opaque error") == nil)
    precondition(parseDate("2026-12-11T10:00:00.123Z") != nil)
    print("PASS: quota parsing, missing values, boundaries, model labels, timestamps, countdowns, error hints and account ambiguity")
}

try quotaSelfTest()
