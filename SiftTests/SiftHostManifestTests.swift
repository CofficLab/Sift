import PluginFileManager
import ProviderToolManager
import XCTest
@testable import Sift

/// 清单层测试：确认宿主只挂载文件工作台插件。
@MainActor
final class SiftHostManifestTests: XCTestCase {

    func testFilePluginIsRegisteredAndAlwaysOn() {
        let plugins = SiftHostManifest.makePlugins()
        let files = plugins.first { $0.id == "com.coffic.sift.plugin.file-manager" }
        XCTAssertNotNil(files, "Sift 必须挂载文件工作台插件")
        XCTAssertEqual(files?.metadata.name, "Files")
        XCTAssertEqual(files?.metadata.policy, .alwaysOn)
    }

    func testOldDomainPluginsAreGone() {
        let ids = SiftHostManifest.makePlugins().map(\.id)
        XCTAssertFalse(
            ids.contains { $0.contains("docker") || $0.contains("markdown-reader") || $0.contains("database") },
            "Sift 不再是 Docker / 阅读器 / 数据库宿主，不应挂载旧业务插件"
        )
    }

    func testEditorHostRemainsAlwaysOn() {
        // 编辑器宿主是 Workbench 的硬依赖：禁用后主内容区无法挂载任何视图。
        let plugins = SiftHostManifest.makePlugins()
        XCTAssertTrue(
            plugins.contains { $0.id == "com.coffic.lumi.plugin.editor-host" },
            "编辑器宿主插件必须保留"
        )
    }
}

/// 工具层测试：确认文件工具真正注册进了 ToolManager，且风险分级正确。
@MainActor
final class FileAgentToolTests: SiftKernelTestCase {

    func testReadToolsAreRegisteredAsSafe() async throws {
        let kernel = try await makeKernel()
        let toolManager = try XCTUnwrap(kernel.resolveProvider((any ToolManagerProviding).self))

        for name in ["fs_list_directory", "fs_file_info", "fs_read_text", "fs_search"] {
            let tool = try XCTUnwrap(toolManager.tool(named: name), "缺少工具 \(name)")
            XCTAssertEqual(tool.permissionRiskLevel(arguments: [:]), .safe, "\(name) 必须是只读工具")
            XCTAssertEqual(tool.executionCapability, .parallelReadOnly, "\(name) 必须可并行")
        }

        // 跳转工具不改文件系统，但会切 UI，因此串行执行。
        let reveal = try XCTUnwrap(toolManager.tool(named: "fs_reveal_in_app"), "缺少工具 fs_reveal_in_app")
        XCTAssertEqual(reveal.permissionRiskLevel(arguments: [:]), .safe)
        XCTAssertEqual(reveal.executionCapability, .serialSideEffect)
    }

    func testWriteToolsRiskLevels() async throws {
        let kernel = try await makeKernel()
        let toolManager = try XCTUnwrap(kernel.resolveProvider((any ToolManagerProviding).self))

        for name in ["fs_create_folder", "fs_rename", "fs_copy"] {
            let tool = try XCTUnwrap(toolManager.tool(named: name), "缺少工具 \(name)")
            XCTAssertEqual(tool.permissionRiskLevel(arguments: [:]), .medium, "\(name) 必须是中风险")
        }

        for name in ["fs_move", "fs_write_text", "fs_trash"] {
            let tool = try XCTUnwrap(toolManager.tool(named: name), "缺少工具 \(name)")
            XCTAssertEqual(tool.permissionRiskLevel(arguments: [:]), .high, "\(name) 必须是高风险")
            XCTAssertTrue(tool.requiresExplicitApproval(arguments: [:]), "\(name) 必须要求显式审批")
            XCTAssertEqual(tool.executionCapability, .serialSideEffect, "\(name) 必须串行执行")
        }
    }

    func testToolsBelongToFilePlugin() async throws {
        let kernel = try await makeKernel()
        let toolManager = try XCTUnwrap(kernel.resolveProvider((any ToolManagerProviding).self))
        let groups = toolManager.toolsGroupedByPlugin()
        let group = groups.first { $0.pluginID == "com.coffic.sift.plugin.file-manager" }
        let toolNames = group?.tools.map(\.name).sorted() ?? []
        XCTAssertEqual(
            toolNames,
            FileManagerPlugin.toolNames.sorted()
        )
    }
}

/// 文件服务实测：全部在临时目录内完成，不触碰用户真实文件。
final class FileSystemServiceTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SiftFileSystemTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        root = nil
    }

    func testListDirectoryAndHiddenFilter() throws {
        let visible = root.appendingPathComponent("notes.txt")
        let hidden = root.appendingPathComponent(".secret")
        try Data("hello".utf8).write(to: visible)
        try Data("shh".utf8).write(to: hidden)

        let all = try FileSystemService.listDirectory(at: root, includeHidden: true)
        XCTAssertEqual(Set(all.map(\.name)), ["notes.txt", ".secret"])

        let withoutHidden = try FileSystemService.listDirectory(at: root, includeHidden: false)
        XCTAssertEqual(withoutHidden.map(\.name), ["notes.txt"])
        XCTAssertEqual(withoutHidden.first?.size, 5)
    }

    func testCreateFolderAndRename() throws {
        let folder = root.appendingPathComponent("draft", isDirectory: true)
        try FileSystemService.createDirectory(at: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))

        let renamed = try FileSystemService.rename(folder, to: "final")
        XCTAssertEqual(renamed.lastPathComponent, "final")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testCopyAndMoveIntoDirectory() throws {
        let file = root.appendingPathComponent("a.txt")
        try Data("A".utf8).write(to: file)
        let targetDir = root.appendingPathComponent("target", isDirectory: true)
        try FileSystemService.createDirectory(at: targetDir)
        let otherDir = root.appendingPathComponent("other", isDirectory: true)
        try FileSystemService.createDirectory(at: otherDir)

        let copied = try FileSystemService.copy(file, to: targetDir)
        XCTAssertEqual(copied.lastPathComponent, "a.txt")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "复制不应移动源文件")

        let moved = try FileSystemService.move(copied, to: otherDir)
        XCTAssertEqual(moved.path, otherDir.appendingPathComponent("a.txt").path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copied.path))
    }

    func testTrashRemovesFromOriginalLocationAndIsRecoverable() throws {
        let file = root.appendingPathComponent("to-trash.txt")
        try Data("bye".utf8).write(to: file)
        let trashed = try FileSystemService.trash(file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertNotNil(trashed, "移到废纸篓后应返回废纸篓中的位置")
        if let trashed {
            try? FileManager.default.removeItem(at: trashed)
        }
    }

    func testProtectedPathsAreRejected() throws {
        XCTAssertTrue(FileSystemService.isProtected(URL(fileURLWithPath: "/")))
        XCTAssertTrue(FileSystemService.isProtected(FileManager.default.homeDirectoryForCurrentUser))
        XCTAssertThrowsError(try FileSystemService.trash(URL(fileURLWithPath: "/")))
        XCTAssertThrowsError(try FileSystemService.trash(FileManager.default.homeDirectoryForCurrentUser))
    }

    func testWriteTextRespectsOverwriteFlag() throws {
        let file = root.appendingPathComponent("w.txt")
        try FileSystemService.writeText("v1", to: file, overwrite: false)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "v1")

        XCTAssertThrowsError(try FileSystemService.writeText("v2", to: file, overwrite: false))
        try FileSystemService.writeText("v2", to: file, overwrite: true)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "v2")
    }

    func testReadTextAndBinaryRejection() throws {
        let text = root.appendingPathComponent("t.md")
        try FileSystemService.writeText("# title", to: text, overwrite: false)
        XCTAssertEqual(try FileSystemService.readText(at: text), "# title")

        let binary = root.appendingPathComponent("bin.dat")
        try Data([0xFF, 0xFE, 0x00, 0x01]).write(to: binary)
        XCTAssertThrowsError(try FileSystemService.readText(at: binary))
    }

    func testSearchFindsByCaseInsensitiveName() throws {
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try FileSystemService.createDirectory(at: nested)
        try Data("x".utf8).write(to: nested.appendingPathComponent("Invoice-2026.pdf"))

        let results = try FileSystemService.search(in: root, query: "invoice")
        XCTAssertEqual(results.map(\.name), ["Invoice-2026.pdf"])
    }

    func testInvalidRenameArgumentsAreRejected() throws {
        let file = root.appendingPathComponent("x.txt")
        try Data("x".utf8).write(to: file)
        XCTAssertThrowsError(try FileSystemService.rename(file, to: "../escape"))
        XCTAssertThrowsError(try FileSystemService.rename(file, to: ""))
    }
}
