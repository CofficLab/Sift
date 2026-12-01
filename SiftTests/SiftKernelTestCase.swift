import KernelCore
import LumiFactory
import XCTest
@testable import Sift

/// 内核装配测试基类：数据根经 `SIFT_UI_TEST_DATA_ROOT` 隔离到临时目录
/// （DEBUG 生效），不触碰用户真实数据。
@MainActor
class SiftKernelTestCase: XCTestCase {
    private var dataRoot: URL!

    override func setUp() async throws {
        dataRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("SiftTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dataRoot, withIntermediateDirectories: true)
        setenv("SIFT_UI_TEST_DATA_ROOT", dataRoot.path, 1)
    }

    override func tearDown() async throws {
        unsetenv("SIFT_UI_TEST_DATA_ROOT")
        try? FileManager.default.removeItem(at: dataRoot)
        dataRoot = nil
    }

    /// 共享装配引擎解释 Sift 清单后的真实内核。
    func makeKernel() async throws -> KernelCoreContainer {
        try await KernelAssembler.makeKernel(manifest: SiftHostManifest.make())
    }
}