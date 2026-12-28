import Foundation

@main
struct RuntimeTests {
    static func main() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let owner = try InstanceLock(directory: dir)
        precondition(owner != nil)
        try withExtendedLifetime(owner) {
            let second = try InstanceLock(directory: dir)
            precondition(second == nil)
        }

        var state = PollingState()
        for pause in [PollingState.Pause.locked, .display, .inactiveSession] {
            state.set(pause, paused: true)
            state.set(.system, paused: true)
            state.set(.system, paused: false)
            precondition(!state.canPoll)
            state.set(pause, paused: false)
            precondition(state.canPoll)
        }
        print("PASS: exclusive instance and independent polling gates")

        func run(_ script: String, timeout: TimeInterval = 5, runner: RunningTask = RunningTask(),
                 agent: Agent = .codex, authorize: Bool = false) throws
            -> Result<QuotaSnapshot, ReadFailure> {
            let helper = dir.appendingPathComponent(UUID().uuidString)
            try ("#!/bin/sh\n" + script + "\n").write(to: helper, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
            return fetch(agent, using: runner, helper: helper, timeout: timeout, grace: 0.15, authorizeWeb: authorize)
        }
        let valid = #"echo '{"provider":"codex","usage":{"primary":{"usedPercent":20,"windowMinutes":300}}}'"#
        let started = Date()
        let result = try run(valid + "\n/bin/sleep 3 &\nexit 0").get()
        precondition(result.windows.first?.percentage == "80%")
        precondition(Date().timeIntervalSince(started) < 2.5, "Waited for inherited pipe")
        let noisy = try run("/usr/bin/yes noise | /usr/bin/head -c 150000 >&2\n" + valid).get()
        precondition(noisy.windows.first?.remaining == 80)
        let failed = try run(#"echo '{"provider":"codex","error":{"message":"429 oauth rate limit private@example.org"}}'; exit 1"#)
        guard case .failure(let error) = failed,
              error.message(in: .zh) == "上游请求受限，请稍后重试",
              error.message(in: .en) == "Provider rate limit reached; retry later",
              !error.retryAfterWake else { fatalError("Lost JSON error on nonzero exit") }
        let offline = try run("echo 'network offline' >&2\nexit 1")
        guard case .failure(let network) = offline, network.retryAfterWake else { fatalError("Missing network retry") }
        print("PASS: inherited pipes, large stderr, JSON errors and wake retries")

        func agyOffline(_ reason: String) throws -> ReadFailure {
            let script = """
            echo '[{"provider":"antigravity","source":"offline","diagnostic":"Live Antigravity usage is unavailable; showing offline data. \(reason)","usage":{"extraRateWindows":[{"id":"antigravity-offline-conversations","title":"Offline · 2 conversations","window":{"usedPercent":0}}]}}]'
            """
            guard case .failure(let error) = try run(script, agent: .antigravity) else {
                fatalError("Conversation counts must not connect a provider")
            }
            return error
        }
        let tls = try agyOffline("NSURLErrorDomain error -1200 private@example.org")
        precondition(tls.summary(in: .zh) == "仅离线数据" && !tls.message.contains("@"))
        let missing = try agyOffline("Antigravity CLI not found. Install agy v1.5.22 or later and sign in with agy.")
        let old = try agyOffline("Update agy to v1.5.22 or later to read Antigravity quota.")
        precondition(missing.message == old.message && !old.needsLogin && old.message.contains("1.5.22"))
        let signedOut = try agyOffline("Antigravity CLI is signed out. Run agy in a terminal to sign in.")
        precondition(signedOut.needsLogin && signedOut.message(for: .antigravity, in: .zh).contains("agy login"))
        let unrelated = #"echo '{"provider":"antigravity","source":"cli","usage":{"primary":{"usedPercent":0}}}'"#
        guard case .failure(.invalid) = try run(unrelated, agent: .antigravity) else {
            fatalError("Unrecognized windows must not connect Antigravity")
        }
        let live = """
        [ "$*" = "usage --provider antigravity --source cli --format json --no-credits" ] || exit 2
        echo '{"provider":"antigravity","source":"cli","rateWindowLabels":{"secondary":"Claude and GPT"},"usage":{"secondary":{"windowMinutes":10080,"usedPercent":100},"extraRateWindows":[{"id":"antigravity-offline-conversations","window":{"usedPercent":0}}]}}'
        """
        let partial = try run(live, agent: .antigravity).get()
        precondition(partial.source == "cli" && partial.windows.count == 1 && partial.windows[0].remaining == 0)
        let passive = live.replacingOccurrences(of: #""source":"cli""#, with: #""source":"statusline""#)
        guard case .failure(.providerFailed(.agyOffline)) = try run(passive, agent: .antigravity) else {
            fatalError("A saved status line must never pass as a live refresh")
        }
        // v0.87 can use a different primary cadence for each family.
        let mixed = """
        echo '{"provider":"antigravity","source":"cli","rateWindowLabels":{"primary":"Gemini Models","secondary":"Claude and GPT"},
        "usage":{"primary":{"windowMinutes":300,"usedPercent":36},"secondary":{"windowMinutes":10080,"usedPercent":9},
        "extraRateWindows":[{"title":"Gemini 5-hour","window":{"usedPercent":36}},
        {"title":"Gemini weekly","window":{"usedPercent":10}},{"title":"Claude/GPT 5-hour","window":{"usedPercent":0}},
        {"title":"Claude/GPT weekly","window":{"usedPercent":9}}]}}'
        """
        let reading = try run(mixed, agent: .antigravity).get()
        precondition(reading.windows.count == 4)
        precondition(QuotaGroup.gemini.windows(in: reading).map(\.percentage) == ["64%", "90%"])
        precondition(QuotaGroup.claudeGPT.windows(in: reading).map(\.percentage) == ["100%", "91%"])
        print("PASS: Antigravity offline data, CLI diagnostics, unknown windows and zero remaining")

        let web = """
        if [ "$1" = "cookie" ]; then
            [ "$*" = "cookie refresh --provider workbuddy --allow-keychain-prompt --format json" ] || exit 2
            echo '[{"provider":"workbuddy","status":"refreshed"}]'
            exit 0
        fi
        [ "$*" = "usage --provider workbuddy --source web --format json" ] || exit 3
        echo '{"provider":"workbuddy","usage":{"primary":{"resetDescription":"45 / 500 credits left"}}}'
        """
        let balance = try run(web, agent: .workbuddy, authorize: true).get()
        precondition(balance.windows[0].credits?.left == 45)
        let denied = """
        if [ "$1" = "cookie" ]; then
            echo '[{"status":"blocked","message":"Keychain access denied"}]'
            exit 1
        fi
        """ + "\n" + web
        guard case .failure(let failure) = try run(denied, agent: .workbuddy, authorize: true),
              failure.needsLogin else { fatalError("Denied authorization must not read usage") }
        let background = try run(denied, agent: .workbuddy).get()
        precondition(background.windows[0].remaining == 9)
        let claude = """
        [ "$*" = "usage --provider claude --source oauth --format json --no-credits" ] || exit 2
        echo '{"provider":"claude","usage":{"primary":{"windowMinutes":300,"usedPercent":78}}}'
        """
        let subscription = try run(claude, agent: .claude).get()
        precondition(subscription.windows[0].remaining == 22)
        guard case .failure(.invalid) = try run(#"echo '{"provider":"codex","usage":{"primary":{}}}'"#)
            else { fatalError("Empty reading cannot be connected") }
        print("PASS: provider sources, interactive vs background web access, denied consent and invalid readings")

        let hang = "trap '' TERM\nexec /bin/sleep 5"
        let before = Date()
        guard case .failure(.timeout) = try run(hang, timeout: 0.3) else { fatalError("Expected timeout") }
        precondition(Date().timeIntervalSince(before) < 2.5)
        let runner = RunningTask()
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) { runner.cancel() }
        let cancelStart = Date()
        guard case .failure = try run(hang, timeout: 4, runner: runner) else { fatalError("Expected cancellation") }
        precondition(Date().timeIntervalSince(cancelStart) < 2.5)
        print("PASS: timeout, escalation and cancellation")
    }
}
