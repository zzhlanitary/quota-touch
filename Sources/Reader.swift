import os
import Foundation

enum ReadFailure: Error {
    case missing
    case timeout
    case ambiguousAccount
    case providerFailed(ErrorHint?)
    case invalid
    case unavailable(ErrorHint?)

    var needsLogin: Bool {
        switch self {
        case .providerFailed(.login), .unavailable(.login): return true
        default: return false
        }
    }

    func summary(in lang: AppLanguage) -> String {
        if needsLogin { return lang == .zh ? "请重新连接" : "Reconnect" }
        switch self {
        case .providerFailed(.agyRequired), .unavailable(.agyRequired): return lang == .zh ? "检查 agy" : "Check agy"
        case .providerFailed(.agyOffline), .unavailable(.agyOffline): return lang == .zh ? "仅离线数据" : "Offline"
        case .timeout, .providerFailed(.timeout), .unavailable(.timeout): return lang == .zh ? "查询超时" : "Timed out"
        case .providerFailed(.limited), .unavailable(.limited): return lang == .zh ? "请求受限" : "Rate limited"
        case .providerFailed(.network), .unavailable(.network): return lang == .zh ? "网络异常" : "Network error"
        case .ambiguousAccount: return lang == .zh ? "多个账户" : "Multiple accounts"
        case .invalid: return lang == .zh ? "无有效额度" : "No quota data"
        default: return lang == .zh ? "查询失败" : "Check failed"
        }
    }

    func message(for agent: Agent, in lang: AppLanguage) -> String {
        needsLogin ? agent.signIn(lang) : message(in: lang)
    }

    var retryAfterWake: Bool {
        switch self {
        case .timeout: return true
        case .providerFailed(let hint), .unavailable(let hint):
            return hint == nil || hint == .network || hint == .timeout
        default: return false
        }
    }

    func message(in lang: AppLanguage) -> String {
        switch self {
        case .missing:
            return lang == .zh ? "找不到 CodexBarCLI，请重新构建" : "CodexBarCLI not found; rebuild the app"
        case .timeout:
            return lang == .zh ? "查询超时" : "Request timed out"
        case .ambiguousAccount:
            return lang == .zh ? "检测到多个账户，无法确定归属" : "Multiple accounts found for provider"
        case .providerFailed(let hint):
            return hint?.message(in: lang) ?? (lang == .zh ? "上游查询失败，请检查登录和网络" : "Provider check failed; verify login and network")
        case .invalid:
            return lang == .zh ? "响应格式无法识别" : "Unrecognized response format"
        case .unavailable(let hint):
            return hint?.message(in: lang) ?? (lang == .zh ? "读取失败，请检查登录和网络" : "Check failed; verify login and network")
        }
    }

    var message: String { message(in: .zh) }
}

// The worker owns Process and both pipes. Other threads can only request cancellation.
final class RunningTask: Sendable {
    private let cancelled = OSAllocatedUnfairLock(initialState: false)
    func cancel() { cancelled.withLock { $0 = true } }
    var isCancelled: Bool { cancelled.withLock { $0 } }
}

private struct Output {
    let pipe = Pipe()
    let limit: Int
    private(set) var data = Data()
    private(set) var overflow = false
    var fd: Int32 { pipe.fileHandleForReading.fileDescriptor }

    func makeNonblocking() -> Bool {
        let flags = fcntl(fd, F_GETFL)
        return flags >= 0 && fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0
    }

    // Always drain, including bytes beyond the capture limit.
    mutating func drain() -> Bool {
        var buffer = [UInt8](repeating: 0, count: 16384)
        let count = read(fd, &buffer, buffer.count)
        if count < 0 && errno == EINTR { return true }
        guard count > 0 else { return false }
        let take = min(limit - data.count, count)
        data.append(contentsOf: buffer.prefix(take))
        if take < count { overflow = true }
        return true
    }
}

func fetch(_ agent: Agent, using runner: RunningTask,
           helper: URL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/CodexBarCLI"),
           timeout: TimeInterval = 40, grace: TimeInterval = 2,
           authorizeWeb: Bool = false) -> Result<QuotaSnapshot, ReadFailure> {
    // Only a user-confirmed action may request the Chrome Keychain prompt.
    // Cookie import alone is never treated as a successful usage reading.
    if authorizeWeb && agent == .workbuddy {
        let args = ["cookie", "refresh", "--provider", "workbuddy", "--allow-keychain-prompt", "--format", "json"]
        let result = runHelper(helper, args, runner, timeout, grace)
        switch result {
        case .failure(let failure): return .failure(failure)
        case .success(let (success, output, _)):
            guard success else {
                let results = try? JSONSerialization.jsonObject(with: output) as? [[String: Any]]
                let message = results?.first?["message"] as? String
                return .failure(.providerFailed(classifyErrorHint(message) ?? .login))
            }
        }
    }
    var args = ["usage", "--provider", agent.rawValue, "--source", agent.source, "--format", "json"]
    if agent != .workbuddy { args.append("--no-credits") }
    let output = runHelper(helper, args, runner, timeout, grace)
    switch output {
    case .failure(let failure): return .failure(failure)
    case .success(let (success, out, err)):
        return decodeReading(agent, success, out, err)
    }
}

private func runHelper(_ helper: URL, _ arguments: [String], _ runner: RunningTask,
                       _ timeout: TimeInterval, _ grace: TimeInterval) -> Result<(Bool, Data, Data), ReadFailure> {
    guard !runner.isCancelled else { return .failure(.unavailable(nil)) }
    let task = Process()
    task.executableURL = helper
    task.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    task.arguments = arguments
    task.standardInput = FileHandle.nullDevice
    var out = Output(limit: 2 * 1024 * 1024)
    var err = Output(limit: 4096)
    guard out.makeNonblocking(), err.makeNonblocking() else { return .failure(.unavailable(nil)) }
    task.standardOutput = out.pipe
    task.standardError = err.pipe
    do { try task.run() } catch { return .failure(.missing) }

    let deadline = DispatchTime.now() + timeout
    var stopping: DispatchTime?
    var killed = false
    var descriptors = [pollfd(fd: out.fd, events: Int16(POLLIN), revents: 0),
                       pollfd(fd: err.fd, events: Int16(POLLIN), revents: 0)]
    while task.isRunning {
        let now = DispatchTime.now()
        if stopping == nil && (runner.isCancelled || now >= deadline) {
            guard task.isRunning else { break }
            stopping = now
            task.terminate()
        }
        if let start = stopping, !killed, now >= start + (runner.isCancelled ? 0.1 : grace), task.isRunning {
            kill(task.processIdentifier, SIGKILL)
            killed = true
        }
        if poll(&descriptors, 2, 50) > 0 {
            if descriptors[0].revents != 0 && !out.drain() { descriptors[0].fd = -1 }
            if descriptors[1].revents != 0 && !err.drain() { descriptors[1].fd = -1 }
        }
    }
    // Children can inherit the helper's pipe writers. Once the helper has exited,
    // read only pending bytes, never wait for descendants to close their copies.
    while !out.overflow && out.drain() {}
    while !err.overflow && err.drain() {}
    let success = task.terminationStatus == 0
    if !success && stopping != nil { return .failure(.timeout) }
    if out.overflow { return .failure(.invalid) }

    return .success((success, out.data, err.data))
}

private func decodeReading(_ agent: Agent, _ success: Bool, _ out: Data, _ err: Data) -> Result<QuotaSnapshot, ReadFailure> {
    let agy = agent == .antigravity
    let stderrHint = classifyErrorHint(String(decoding: err, as: UTF8.self), isAntigravity: agy)
    // A nonzero exit can still carry the authoritative JSON error on stdout.
    do {
        let snapshot = try parseQuota(out, provider: agent.rawValue)
        guard success else { return .failure(.unavailable(stderrHint)) }
        if agy && snapshot.source != "cli" { return .failure(.providerFailed(.agyOffline)) }
        // A new or unrelated pool must not mark both Antigravity cards connected.
        let windows = agy ? QuotaGroup.gemini.windows(in: snapshot) + QuotaGroup.claudeGPT.windows(in: snapshot)
                          : snapshot.windows
        guard windows.contains(where: { $0.remaining != nil || $0.credits != nil }) else {
            return .failure(.invalid)
        }
        return .success(snapshot)
    } catch QuotaError.antigravityOffline(let hint) {
        return .failure(.providerFailed(hint))
    } catch QuotaError.ambiguousAccount {
        return .failure(.ambiguousAccount)
    } catch QuotaError.providerFailed(let msg) {
        return .failure(.providerFailed(classifyErrorHint(msg, isAntigravity: agy) ?? stderrHint))
    } catch {
        return success && stderrHint == nil ? .failure(.invalid) : .failure(.unavailable(stderrHint))
    }
}
