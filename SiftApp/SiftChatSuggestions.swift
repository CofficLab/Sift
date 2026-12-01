import Foundation
import ProviderPromptSuggestion

/// Sift 聊天空态里的示例提示。
///
/// 点击后直接发送到当前会话（没有会话时自动新建）。提示只描述意图，
/// 真实数据由 `fs_list_directory` / `fs_search` 等工具获取。
@MainActor
enum SiftChatSuggestions {

    static func register(on provider: any PromptSuggestionProviding) {
        for suggestion in all {
            provider.register(suggestion)
        }
    }

    private static var all: [PromptSuggestion] {
        [
            PromptSuggestion(
                id: "com.coffic.sift.suggestion.overview",
                title: "这个文件夹有什么？",
                prompt: "列出当前文件夹的内容，按文件夹和文件分开，说明每一类大概是什么。",
                order: 10,
                systemImage: "folder"
            ),
            PromptSuggestion(
                id: "com.coffic.sift.suggestion.cleanup",
                title: "找出大文件",
                prompt: "在当前文件夹里找出最大的 10 个文件，按大小排序，说明它们的路径。",
                order: 20,
                systemImage: "externaldrive"
            ),
            PromptSuggestion(
                id: "com.coffic.sift.suggestion.search",
                title: "帮我找文件",
                prompt: "在我的主目录里搜索包含「发票」的文件，列出路径和修改时间。",
                order: 30,
                systemImage: "magnifyingglass"
            ),
            PromptSuggestion(
                id: "com.coffic.sift.suggestion.organize",
                title: "整理下载文件夹",
                prompt: "查看我的下载文件夹，按类型给出整理方案（先列计划，不要直接移动文件）。",
                order: 40,
                systemImage: "tray.full"
            ),
        ]
    }
}
