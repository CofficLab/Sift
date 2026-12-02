import Sparkle

/// 应用级自动更新入口：持有 Sparkle 标准更新控制器，随应用启动后台检查。
/// 更新源与签名公钥在 Info.plist（SUFeedURL / SUPublicEDKey）声明；
/// 发布与签名流程见 scripts/release/README.md。
@MainActor
final class UpdateController {
    private let controller: SPUStandardUpdaterController

    /// 本地 Debug 构建使用 *.debug Bundle ID，不启动 Sparkle，
    /// 避免开发中的 App 被正式更新包原地替换。
    private static var allowsAppUpdates: Bool {
        Bundle.main.bundleIdentifier?.hasSuffix(".debug") != true
    }

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: Self.allowsAppUpdates,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    /// 「检查更新…」菜单项：用户主动触发，立即给出结果反馈。
    func checkForUpdates() {
        guard Self.allowsAppUpdates else { return }
        controller.updater.checkForUpdates()
    }
}