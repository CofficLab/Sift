import Foundation

/// 文件系统操作的唯一入口：UI、模型与 Agent 工具都经过这里，
/// 保证路径展开、错误翻译与保护路径规则一致。
public enum FileSystemService {

    public static let maxReadBytes = 256 * 1024

    private static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey,
        .isHiddenKey,
        .isSymbolicLinkKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .localizedTypeDescriptionKey,
    ]

    // MARK: - Path

    public static func expandPath(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    public static func canonical(_ url: URL) -> URL {
        url.resolvingSymlinksInPath().standardizedFileURL
    }

    /// 根目录与用户主目录本身不允许被移动、覆盖或删除。
    public static func isProtected(_ url: URL) -> Bool {
        let canonicalPath = canonical(url).path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return canonicalPath == "/" || canonicalPath == home
    }

    // MARK: - Reading

    public static func listDirectory(at url: URL, includeHidden: Bool = true) throws -> [FileEntry] {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: resourceKeys,
                options: []
            )
        } catch {
            throw translate(error, path: url.path)
        }
        return urls.compactMap { makeEntry(for: $0) }
            .filter { includeHidden || !$0.isHidden }
    }

    public static func entry(at url: URL) throws -> FileEntry {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw FileSystemError.notFound(url.path)
        }
        guard let entry = makeEntry(for: url) else {
            throw FileSystemError.operationFailed("读取文件信息失败", url.path)
        }
        return entry
    }

    /// 按名称递归搜索；默认深度 5、最多 100 项，避免在大型目录树上失控。
    public static func search(
        in root: URL,
        query: String,
        maxResults: Int = 100,
        maxDepth: Int = 5
    ) throws -> [FileEntry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        var results: [FileEntry] = []
        var visited = 0
        let rootDepth = root.pathComponents.count

        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            throw FileSystemError.accessDenied(root.path)
        }

        for case let fileURL as URL in enumerator {
            visited += 1
            if visited > 200_000 { break }
            let depth = fileURL.pathComponents.count - rootDepth
            if depth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            guard fileURL.lastPathComponent.localizedCaseInsensitiveContains(term) else { continue }
            if let entry = makeEntry(for: fileURL) {
                results.append(entry)
                if results.count >= maxResults { break }
            }
        }
        return results
    }

    public static func readText(at url: URL, maxBytes: Int = maxReadBytes) throws -> String {
        let limit = min(max(maxBytes, 1), maxReadBytes)
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
        } catch {
            throw translate(error, path: url.path)
        }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: limit)) ?? Data()
        guard let text = String(data: data, encoding: .utf8) else {
            throw FileSystemError.operationFailed("不是 UTF-8 文本文件", url.path)
        }
        return text
    }

    /// 人类可读的详细信息，供 fs_file_info 使用。
    public static func describe(_ url: URL) throws -> String {
        let entry = try entry(at: url)
        var lines = [
            "- 路径：`\(entry.path)`",
            "- 类型：\(entry.kindDescription)",
            "- 修改时间：\(formatDate(entry.modificationDate))",
        ]
        if let size = entry.size, !entry.isDirectory {
            lines.append("- 大小：\(formatBytes(size))（\(size) 字节）")
        }
        if entry.isSymbolicLink,
           let target = try? FileManager.default.destinationOfSymbolicLink(atPath: url.path) {
            lines.append("- 符号链接指向：`\(target)`")
        }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let owner = attributes?[.ownerAccountName] as? String {
            lines.append("- 所有者：\(owner)")
        }
        if let permissions = attributes?[.posixPermissions] as? Int {
            lines.append("- 权限：\(String(permissions, radix: 8))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Writing

    public static func createDirectory(at url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        } catch {
            throw translate(error, path: url.path)
        }
    }

    public static func rename(_ url: URL, to newName: String) throws -> URL {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("/"), trimmed != ".", trimmed != ".." else {
            throw FileSystemError.invalidArguments("名称不能为空，也不能包含路径分隔符")
        }
        guard !isProtected(url) else {
            throw FileSystemError.invalidArguments("不能重命名根目录或用户主目录")
        }
        let destination = url.deletingLastPathComponent().appendingPathComponent(trimmed)
        do {
            try FileManager.default.moveItem(at: url, to: destination)
        } catch {
            throw translate(error, path: url.path)
        }
        return destination
    }

    public static func move(_ source: URL, to destination: URL) throws -> URL {
        guard !isProtected(source) else {
            throw FileSystemError.invalidArguments("不能移动根目录或用户主目录")
        }
        let target = resolvingDestination(source: source, destination: destination)
        do {
            try FileManager.default.moveItem(at: source, to: target)
        } catch {
            throw translate(error, path: source.path)
        }
        return target
    }

    public static func copy(_ source: URL, to destination: URL) throws -> URL {
        let target = resolvingDestination(source: source, destination: destination)
        do {
            try FileManager.default.copyItem(at: source, to: target)
        } catch {
            throw translate(error, path: source.path)
        }
        return target
    }

    /// 移到废纸篓（macOS 上可恢复），不做不可逆删除。
    @discardableResult
    public static func trash(_ url: URL) throws -> URL? {
        guard !isProtected(url) else {
            throw FileSystemError.invalidArguments("不能删除根目录或用户主目录")
        }
        var resultingURL: NSURL?
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
        } catch {
            throw translate(error, path: url.path)
        }
        return resultingURL as URL?
    }

    public static func writeText(_ text: String, to url: URL, overwrite: Bool) throws {
        if FileManager.default.fileExists(atPath: url.path), !overwrite {
            throw FileSystemError.invalidArguments("目标已存在；如需覆盖请显式设置 overwrite=true")
        }
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            throw translate(error, path: url.path)
        }
    }

    // MARK: - Formatting

    public static func formatBytes(_ bytes: Int64) -> String {
        guard bytes >= 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private nonisolated(unsafe) static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    public static func formatDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return dateFormatter.string(from: date)
    }

    // MARK: - Internals

    /// 目标若是已存在的目录，则把源放进该目录下、保持原名。
    private static func resolvingDestination(source: URL, destination: URL) -> URL {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            return destination.appendingPathComponent(source.lastPathComponent)
        }
        return destination
    }

    private static func makeEntry(for url: URL) -> FileEntry? {
        guard let values = try? url.resourceValues(forKeys: Set(resourceKeys)) else { return nil }
        let isDirectory = values.isDirectory ?? false
        return FileEntry(
            url: url,
            isDirectory: isDirectory,
            isHidden: values.isHidden ?? false,
            isSymbolicLink: values.isSymbolicLink ?? false,
            size: isDirectory ? nil : (values.fileSize.map(Int64.init)),
            modificationDate: values.contentModificationDate,
            kindDescription: values.localizedTypeDescription ?? (isDirectory ? "文件夹" : "文件")
        )
    }

    private static func translate(_ error: Error, path: String) -> FileSystemError {
        let nsError = error as NSError
        switch nsError.code {
        case NSFileNoSuchFileError, NSFileReadNoSuchFileError:
            return .notFound(path)
        case NSFileReadNoPermissionError, NSFileWriteNoPermissionError:
            return .accessDenied(path)
        case NSFileWriteFileExistsError:
            return .invalidArguments("目标已存在：\(path)")
        default:
            return .operationFailed(nsError.localizedDescription, path)
        }
    }
}

public enum FileSystemError: LocalizedError {
    case notFound(String)
    case accessDenied(String)
    case invalidArguments(String)
    case operationFailed(String, String)

    public var errorDescription: String? {
        switch self {
        case let .notFound(path):
            return "找不到 \(path)"
        case let .accessDenied(path):
            return "没有访问权限：\(path)"
        case let .invalidArguments(message):
            return message
        case let .operationFailed(message, path):
            return "\(message)（\(path)）"
        }
    }
}
