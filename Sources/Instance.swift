import Foundation
import Darwin

// open(O_EXLOCK) takes an exclusive flock atomically. Keep the descriptor for
// the lifetime of the app. Unlinking this file could let two owners coexist.
final class InstanceLock {
    private let fd: Int32

    init?(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let path = directory.appendingPathComponent("instance.lock").path
        let descriptor = open(path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK, 0o600)
        if descriptor < 0 {
            let code = errno
            if code == EWOULDBLOCK { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
        fd = descriptor
    }

    deinit { close(fd) }
}

struct PollingState {
    enum Pause { case system, display, locked, inactiveSession }
    private(set) var pauses: Set<Pause> = []
    var canPoll: Bool { pauses.isEmpty }

    mutating func set(_ reason: Pause, paused: Bool) {
        if paused { pauses.insert(reason) }
        else { pauses.remove(reason) }
    }
}
