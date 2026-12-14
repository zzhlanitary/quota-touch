import os
import Foundation

enum Agent: String, CaseIterable {
    case codex, antigravity
    var name: String { self == .codex ? "Codex" : "AGY" }
    var source: String { self == .codex ? "oauth" : "auto" }
}

enum ReadFailure: Error {
    case missing
    case timeout
    case ambiguousAccount
    case providerFailed(ErrorHint?)
    case invalid
    case unavailable(ErrorHint?)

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
           timeout: TimeInterval = 40, grace: TimeInterval = 2) -> Result<QuotaSnapshot, ReadFailure> {
    guard !runner.isCancelled else { return .failure(.unavailable(nil)) }
    let task = Process()
    task.executableURL = helper
    task.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    task.arguments = ["usage", "--provider", agent.rawValue, "--source", agent.source,
                      "--format", "json", "--no-credits"]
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

    let agy = agent == .antigravity
    let stderrHint = classifyErrorHint(String(decoding: err.data, as: UTF8.self), isAntigravity: agy)
    // A nonzero exit can still carry the authoritative JSON error on stdout.
    do {
        let snapshot = try parseQuota(out.data, provider: agent.rawValue)
        return success ? .success(snapshot) : .failure(.unavailable(stderrHint))
    } catch QuotaError.ambiguousAccount {
        return .failure(.ambiguousAccount)
    } catch QuotaError.providerFailed(let msg) {
        return .failure(.providerFailed(classifyErrorHint(msg, isAntigravity: agy) ?? stderrHint))
    } catch {
        return success && stderrHint == nil ? .failure(.invalid) : .failure(.unavailable(stderrHint))
    }
}
