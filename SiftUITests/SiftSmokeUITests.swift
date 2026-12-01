import XCTest

/// 冒烟测试：App 启动后应直接进入文件工作台，Rail 侧栏显示「位置」列表。
final class SiftSmokeUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testLaunchShowsFileWorkbench() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(
            app.staticTexts["位置"].waitForExistence(timeout: 60),
            "启动后应直接进入文件工作台，Rail 侧栏显示位置列表。\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.buttons["sift.file.location.个人"].waitForExistence(timeout: 10)
                || app.buttons["sift.file.location.根目录"].waitForExistence(timeout: 5),
            "侧栏应列出常用位置。\n\(app.debugDescription)"
        )
        let fileControls = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'sift.file.'"))
        XCTAssertTrue(fileControls.count > 0, "主内容区应挂载文件工作台。\n\(app.debugDescription)")
    }
}
