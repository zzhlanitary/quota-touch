import Foundation

enum Agent: String, CaseIterable, Codable, Sendable {
    case codex, antigravity, claude, workbuddy

    var name: String {
        switch self {
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .claude: return "Claude Code"
        case .workbuddy: return "WorkBuddy"
        }
    }

    var source: String {
        switch self {
        case .codex, .claude: return "oauth"
        // Auto can fall back to an old CLI status-line snapshot. Always run agy usage.
        case .antigravity: return "cli"
        case .workbuddy: return "web"
        }
    }

    func signIn(_ lang: AppLanguage) -> String {
        switch self {
        case .codex: return lang == .zh ? "请先登录 Codex，再重试" : "Sign in to Codex and retry"
        case .antigravity: return lang == .zh ? "请在终端运行 agy login 登录，再重试" : "Run agy login in Terminal, then retry"
        case .claude: return lang == .zh ? "请运行 claude auth login，再重试" : "Run claude auth login and retry"
        case .workbuddy: return lang == .zh ? "请在 Chrome 登录 www.workbuddy.cn，再重新连接" :
            "Sign in to www.workbuddy.cn in Chrome and reconnect"
        }
    }

    func consent(_ lang: AppLanguage) -> String {
        switch self {
        case .codex:
            return lang == .zh ? "使用本机 Codex 登录状态，通过 OAuth 查询额度，可能刷新令牌。" :
                "Use your local Codex OAuth login to check usage. Tokens may be refreshed."
        case .antigravity:
            return lang == .zh ? "通过本机 agy 1.5.22 或更新版查询当前登录账户。Gemini 和 C/G 共用一次查询。" :
                "Use the signed-in agy CLI (1.5.22 or later). Gemini and C/G share one check."
        case .claude:
            return lang == .zh ? "使用 Claude Code 的 OAuth 登录状态，读取器可能访问钥匙串、缓存或刷新令牌。此服务尚未实机验证。" :
                "Use Claude Code OAuth. The helper may access Keychain, cache or refresh tokens. Account verification is pending."
        case .workbuddy:
            return lang == .zh ? "实验性服务。请先在 Chrome 登录 www.workbuddy.cn。读取器可导入该站点的会话、请求钥匙串权限并缓存有效会话，用于查询积分。关闭服务不会清除读取器缓存。" :
                "Experimental. Sign in to www.workbuddy.cn in Chrome. The helper may import the site session, request Keychain access and cache a valid session for credit checks. Disabling keeps the helper cache."
        }
    }

    // Never launch discovered binaries or open provider data during discovery.
    static func discover(home: String = NSHomeDirectory(),
                         path: String = ProcessInfo.processInfo.environment["PATH"] ?? "") -> Set<Agent> {
        let apps = ["/Applications", home + "/Applications"]
        let bins = path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") } +
            ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin", home + "/.npm-global/bin",
             home + "/.volta/bin", home + "/.bun/bin"]
        let files = FileManager.default
        return Set(allCases.filter { agent in
            let names = agent == .claude ? ["Claude", "Claude Code"] : [agent.name]
            if agent == .antigravity {
                if let cli = ProcessInfo.processInfo.environment["ANTIGRAVITY_CLI_PATH"], !cli.isEmpty {
                    return files.isExecutableFile(atPath: cli)
                }
                return bins.contains { files.isExecutableFile(atPath: $0 + "/agy") }
            }
            return names.contains { name in apps.contains { files.fileExists(atPath: $0 + "/" + name + ".app") } }
                || bins.contains { files.isExecutableFile(atPath: $0 + "/" + agent.rawValue) }
        })
    }
}

enum QuotaGroup: String, CaseIterable, Codable {
    case codex, gemini, claudeGPT, claude, workbuddy

    var agent: Agent {
        switch self {
        case .codex: return .codex
        case .gemini, .claudeGPT: return .antigravity
        case .claude: return .claude
        case .workbuddy: return .workbuddy
        }
    }

    var name: String {
        switch self {
        case .gemini: return "Gemini"
        case .claudeGPT: return "Claude/GPT"
        default: return agent.name
        }
    }

    var shortName: String { self == .claudeGPT ? "C/G" : name }
}

struct ServiceSettings: Codable, Equatable {
    static let key = "QuotaTouchServices"
    private(set) var enabled = Set<Agent>()
    private(set) var slots: [QuotaGroup?] = [nil, nil, nil]

    var agents: [Agent] { Agent.allCases.filter { enabled.contains($0) } }
    var available: [QuotaGroup] { QuotaGroup.allCases.filter { enabled.contains($0.agent) } }
    var visible: [QuotaGroup] { slots.compactMap { $0 } }

    mutating func set(_ agent: Agent, enabled on: Bool) {
        if on {
            guard enabled.insert(agent).inserted else { return }
            for group in available where group.agent == agent {
                guard let index = slots.firstIndex(of: nil) else { break }
                slots[index] = group
            }
        } else {
            enabled.remove(agent)
            slots = slots.map { $0?.agent == agent ? nil : $0 }
        }
    }

    mutating func assign(_ group: QuotaGroup?, to index: Int) {
        guard slots.indices.contains(index) else { return }
        if let group {
            guard enabled.contains(group.agent) else { return }
            if let old = slots.firstIndex(of: group) {
                slots.swapAt(index, old)
                return
            }
        }
        slots[index] = group
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    static func load(legacy: Bool, from defaults: UserDefaults = .standard) -> Self {
        if defaults.object(forKey: key) != nil {
            guard let data = defaults.data(forKey: key),
                  let saved = try? JSONDecoder().decode(Self.self, from: data),
                  saved.slots.count == 3, Set(saved.visible).count == saved.visible.count,
                  saved.visible.allSatisfy({ saved.enabled.contains($0.agent) }) else { return Self() }
            return saved
        }
        var settings = Self()
        if legacy {
            settings.set(.codex, enabled: true)
            settings.set(.antigravity, enabled: true)
        }
        settings.save(to: defaults)
        return settings
    }
}
