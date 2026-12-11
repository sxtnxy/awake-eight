import Foundation

enum SessionSelection: Equatable {
    case off
    case eightHours

    var next: SessionSelection {
        switch self {
        case .off: return .eightHours
        case .eightHours: return .off
        }
    }

    var duration: TimeInterval? {
        switch self {
        case .off: return nil
        case .eightHours: return 8 * 60 * 60
        }
    }

    var nextAction: String {
        switch self {
        case .off: return "开启干劲 8 小时"
        case .eightHours: return "进入睡觉模式"
        }
    }

    static func guardDuration(arguments: [String]) throws -> TimeInterval {
        guard let flag = arguments.firstIndex(of: "--duration-seconds") else { return sessionDuration }
        guard arguments.indices.contains(flag + 1), let seconds = TimeInterval(arguments[flag + 1]),
              seconds == SessionSelection.eightHours.duration else {
            throw AwakeError(message: "会话时长须为 8 小时。")
        }
        return seconds
    }
}
