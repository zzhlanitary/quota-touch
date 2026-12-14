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

        func run(_ script: String, timeout: TimeInterval = 1, runner: RunningTask = RunningTask()) throws
            -> Result<QuotaSnapshot, ReadFailure> {
            let helper = dir.appendingPathComponent(UUID().uuidString)
            try ("#!/bin/sh\n" + script + "\n").write(to: helper, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
            return fetch(.codex, using: runner, helper: helper, timeout: timeout, grace: 0.15)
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
