import XCTest
@testable import AppTool

final class NameRulesTests: XCTestCase {
    func testValidBusinessNames() {
        for name in ["checkout_start", "screen_view", "a", "step_3", String(repeating: "a", count: 64)] {
            XCTAssertTrue(NameRules.isValidBusiness(name), "\(name) 应合法")
        }
    }

    func testInvalidBusinessNames() {
        for name in [
            "",
            "Checkout",              // 大写
            "1_screen",              // 数字开头
            "checkout-start",        // 连字符
            "checkout start",        // 空格
            "$app_open",             // 系统事件，业务侧不允许
            String(repeating: "a", count: 65),
            "café",                  // 非 ASCII
        ] {
            XCTAssertFalse(NameRules.isValidBusiness(name), "\(name) 不该合法")
        }
    }

    func testScreenNameFromTypeName() {
        XCTAssertEqual(NameRules.screenName(fromType: "ProductListView"), "product_list")
        XCTAssertEqual(NameRules.screenName(fromType: "HomeView"), "home")
        XCTAssertEqual(NameRules.screenName(fromType: "AccountSettingsView"), "account_settings")
        XCTAssertEqual(NameRules.screenName(fromType: "Home"), "home", "没有 View 后缀也能处理")
        XCTAssertEqual(NameRules.screenName(fromType: "DetailView<Int>"), "detail", "泛型参数要剥掉")
        XCTAssertEqual(NameRules.screenName(fromType: "MyApp.HomeView"), "home", "模块前缀要去掉")
        XCTAssertEqual(NameRules.screenName(fromType: "View"), "unnamed", "空名要有兜底")
        XCTAssertTrue(NameRules.isValidBusiness(NameRules.screenName(fromType: "ProductListView")))
    }

    func testSystemNames() {
        XCTAssertTrue(NameRules.isValidSystem("$app_open"))
        XCTAssertTrue(NameRules.isValidSystem("$session_end"))
        XCTAssertFalse(NameRules.isValidSystem("app_open"), "系统事件必须 $ 开头")
        XCTAssertFalse(NameRules.isValidSystem("$AppOpen"))
        XCTAssertFalse(NameRules.isValidSystem("$" + String(repeating: "a", count: 33)))
    }
}
