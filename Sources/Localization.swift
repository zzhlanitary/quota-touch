import Foundation

enum LanguagePreference: String, CaseIterable, Sendable {
    case system
    case zh
    case en

    static let defaultsKey = "QuotaTouchLanguage"

    static func load(from defaults: UserDefaults = .standard) -> LanguagePreference {
        guard let raw = defaults.string(forKey: defaultsKey),
              let pref = LanguagePreference(rawValue: raw) else {
            return .system
        }
        return pref
    }

    func save(to defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            defaults.set(rawValue, forKey: Self.defaultsKey)
        }
    }
}

enum AppLanguage: String, Sendable {
    case zh
    case en

    static func systemDefault(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        preferred.first?.lowercased().hasPrefix("zh") == true ? .zh : .en
    }

    static func resolve(_ preference: LanguagePreference,
                        preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        switch preference {
        case .system: return systemDefault(preferred: preferred)
        case .zh: return .zh
        case .en: return .en
        }
    }

    var tooltip: String {
        self == .zh ? "QuotaTouch · 剩余额度" : "QuotaTouch · Remaining Quota"
    }
    var hideButton: String { self == .zh ? "收起" : "Hide" }
    var stalePrefix: String { self == .zh ? "过期 " : "Stale " }
    var unavailableShort: String { self == .zh ? "不可用" : "N/A" }
    var checkingShort: String { self == .zh ? "查询中…" : "Checking…" }
    var loadingDetail: String { self == .zh ? "正在读取…" : "Loading…" }
    var checkMenuBar: String { self == .zh ? "请查看菜单栏" : "Check menu bar" }
    var backLabel: String { self == .zh ? "返回" : "Back" }
    var minWord: String { self == .zh ? "最低" : "Min" }
    var unknownWord: String { self == .zh ? "未知" : "N/A" }
    var resetUnknown: String { self == .zh ? "重置时间未知" : "Reset unknown" }
    var dueReset: String { self == .zh ? "待更新" : "Refreshing" }
    var timeUnknown: String { self == .zh ? "时间未知" : "Time unknown" }
    var staleStatus: String { self == .zh ? "已过期" : "Stale" }
    var remainingStatus: String { self == .zh ? "剩余" : "Remaining" }
    var barHiddenNotice: String { self == .zh ? "触控栏未显示" : "Touch Bar not visible" }
    var showBarMenu: String { self == .zh ? "显示额度栏" : "Show Quota Bar" }
    var hideBarMenu: String { self == .zh ? "收起额度栏" : "Hide Quota Bar" }
    var refreshMenu: String { self == .zh ? "立即刷新" : "Refresh Now" }
    var languageMenu: String { self == .zh ? "语言" : "Language" }
    var systemLanguageItem: String { self == .zh ? "跟随系统" : "System Default" }
    var quitMenu: String { self == .zh ? "退出 QuotaTouch" : "Quit QuotaTouch" }
    var quitBeforeCheck: String {
        self == .zh
            ? "请先退出已运行的 QuotaTouch，再执行自检。"
            : "Quit the running QuotaTouch instance before running --check."
    }
    var lockFailedLog: String {
        self == .zh
            ? "无法取得 QuotaTouch 实例锁，已停止启动。"
            : "Unable to acquire QuotaTouch instance lock; exiting."
    }

    var commonPeriods: [String] {
        self == .zh ? ["5h", "周"] : ["5h", "Wk"]
    }

    func cadence(minutes: Int) -> String {
        switch minutes {
        case 10080: return self == .zh ? "周" : "Wk"
        case 1440: return self == .zh ? "日" : "Day"
        case 300: return "5h"
        default: return self == .zh ? "\(minutes)分钟" : "\(minutes)m"
        }
    }

    func fallbackQuotaLabel(index: Int, extra: Bool) -> String {
        if extra {
            return self == .zh ? "其他额度\(index)" : "Other \(index)"
        }
        return self == .zh ? "额度\(index)" : "Quota \(index)"
    }

    func menuResetTime(_ formattedDate: String) -> String {
        self == .zh ? "\(formattedDate) 重置" : "Resets \(formattedDate)"
    }
}
