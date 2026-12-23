import Foundation

/// 到点把睡着的应用叫醒，收掉下课了的灵动岛。
///
/// 应用没开着时，下课一分钟后的那个实时活动会启动它；应用留在内存里睡着时，系统不会因为实时活动把它叫醒，
/// 所以再排一个推迟到那时才开始的后台下载。它一到开始的时候就取消，不会真的去下载。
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

    /// 只留这几个时间，多的取消，缺的补上。
    func set(_ dates: [Date]) async {
        var wanted = Set(dates.filter { $0 > .now }.map { Int($0.timeIntervalSince1970) })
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
        }
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willBeginDelayedRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLSession.DelayedRequestDisposition, URLRequest?) -> Void
    ) {
        NSLog("idutprobe 被叫醒了")
        Task {
            await ClassIslandKeeper.tidy()
            completionHandler(.cancel, nil)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        NSLog("idutprobe 后台下载收尾")
        Task { @MainActor in
            await ClassIslandKeeper.tidy()
            finish?()
            finish = nil
        }
    }
}
