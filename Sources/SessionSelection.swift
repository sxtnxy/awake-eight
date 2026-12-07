import Foundation

enum SessionSelection: Equatable {
    case off
    case eightHours
    case fourHours

    var next: SessionSelection {
        switch self {
        case .off: return .eightHours
        case .eightHours: return .fourHours
        case .fourHours: return .off
        }
    }

    var duration: TimeInterval? {
        switch self {
        case .off: return nil
        case .eightHours: return 8 * 60 * 60
        case .fourHours: return 4 * 60 * 60
        }
    }

    var nextAction: String {
        switch self {
        case .off: return "切换为满杯 8 小时"
        case .eightHours: return "切换为半杯 4 小时"
        case .fourHours: return "关闭保活"
        }
    }

    static func guardDuration(arguments: [String]) throws -> TimeInterval {
        guard let flag = arguments.firstIndex(of: "--duration-seconds") else { return sessionDuration }
        guard arguments.indices.contains(flag + 1), let seconds = TimeInterval(arguments[flag + 1]),
              seconds == SessionSelection.eightHours.duration || seconds == SessionSelection.fourHours.duration else {
            throw AwakeError(message: "会话时长须为 8 小时或 4 小时。")
        }
        return seconds
    }
}
