import Foundation
import KitAgentTool

extension LanguagePreference {
    var isChinese: Bool {
        switch self {
        case .chinese: return true
        case .english: return false
        }
    }
}

enum ToolArgumentReader {
    static func string(_ argument: ToolArgument?) -> String? {
        switch argument?.value {
        case let value as String:
            return value.trimmingCharacters(in: .whitespacesAndNewlines)
        case let value as NSString:
            return (value as String).trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            return nil
        }
    }

    /// 原样返回字符串（不裁剪空白），用于写入文件内容等场景。
    static func rawString(_ argument: ToolArgument?) -> String? {
        switch argument?.value {
        case let value as String:
            return value
        case let value as NSString:
            return value as String
        default:
            return nil
        }
    }

    static func int(_ argument: ToolArgument?) -> Int? {
        switch argument?.value {
        case let value as Int:
            return value
        case let value as Double:
            return Int(value)
        case let value as NSNumber:
            return value.intValue
        case let value as String:
            return Int(value)
        default:
            return nil
        }
    }

    static func bool(_ argument: ToolArgument?, default defaultValue: Bool) -> Bool {
        switch argument?.value {
        case let value as Bool:
            return value
        case let value as NSNumber:
            return value.boolValue
        case let value as String:
            let lowered = value.lowercased()
            if ["true", "1", "yes"].contains(lowered) { return true }
            if ["false", "0", "no"].contains(lowered) { return false }
            return defaultValue
        default:
            return defaultValue
        }
    }
}
