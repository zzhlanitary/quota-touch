import AppKit

// Acquire ownership before creating the status item, registering with the
// Control Strip or launching a helper. --check observes the same lock.
// Share the lock with Agent Touch Bar so old and new builds cannot run together.
let startupLang = AppLanguage.resolve(cliLanguageOverride ?? LanguagePreference.load())
let lockDirectory = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/AgentTouchBar", isDirectory: true)
// Older versions leave an empty lock file. Check before creating it.
let legacy = FileManager.default.fileExists(atPath: lockDirectory.appendingPathComponent("instance.lock").path)
do {
    guard let owner = try InstanceLock(directory: lockDirectory) else {
        if diagnostic {
            print(startupLang.quitBeforeCheck)
            exit(1)
        }
        DistributedNotificationCenter.default().postNotificationName(
            showNotification, object: nil, userInfo: nil, deliverImmediately: true)
        exit(0)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let controller = Controller(settings: ServiceSettings.load(legacy: legacy))
    app.delegate = controller
    withExtendedLifetime((owner, controller)) { app.run() }
} catch {
    NSLog("%@", startupLang.lockFailedLog)
    exit(1)
}
