import Foundation
import KitAgentTool

public extension Notification.Name {
    /// Agent 请求文件工作台跳转到某个目录（userInfo: path）。
    static let siftFileNavigate = Notification.Name("com.coffic.sift.file.navigate")
}

/// 让左侧文件工作台跳转到指定目录，方便用户「看着 AI 操作」。
public struct FSRevealInAppTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_reveal_in_app"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            把 Sift 左侧的文件列表切换到某个目录（不修改任何文件）。
            参数：path（必填，目录路径，支持 ~）。
            适合「打开下载文件夹看看」「带我去这个目录」这类请求。
            """
        case .english:
            return """
            Navigate Sift's file browser to a directory (changes no files).
            Parameter: path (required, directory path, ~ supported).
            Use it when the user asks to open or go to a folder in the app.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "要跳转到的目录（支持 ~）" : "Directory to navigate to (~ supported)",
                ],
            ],
            "required": ["path"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "在 Sift 中打开 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .safe
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw ToolExecutionError.executionFailed(toolName: name, reason: "不是有效目录：\(url.path)")
        }
        await MainActor.run {
            NotificationCenter.default.post(
                name: .siftFileNavigate,
                object: nil,
                userInfo: ["path": url.path]
            )
        }
        return "已请求 Sift 打开目录 `\(url.path)`。左侧列表已切换，无需再向用户确认。"
    }
}
