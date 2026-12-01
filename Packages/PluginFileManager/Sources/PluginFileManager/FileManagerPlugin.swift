import KernelCore
import ProviderActivityBar
import ProviderAgentRules
import ProviderChatSection
import ProviderContentView
import ProviderRailView
import ProviderRootView
import ProviderToolManager
import SwiftUI

/// 文件工作台插件：ActivityBar 入口 + Rail「位置」侧栏 + 主内容文件列表，
/// 右侧沿用宿主的对话尾栏；Agent 工具让 LLM 直接查看与整理本机文件。
@MainActor
public final class FileManagerPlugin: SuperPlugin {
    public let id = "com.coffic.sift.plugin.file-manager"
    public let order = 100

    public let metadata = PluginMetadata(
        id: "com.coffic.sift.plugin.file-manager",
        name: "Files",
        description: "Browse the local file system and let the agent list, search and organize files.",
        version: "0.1.0",
        category: .project,
        stage: .stable,
        policy: .alwaysOn
    )

    public static let activityBarItemID = "com.coffic.sift.plugin.file-manager.entry"
    public static let railTabID = "com.coffic.sift.plugin.file-manager.sidebar"

    private var model: FileWorkbenchModel?
    private weak var activityBar: (any ActivityBarProviding)?

    public init() {}

    public func onBoot(kernel: KernelCoreContainer) throws {
        let model = FileWorkbenchModel()
        self.model = model

        let railView = kernel.resolveProvider((any RailViewProviding).self)
        railView?.addTabs([
            RailTabItem(
                id: Self.railTabID,
                category: .project,
                title: "文件",
                systemImage: "folder",
                order: order
            ) { [weak self] in
                FileSidebarView(model: model) { url in
                    model.navigate(to: url)
                    self?.activityBar?.activateItem(id: Self.activityBarItemID)
                }
            },
        ])

        let activityBar = kernel.resolveProvider((any ActivityBarProviding).self)
        self.activityBar = activityBar
        activityBar?.addItems([
            ActivityBarItem(
                id: Self.activityBarItemID,
                title: "文件",
                systemImage: "folder",
                order: order,
                ownerPluginID: id
            ) { [weak self] state in
                guard let self, let model = self.model else { return }
                switch state {
                case .activated:
                    self.activate(model: model, kernel: kernel)
                case .deactivated:
                    self.deactivate(kernel: kernel)
                }
            },
        ])

        registerAgentCapabilities(kernel: kernel)

        // Agent 的 fs_reveal_in_app 通过通知请求左侧列表跳转。
        navigateObserver = NotificationCenter.default.addObserver(
            forName: .siftFileNavigate,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, let path = note.userInfo?["path"] as? String else { return }
            Task { @MainActor in
                self.model?.navigate(to: FileSystemService.expandPath(path))
            }
        }
    }

    public func onReady(kernel: KernelCoreContainer) throws {
        activityBar?.activateItem(id: Self.activityBarItemID)
    }

    public func onShutdown(kernel: KernelCoreContainer) throws {
        if let navigateObserver {
            NotificationCenter.default.removeObserver(navigateObserver)
            self.navigateObserver = nil
        }
        kernel.resolveProvider((any ActivityBarProviding).self)?
            .removeItems(ids: [Self.activityBarItemID])
        kernel.resolveProvider((any RailViewProviding).self)?
            .removeTabs(ids: [Self.railTabID])
        let toolManager = kernel.resolveProvider((any ToolManagerProviding).self)
        for toolName in Self.toolNames {
            toolManager?.remove(id: toolName)
        }
        kernel.resolveProvider((any AgentRuleProviding).self)?
            .removeProvider(providerID: id)
        kernel.resolveProvider((any ContentViewProviding).self)?.setContentView(nil)
        kernel.resolveProvider((any ChatSectionProviding).self)?.setVisible(true)
        kernel.resolveProvider((any RootViewProviding).self)?.setContentHeaderViewHidden(false)
        model = nil
    }

    // MARK: - Agent tools

    public static let toolNames = [
        "fs_list_directory",
        "fs_file_info",
        "fs_read_text",
        "fs_search",
        "fs_reveal_in_app",
        "fs_create_folder",
        "fs_rename",
        "fs_copy",
        "fs_move",
        "fs_write_text",
        "fs_trash",
    ]

    private var navigateObserver: NSObjectProtocol?

    private func registerAgentCapabilities(kernel: KernelCoreContainer) {
        if let toolManager = kernel.resolveProvider((any ToolManagerProviding).self) {
            toolManager.add(FSListDirectoryTool(), pluginID: id)
            toolManager.add(FSFileInfoTool(), pluginID: id)
            toolManager.add(FSReadTextTool(), pluginID: id)
            toolManager.add(FSSearchTool(), pluginID: id)
            toolManager.add(FSRevealInAppTool(), pluginID: id)
            toolManager.add(FSCreateFolderTool(), pluginID: id)
            toolManager.add(FSRenameTool(), pluginID: id)
            toolManager.add(FSCopyTool(), pluginID: id)
            toolManager.add(FSMoveTool(), pluginID: id)
            toolManager.add(FSWriteTextTool(), pluginID: id)
            toolManager.add(FSTrashTool(), pluginID: id)
        }

        kernel.resolveProvider((any AgentRuleProviding).self)?
            .addProvider(FileAgentRules(providerID: id))
    }

    // MARK: - Activation

    private func activate(model: FileWorkbenchModel, kernel: KernelCoreContainer) {
        let contentView = kernel.resolveProvider((any ContentViewProviding).self)
        let chat = kernel.resolveProvider((any ChatSectionProviding).self)
        let rootView = kernel.resolveProvider((any RootViewProviding).self)
        let railView = kernel.resolveProvider((any RailViewProviding).self)

        chat?.setVisible(true)
        chat?.setContextActive(true)
        chat?.setActiveContext(.defaultChat)
        chat?.activateWidthProfile(
            ownerID: id,
            recommended: ChatSectionWidth(minWidth: 300, idealWidth: 380, maxWidth: .infinity),
            store: nil
        )
        rootView?.setContentHeaderViewHidden(true)
        railView?.setVisibleCategories([.project])
        railView?.setVisibleTabID(Self.railTabID)
        rootView?.setRailViewVisible(railView?.hasVisibleTabs ?? false)
        contentView?.setContentView(AnyView(FileWorkspaceView(model: model)))

        if model.entries.isEmpty {
            Task { await model.reload() }
        }
    }

    private func deactivate(kernel: KernelCoreContainer) {
        let contentView = kernel.resolveProvider((any ContentViewProviding).self)
        let chat = kernel.resolveProvider((any ChatSectionProviding).self)
        let rootView = kernel.resolveProvider((any RootViewProviding).self)
        let railView = kernel.resolveProvider((any RailViewProviding).self)

        contentView?.setContentView(nil)
        chat?.deactivateWidthProfile(ownerID: id)
        chat?.setVisible(true)
        rootView?.setContentHeaderViewHidden(false)
        railView?.setVisibleCategories(Set(RailViewCategory.allCases))
        rootView?.setRailViewVisible(railView?.hasVisibleTabs ?? false)
    }
}
