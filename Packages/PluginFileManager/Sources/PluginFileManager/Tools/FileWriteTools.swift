import Foundation
import KitAgentTool

/// 新建文件夹。
public struct FSCreateFolderTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_create_folder"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return "新建一个文件夹（父目录必须已存在）。参数：path（必填，新文件夹的完整路径，支持 ~）。已存在同名项时会报错。"
        case .english:
            return "Create a folder (parent must exist). Parameter: path (required, full path of the new folder, ~ supported). Errors if the path already exists."
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "新文件夹的完整路径（支持 ~）" : "Full path of the new folder (~ supported)",
                ],
            ],
            "required": ["path"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "新建文件夹 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .medium
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        do {
            try FileSystemService.createDirectory(at: url)
            return "已创建文件夹：`\(url.path)`"
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 重命名（同目录内改名）。
public struct FSRenameTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_rename"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            重命名一个文件或文件夹（保持在同一目录内）。
            参数：
            - path：原路径（必填，支持 ~）
            - new_name：新名称（必填，只写名称，不能含 /）
            目标已存在时会失败；根目录和用户主目录不能被重命名。
            """
        case .english:
            return """
            Rename a file or folder in place.
            Parameters:
            - path: original path (required, ~ supported)
            - new_name: new name (required, name only, no /)
            Fails if the destination exists; root and home directories cannot be renamed.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "原路径（支持 ~）" : "Original path (~ supported)",
                ],
                "new_name": [
                    "type": "string",
                    "description": language.isChinese ? "新名称（不能包含 /）" : "New name (no /)",
                ],
            ],
            "required": ["path", "new_name"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        let path = ToolArgumentReader.string(arguments["path"]) ?? "?"
        let newName = ToolArgumentReader.string(arguments["new_name"]) ?? "?"
        return "重命名 \(path) → \(newName)"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .medium
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        guard let newName = ToolArgumentReader.string(arguments["new_name"]), !newName.isEmpty else {
            throw ToolExecutionError.executionFailed(toolName: name, reason: "缺少 new_name 参数")
        }
        do {
            let destination = try FileSystemService.rename(url, to: newName)
            return """
            已完成：重命名 `\(url.lastPathComponent)` → `\(destination.lastPathComponent)`
            - 新路径：`\(destination.path)`
            """
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 复制文件或文件夹。
public struct FSCopyTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_copy"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            复制文件或文件夹（保留原名）。
            参数：
            - source：源路径（必填，支持 ~）
            - destination：目标路径（必填）；若已是存在的目录，会复制到该目录下；否则作为新的完整路径。
            目标已存在时会失败，不会覆盖。
            """
        case .english:
            return """
            Copy a file or folder (keeps the name).
            Parameters:
            - source: source path (required, ~ supported)
            - destination: destination path (required); an existing directory copies into it, otherwise it is the new full path.
            Fails instead of overwriting when the target exists.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "source": [
                    "type": "string",
                    "description": language.isChinese ? "源路径（支持 ~）" : "Source path (~ supported)",
                ],
                "destination": [
                    "type": "string",
                    "description": language.isChinese ? "目标路径（支持 ~）" : "Destination path (~ supported)",
                ],
            ],
            "required": ["source", "destination"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        let source = ToolArgumentReader.string(arguments["source"]) ?? "?"
        let destination = ToolArgumentReader.string(arguments["destination"]) ?? "?"
        return "复制 \(source) → \(destination)"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .medium
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let source = try FileToolSupport.path(arguments, key: "source", toolName: name)!
        let destination = try FileToolSupport.path(arguments, key: "destination", toolName: name)!
        do {
            let target = try FileSystemService.copy(source, to: destination)
            return "已完成：复制到 `\(target.path)`"
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 移动文件或文件夹（高风险，需要显式审批）。
public struct FSMoveTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_move"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            移动文件或文件夹。
            参数：
            - source：源路径（必填，支持 ~）
            - destination：目标路径（必填）；若已是存在的目录，会移动到该目录下；否则作为新的完整路径。
            移动会改变文件位置，属于高风险操作；调用前先向用户说明「从哪移到哪」，得到确认后再执行。
            根目录与用户主目录不能被移动。
            """
        case .english:
            return """
            Move a file or folder.
            Parameters:
            - source: source path (required, ~ supported)
            - destination: destination path (required); an existing directory moves into it, otherwise it is the new full path.
            Moving relocates files and is high risk; explain "from where to where" and get user confirmation first.
            Root and home directories cannot be moved.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "source": [
                    "type": "string",
                    "description": language.isChinese ? "源路径（支持 ~）" : "Source path (~ supported)",
                ],
                "destination": [
                    "type": "string",
                    "description": language.isChinese ? "目标路径（支持 ~）" : "Destination path (~ supported)",
                ],
            ],
            "required": ["source", "destination"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        let source = ToolArgumentReader.string(arguments["source"]) ?? "?"
        let destination = ToolArgumentReader.string(arguments["destination"]) ?? "?"
        return "移动 \(source) → \(destination)"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .high
    }

    public func requiresExplicitApproval(arguments: [String: ToolArgument]) -> Bool {
        true
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let source = try FileToolSupport.path(arguments, key: "source", toolName: name)!
        let destination = try FileToolSupport.path(arguments, key: "destination", toolName: name)!
        do {
            let target = try FileSystemService.move(source, to: destination)
            return "已完成：移动到 `\(target.path)`"
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 写入 UTF-8 文本（高风险，需要显式审批）。
public struct FSWriteTextTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_write_text"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            把 UTF-8 文本写入文件。
            参数：
            - path：文件路径（必填，支持 ~；父目录必须存在）
            - content：要写入的完整文本（必填）
            - overwrite：目标已存在时是否覆盖（可选，默认 false；为 false 时报错）
            写入会修改用户文件，属于高风险操作；覆盖已有文件前先向用户确认内容与路径。
            """
        case .english:
            return """
            Write UTF-8 text to a file.
            Parameters:
            - path: file path (required, ~ supported; parent must exist)
            - content: full text to write (required)
            - overwrite: overwrite an existing file (optional, default false; errors otherwise)
            Writing modifies user files and is high risk; confirm path and content before overwriting.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "文件路径（支持 ~，父目录必须存在）" : "File path (~ supported, parent must exist)",
                ],
                "content": [
                    "type": "string",
                    "description": language.isChinese ? "要写入的完整文本" : "Full text to write",
                ],
                "overwrite": [
                    "type": "boolean",
                    "description": language.isChinese ? "覆盖已有文件（默认 false）" : "Overwrite existing file (default false)",
                ],
            ],
            "required": ["path", "content"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "写入文件 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .high
    }

    public func requiresExplicitApproval(arguments: [String: ToolArgument]) -> Bool {
        true
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        guard let content = ToolArgumentReader.rawString(arguments["content"]) else {
            throw ToolExecutionError.executionFailed(toolName: name, reason: "缺少 content 参数")
        }
        let overwrite = ToolArgumentReader.bool(arguments["overwrite"], default: false)
        do {
            try FileSystemService.writeText(content, to: url, overwrite: overwrite)
            return "已完成：写入 `\(url.path)`（\(content.utf8.count) 字节）"
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 移到废纸篓（高风险，需要显式审批；可恢复）。
public struct FSTrashTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_trash"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            把文件或文件夹移到废纸篓（可在访达中恢复，不是永久删除）。
            参数：path（必填，支持 ~）。
            这会影响用户文件，属于高风险操作；只在用户明确说出「删除 / 移除 / 清理」时调用，
            调用前先说明将被移走的具体路径；根目录与用户主目录会被拒绝。
            """
        case .english:
            return """
            Move a file or folder to the Trash (recoverable from Finder, not permanent deletion).
            Parameter: path (required, ~ supported).
            This affects user files and is high risk; only call when the user explicitly asked to delete/remove/clean up,
            and state the exact path first. Root and home directories are rejected.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "要移到废纸篓的路径（支持 ~）" : "Path to trash (~ supported)",
                ],
            ],
            "required": ["path"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "移到废纸篓 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .high
    }

    public func requiresExplicitApproval(arguments: [String: ToolArgument]) -> Bool {
        true
    }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        do {
            let trashed = try FileSystemService.trash(url)
            var lines = ["已完成：`\(url.path)` 已移到废纸篓（可在访达中恢复）"]
            if let trashed {
                lines.append("- 废纸篓中的位置：`\(trashed.path)`")
            }
            return lines.joined(separator: "\n")
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}
