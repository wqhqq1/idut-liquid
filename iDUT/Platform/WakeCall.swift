import ActivityKit
import Foundation

/// 到点把睡着的应用叫醒，收掉下课了的灵动岛。
///
/// 实时活动只能定时开始，不能定时结束，系统也不会为此叫醒应用。所以每节课排两个推迟开始的后台下载，
/// 一个在上课时，一个在下课后。系统在它开始前会先问应用一声，应用趁这时更新或收掉灵动岛，再把下载取消，不会真的去下载。
final class WakeCall: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = WakeCall()

    /// 系统为了这件事启动应用时给的回执，收拾完要还回去。
    @MainActor var finish: (() -> Void)?

    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: "local.idut.liquid.wake")
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    /// 应用每次启动都要重新接上，否则收不到通知。
    func connect() { _ = session }

    /// 只为这几节课叫醒，多的取消，缺的补上。
    func set(_ alerts: [ClassAlert]) async {
        var wanted = Set(alerts.flatMap(\.wakesAt).filter { $0 > .now }.map { Int($0.timeIntervalSince1970) })
        for task in await session.allTasks where task.state != .completed {
            if let time = task.taskDescription.flatMap({ Int($0) }), wanted.remove(time) != nil { continue }
            task.cancel()
        }
        guard let url = URL(string: "https://www.apple.com/robots.txt") else { return }
        for time in wanted {
            let task = session.downloadTask(with: url)
            task.earliestBeginDate = Date(timeIntervalSince1970: TimeInterval(time))
            task.taskDescription = String(time)
            task.resume()
            NSLog("idutprobe 约好 \(Date(timeIntervalSince1970: TimeInterval(time)))")
        }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willBeginDelayedRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLSession.DelayedRequestDisposition, URLRequest?) -> Void
    ) {
        NSLog("idutprobe 被叫醒了")
        Task {
            await tidy()
            completionHandler(.cancel, nil)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            await tidy()
            finish?()
            finish = nil
        }
    }

    /// 醒早了就等到下课满一分钟。系统只给半分钟左右，等不了更久。
    @MainActor
    private func tidy() async {
        await ClassIslandKeeper.tidy()
        let next = Activity<ClassAttributes>.activities.filter { $0.activityState != .pending }.map(\.attributes.alert.closesAt).filter { $0 > .now }.min()
        guard let wait = next?.timeIntervalSinceNow, wait < 25 else { return }
        try? await Task.sleep(for: .seconds(wait))
        await ClassIslandKeeper.tidy()
    }
}
