import Foundation
import KitAgentTool

/// 文件工具的共用辅助：路径解析与错误翻译。
enum FileToolSupport {
    static func path(
        _ arguments: [String: ToolArgument],
        key: String = "path",
        toolName: String,
        required: Bool = true,
        defaultPath: String? = nil
    ) throws -> URL? {
        let raw = ToolArgumentReader.string(arguments[key])
        if let raw, !raw.isEmpty {
            return FileSystemService.expandPath(raw)
        }
        if let defaultPath {
            return FileSystemService.expandPath(defaultPath)
        }
        if required {
            throw ToolExecutionError.executionFailed(toolName: toolName, reason: "缺少 \(key) 参数")
        }
        return nil
    }

    static func failure(toolName: String, error: Error) -> ToolExecutionError {
        if let fileError = error as? FileSystemError {
            return .executionFailed(toolName: toolName, reason: fileError.errorDescription ?? "文件操作失败")
        }
        return .executionFailed(toolName: toolName, reason: error.localizedDescription)
    }

    static func line(for entry: FileEntry, showHiddenMarker: Bool = false) -> String {
        var parts: [String] = []
        parts.append(entry.isDirectory ? "[目录]" : "[文件]")
        parts.append("`\(entry.path)`")
        if !entry.isDirectory {
            parts.append(FileSystemService.formatBytes(entry.size ?? 0))
        }
        parts.append(FileSystemService.formatDate(entry.modificationDate))
        if showHiddenMarker, entry.isHidden {
            parts.append("(隐藏)")
        }
        return "- " + parts.joined(separator: " · ")
    }
}

/// 列出目录内容（名称、类型、大小、修改时间）。
public struct FSListDirectoryTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_list_directory"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            列出本机某个目录的直接内容（不递归）。返回每项的绝对路径、类型、大小与修改时间。
            回答「这个文件夹里有什么」类问题前先调用本工具，不要凭记忆臆测。
            参数：
            - path：目录路径，支持 ~；省略时用用户主目录
            - show_hidden：是否包含隐藏文件（可选，默认 false）
            """
        case .english:
            return """
            List the direct contents of a local directory (non-recursive), with absolute paths, type, size and modified date.
            Always call this before answering "what's in this folder" questions.
            Parameters:
            - path: directory path, ~ supported; defaults to the home directory
            - show_hidden: include hidden files (optional, default false)
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "目录路径（支持 ~，默认主目录）" : "Directory path (~ supported, defaults to home)",
                ],
                "show_hidden": [
                    "type": "boolean",
                    "description": language.isChinese ? "是否包含隐藏文件（默认 false）" : "Include hidden files (default false)",
                ],
            ],
            "required": [],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        ToolArgumentReader.string(arguments["path"]).map { "列出目录 \($0)" } ?? "列出主目录"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .safe
    }

    public var executionCapability: ToolExecutionCapability { .parallelReadOnly }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let url = try FileToolSupport.path(arguments, toolName: name, required: false, defaultPath: home)
            ?? FileSystemService.expandPath(home)
        let showHidden = ToolArgumentReader.bool(arguments["show_hidden"], default: false)

        let entries: [FileEntry]
        do {
            entries = try FileSystemService.listDirectory(at: url, includeHidden: showHidden)
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }

        var lines = ["# 目录 `\(url.path)`（\(entries.count) 项）", ""]
        if entries.isEmpty {
            lines.append("（空目录）")
        } else {
            let sorted = entries.sorted { lhs, rhs in
                if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            for entry in sorted {
                lines.append(FileToolSupport.line(for: entry))
            }
        }
        return lines.joined(separator: "\n")
    }
}

/// 读取单个文件/目录的详细元信息。
public struct FSFileInfoTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_file_info"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return "查看单个文件或目录的详细信息（类型、大小、修改时间、权限、符号链接目标）。参数：path（必填，支持 ~）。"
        case .english:
            return "Show details for a single file or directory (type, size, modified date, permissions, symlink target). Parameter: path (required, ~ supported)."
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "文件或目录路径（支持 ~）" : "File or directory path (~ supported)",
                ],
            ],
            "required": ["path"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "查看文件信息 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .safe
    }

    public var executionCapability: ToolExecutionCapability { .parallelReadOnly }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        do {
            return try FileSystemService.describe(url)
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 读取 UTF-8 文本文件内容。
public struct FSReadTextTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_read_text"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            读取一个 UTF-8 文本文件的内容（适合 .txt/.md/.json/.swift 等）。
            参数：
            - path：文件路径（必填，支持 ~）
            - max_bytes：最多读取的字节数（可选，默认 65536，上限 262144）
            二进制文件会报错；需要概览大文件时先限制 max_bytes。
            """
        case .english:
            return """
            Read a UTF-8 text file (.txt/.md/.json/.swift, etc.).
            Parameters:
            - path: file path (required, ~ supported)
            - max_bytes: max bytes to read (optional, default 65536, max 262144)
            Binary files error out; cap max_bytes when previewing large files.
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "path": [
                    "type": "string",
                    "description": language.isChinese ? "文本文件路径（支持 ~）" : "Text file path (~ supported)",
                ],
                "max_bytes": [
                    "type": "integer",
                    "description": language.isChinese ? "最多读取字节数（默认 65536，上限 262144）" : "Max bytes (default 65536, max 262144)",
                    "minimum": 1,
                    "maximum": 262144,
                ],
            ],
            "required": ["path"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        "读取文件 \(ToolArgumentReader.string(arguments["path"]) ?? "?")"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .safe
    }

    public var executionCapability: ToolExecutionCapability { .parallelReadOnly }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        let url = try FileToolSupport.path(arguments, toolName: name)!
        let maxBytes = ToolArgumentReader.int(arguments["max_bytes"]) ?? 65_536
        do {
            let text = try FileSystemService.readText(at: url, maxBytes: maxBytes)
            var lines = ["# 文件 `\(url.path)`（\(text.utf8.count) 字节）", "", "```", text, "```"]
            if text.utf8.count >= maxBytes {
                lines.insert("（已达到 max_bytes 上限，内容可能被截断）", at: 1)
            }
            return lines.joined(separator: "\n")
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }
    }
}

/// 按名称递归搜索文件。
public struct FSSearchTool: SuperAgentTool, @unchecked Sendable {
    public let name = "fs_search"

    public init() {}

    public func description(for language: LanguagePreference) -> String {
        switch language {
        case .chinese:
            return """
            在某个目录下按文件名递归搜索（不区分大小写，跳过隐藏文件与包内容）。
            参数：
            - query：文件名关键词（必填）
            - in：搜索根目录（可选，默认用户主目录，支持 ~）
            - max_results：最多返回条数（可选，默认 50，上限 200）
            """
        case .english:
            return """
            Recursively search file names under a directory (case-insensitive, skips hidden files and package contents).
            Parameters:
            - query: file-name keyword (required)
            - in: search root (optional, defaults to home, ~ supported)
            - max_results: max results (optional, default 50, max 200)
            """
        }
    }

    public func inputSchema(for language: LanguagePreference) -> [String: Any] {
        [
            "type": "object",
            "properties": [
                "query": [
                    "type": "string",
                    "description": language.isChinese ? "文件名关键词" : "File-name keyword",
                ],
                "in": [
                    "type": "string",
                    "description": language.isChinese ? "搜索根目录（默认主目录）" : "Search root (defaults to home)",
                ],
                "max_results": [
                    "type": "integer",
                    "description": language.isChinese ? "最多返回条数（默认 50，上限 200）" : "Max results (default 50, max 200)",
                    "minimum": 1,
                    "maximum": 200,
                ],
            ],
            "required": ["query"],
        ]
    }

    public func displayDescription(for arguments: [String: ToolArgument]) -> String {
        let query = ToolArgumentReader.string(arguments["query"]) ?? "?"
        return "搜索文件 \(query)"
    }

    public func permissionRiskLevel(arguments: [String: ToolArgument]) -> CommandRiskLevel {
        .safe
    }

    public var executionCapability: ToolExecutionCapability { .parallelReadOnly }

    public func execute(arguments: [String: ToolArgument]) async throws -> String {
        guard let query = ToolArgumentReader.string(arguments["query"]), !query.isEmpty else {
            throw ToolExecutionError.executionFailed(toolName: name, reason: "缺少 query 参数")
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let root = try FileToolSupport.path(arguments, key: "in", toolName: name, required: false, defaultPath: home)
            ?? FileSystemService.expandPath(home)
        let limit = min(max(ToolArgumentReader.int(arguments["max_results"]) ?? 50, 1), 200)

        let results: [FileEntry]
        do {
            results = try FileSystemService.search(in: root, query: query, maxResults: limit)
        } catch {
            throw FileToolSupport.failure(toolName: name, error: error)
        }

        var lines = ["# 在 `\(root.path)` 中搜索「\(query)」：\(results.count) 条", ""]
        if results.isEmpty {
            lines.append("（没有匹配项）")
        } else {
            for entry in results {
                lines.append(FileToolSupport.line(for: entry, showHiddenMarker: true))
            }
            if results.count >= limit {
                lines.append("")
                lines.append("（已达到 max_results 上限，结果可能不完整）")
            }
        }
        return lines.joined(separator: "\n")
    }
}
