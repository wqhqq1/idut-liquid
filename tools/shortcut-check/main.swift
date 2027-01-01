import AppIntents

/// 用固定数据代替学校接口。和正式应用一样，模型只在第一次访问时创建。
@MainActor
final class AppModel {
    static let application = AppModel()
    var answer: Result<ShortcutRefresh.Output, SchoolError> = .success(.init(amount: "18.00", readTrades: true))

    func refreshWidgetsFromShortcut() async throws -> ShortcutRefresh.Output {
        try answer.get()
    }
}

@main
enum ShortcutCheck {
    @MainActor
    static func main() async throws {
        // 第一次运行前不创建应用界面，也不注册任何依赖。
        let first = try await RefreshWidgetsIntent().perform()
        precondition(first.value == "18.00")

        let model = AppModel.application
        model.answer = .success(.init(amount: "0.00", readTrades: false))
        let partial = try await RefreshWidgetsIntent().perform()
        precondition(partial.value == "0.00")

        for error in [SchoolError.needLogin("请先登录"), .network("暂时离线")] {
            model.answer = .failure(error)
            do {
                _ = try await RefreshWidgetsIntent().perform()
                preconditionFailure("读取失败时应返回具体错误")
            } catch let actual as SchoolError {
                precondition(actual == error)
            }
        }
        print("刷新小组件通过直接调用检查，涵盖首次启动、余额为零、登录失效和网络错误")
    }
}
