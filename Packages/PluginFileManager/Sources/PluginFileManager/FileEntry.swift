import Foundation

/// 文件系统条目：目录列表、搜索结果与工具输出共用的最小模型。
public struct FileEntry: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let isHidden: Bool
    public let isSymbolicLink: Bool
    public let size: Int64?
    public let modificationDate: Date?
    public let kindDescription: String

    public var id: String { url.path }
    public var path: String { url.path }

    /// Finder 语义的「包」：看起来是目录，但双击应当打开而不是进入。
    public var isPackage: Bool {
        guard isDirectory, !pathExtension.isEmpty else { return false }
        let packageExtensions: Set<String> = [
            "app", "bundle", "framework", "xcodeproj", "xcworkspace", "playground",
            "key", "numbers", "pages", "rtfd", "sketch", "fcpbundle", "imovielibrary",
            "photoslibrary", "musiclibrary", "tvlibrary", "sparsebundle",
        ]
        return packageExtensions.contains(pathExtension)
    }

    public var canNavigate: Bool { isDirectory && !isPackage }

    private var pathExtension: String {
        (name as NSString).pathExtension.lowercased()
    }

    public init(
        url: URL,
        isDirectory: Bool,
        isHidden: Bool,
        isSymbolicLink: Bool,
        size: Int64?,
        modificationDate: Date?,
        kindDescription: String
    ) {
        self.url = url
        self.name = url.lastPathComponent
        self.isDirectory = isDirectory
        self.isHidden = isHidden
        self.isSymbolicLink = isSymbolicLink
        self.size = size
        self.modificationDate = modificationDate
        self.kindDescription = kindDescription
    }
}

public enum FileSortOrder: String, CaseIterable, Sendable {
    case name
    case size
    case modificationDate

    public var title: String {
        switch self {
        case .name: return "名称"
        case .size: return "大小"
        case .modificationDate: return "修改日期"
        }
    }
}
