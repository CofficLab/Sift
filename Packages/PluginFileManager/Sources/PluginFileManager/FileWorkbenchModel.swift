import Combine
import Foundation

/// 文件工作区的 UI 状态：当前目录、历史前进/后退、列表与选中。
@MainActor
public final class FileWorkbenchModel: ObservableObject {
    @Published public private(set) var currentDirectory: URL
    @Published public private(set) var entries: [FileEntry] = []
    @Published public private(set) var isLoading = false
    @Published public private(set) var errorMessage: String?
    @Published public private(set) var selectedPath: String?
    @Published public private(set) var locations: [FileLocation] = []

    @Published public var searchText: String = ""
    @Published public var showHidden: Bool = false
    @Published public var sortOrder: FileSortOrder = .name
    @Published public var sortAscending: Bool = true

    private var backStack: [URL] = []
    private var forwardStack: [URL] = []
    private var loadToken = 0

    public init(startDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        let start = FileSystemService.canonical(startDirectory)
        self.currentDirectory = start
        self.locations = Self.makeLocations(current: start)
    }

    // MARK: - Derived state

    public var visibleEntries: [FileEntry] {
        let term = searchText.trimmingCharacters(in: .whitespaces)
        var list = entries
        if !showHidden {
            list = list.filter { !$0.isHidden }
        }
        if !term.isEmpty {
            list = list.filter { $0.name.localizedCaseInsensitiveContains(term) }
        }
        return list.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            let result: ComparisonResult
            switch sortOrder {
            case .name:
                result = lhs.name.localizedStandardCompare(rhs.name)
            case .size:
                result = (lhs.size ?? 0) == (rhs.size ?? 0)
                    ? lhs.name.localizedStandardCompare(rhs.name)
                    : ((lhs.size ?? 0) < (rhs.size ?? 0) ? .orderedAscending : .orderedDescending)
            case .modificationDate:
                let lhsDate = lhs.modificationDate ?? .distantPast
                let rhsDate = rhs.modificationDate ?? .distantPast
                result = lhsDate == rhsDate
                    ? lhs.name.localizedStandardCompare(rhs.name)
                    : (lhsDate < rhsDate ? .orderedAscending : .orderedDescending)
            }
            return sortAscending ? result == .orderedAscending : result == .orderedDescending
        }
    }

    public var selectedEntry: FileEntry? {
        guard let selectedPath else { return nil }
        return entries.first { $0.path == selectedPath }
    }

    public var canGoBack: Bool { !backStack.isEmpty }
    public var canGoForward: Bool { !forwardStack.isEmpty }
    public var canGoUp: Bool { currentDirectory.path != "/" }
    public var directoryCount: Int { entries.filter(\.isDirectory).count }

    // MARK: - Navigation

    public func navigate(to url: URL, pushHistory: Bool = true) {
        let target = FileSystemService.canonical(url)
        guard target.path != currentDirectory.path || entries.isEmpty else { return }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            errorMessage = "目录不存在：\(target.path)"
            return
        }
        if pushHistory {
            backStack.append(currentDirectory)
            forwardStack.removeAll()
        }
        currentDirectory = target
        selectedPath = nil
        searchText = ""
        locations = Self.makeLocations(current: target)
        Task { await reload() }
    }

    public func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(currentDirectory)
        applyHistoryNavigation(to: previous)
    }

    public func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(currentDirectory)
        applyHistoryNavigation(to: next)
    }

    public func goUp() {
        guard canGoUp else { return }
        navigate(to: currentDirectory.deletingLastPathComponent())
    }

    public func select(_ entry: FileEntry?) {
        selectedPath = entry?.path
    }

    public func select(path: String?) {
        selectedPath = path
    }

    // MARK: - Loading

    public func reload() async {
        loadToken += 1
        let token = loadToken
        isLoading = entries.isEmpty
        let directory = currentDirectory
        let includeHidden = true

        let result: ([FileEntry], String?) = await Task.detached(priority: .userInitiated) {
            do {
                return (try FileSystemService.listDirectory(at: directory, includeHidden: includeHidden), nil)
            } catch {
                return ([], (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }.value
        guard token == loadToken else { return }

        isLoading = false
        let (list, failure) = result
        if let failure {
            entries = []
            errorMessage = failure
        } else {
            entries = list
            errorMessage = nil
            if let selectedPath, !list.contains(where: { $0.path == selectedPath }) {
                self.selectedPath = nil
            }
        }
    }

    // MARK: - Mutations

    public func createFolder(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let url = currentDirectory.appendingPathComponent(trimmed)
        do {
            try FileSystemService.createDirectory(at: url)
            Task { await self.reload() }
            selectedPath = url.path
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func rename(_ entry: FileEntry, to newName: String) {
        do {
            let destination = try FileSystemService.rename(entry.url, to: newName)
            selectedPath = destination.path
            Task { await self.reload() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func trash(_ entry: FileEntry) {
        do {
            try FileSystemService.trash(entry.url)
            if selectedPath == entry.path { selectedPath = nil }
            Task { await self.reload() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func clearError() {
        errorMessage = nil
    }

    // MARK: - Internals

    private func applyHistoryNavigation(to url: URL) {
        currentDirectory = url
        selectedPath = nil
        searchText = ""
        locations = Self.makeLocations(current: url)
        Task { await reload() }
    }

    private static func makeLocations(current: URL) -> [FileLocation] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates: [FileLocation] = [
            FileLocation(title: "个人", systemImage: "house", url: home),
            FileLocation(title: "桌面", systemImage: "menubar.dock.rectangle", url: home.appendingPathComponent("Desktop")),
            FileLocation(title: "文稿", systemImage: "doc.text", url: home.appendingPathComponent("Documents")),
            FileLocation(title: "下载", systemImage: "arrow.down.circle", url: home.appendingPathComponent("Downloads")),
            FileLocation(title: "图片", systemImage: "photo", url: home.appendingPathComponent("Pictures")),
            FileLocation(title: "应用程序", systemImage: "square.grid.2x2", url: URL(fileURLWithPath: "/Applications")),
            FileLocation(title: "根目录", systemImage: "internaldrive", url: URL(fileURLWithPath: "/")),
        ]
        return candidates.filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }
}

public struct FileLocation: Identifiable, Hashable, Sendable {
    public let title: String
    public let systemImage: String
    public let url: URL

    public var id: String { url.path }
}
