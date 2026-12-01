import Foundation
import ProviderAgentRules

/// 贡献给 Agent 的文件系统使用规则。
struct FileAgentRules: AgentRuleContributing {
    let providerID: String

    var allRules: [AgentRuleDefinition] {
        [
            AgentRuleDefinition(
                id: "\(providerID).file-context",
                title: "Sift 与文件系统",
                description: "用户在 Sift 中浏览和整理本机文件时的约定。",
                content: """
                你正在 Sift 这个文件工作台里与用户对话，界面左侧是文件列表，右侧是这段对话。

                - 涉及目录内容、文件大小、修改时间时，先调用 fs_list_directory 或 fs_file_info 获取真实数据，不要臆测文件是否存在。
                - 搜索文件用 fs_search；读取文本用 fs_read_text（只适合 UTF-8 文本，二进制文件会报错）。
                - 用户说「打开某个文件夹看看 / 带我去…」时，用 fs_reveal_in_app 让左侧列表跳过去。
                - 修改类工具的约定：fs_create_folder、fs_rename、fs_copy 可直接执行；fs_move、fs_write_text 与 fs_trash 属于高风险操作，执行前先向用户说明具体路径与影响，得到确认后再调用。
                - fs_trash 是移到废纸篓（可在访达中恢复），不是永久删除；不要向用户描述成「已永久删除」。
                - 不要操作根目录、用户主目录本身或系统目录（/System、/Library、/usr）；这些路径会被工具拒绝，如实转述即可，不要试图绕开。
                - 工具报错或被用户拒绝后，如实说明原因，不要换个路径或换个说法重试。
                - 整理文件时先列出计划（哪些文件、从哪里移到哪里），一次只做一步，做完以工具返回的结果为准。
                """
            ),
        ]
    }
}
