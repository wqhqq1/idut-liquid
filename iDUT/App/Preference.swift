import SwiftUI

/// 设置项的存储名。启动参数里写同名的值可以临时覆盖，自动截图就是这样切换页面的。
enum Preference {
    static let appearance = "appearance"
    static let showWeekend = "showWeekend"
    static let timetableAsList = "timetableAsList"
    static let pinned = "pinnedServices"
    static let quickActions = "quickActions"
    static let homeActions = "homeActions"
    static let homeCards = "homeCards"
    static let addedTrends = "addedTrends"
    static let homeMetric = "homeMetric"
    static let lastSkyTime = "lastSkyTime"
    /// 已经替用户补过电费的卡片和按钮，移走以后不再补。
    static let addedElectricity = "addedElectricity"
    static let lowLimits = "lowLimits"
    static let notifiesLow = "notifiesLow"
    static let notifiesSpending = "notifiesSpending"
    static let alwaysShowsLockBalance = "alwaysShowsLockBalance"
    static let payWay = "payWay"
    static let networkPayWay = "networkPayWay"
    static let electricPayWay = "electricPayWay"
    static let remindsExams = "remindsExams"
    static let examReminders = "examReminders"
    static let clientID = "clientID"
    static let showsClassIsland = "showsClassIsland"
    static let classIslandMinutes = "classIslandMinutes"
    /// 已经排过的课，用来认出哪些是用户自己划掉的。
    static let classIslandPlanned = "classIslandPlanned"
    /// 直接打开加课程的页面。
    static let startCourseEditor = "startCourseEditor"
    /// now 马上上岛，later 几秒后上岛。
    static let startClassTrial = "startClassTrial"
    /// 接在测试课名后面的字，用来看长课名怎么排。
    static let startClassName = "startClassName"
    static let demo = "demo"
    static let demoNow = "demoNow"
    static let startTab = "startTab"
    static let startPage = "startPage"
    static let startSignIn = "startSignIn"
    /// 打开一个假的登录页，用来检查登录过期后会不会自己换新再打开。
    static let startExpiredWeb = "startExpiredWeb"
    static let startWaterCode = "startWaterCode"
    /// 打开几秒后收掉用水码，用来检查小组件的按钮会不会变回来。
    static let startWaterEnd = "startWaterEnd"
    /// 应用收掉过的用水码。
    static let closedWaterCodes = "closedWaterCodes"
    /// panel 展开筛选，range 直接筛出上周。
    static let startTradeFilter = "startTradeFilter"
    static let startTradeDetail = "startTradeDetail"
    static let startSheet = "startSheet"
    /// 充值停在等人付款的样子，付款码停在刚刷成功的样子。
    static let startPaying = "startPaying"
    static let recordsPages = "recordsPages"
    /// 一打开充值就把键盘叫出来。
    static let startTyping = "startTyping"
    /// 停在正在读取的样子。
    static let startLoading = "startLoading"
    /// 弹窗一打开就是展开的样子。
    static let startExpanded = "startExpanded"
    static let startAtBottom = "startAtBottom"
    /// network 或 balance，在小组件页面最上面多放几种按钮的排法。
    static let startWidgetButtons = "startWidgetButtons"
    /// 演示时给付款方式配上随手画的图，用来检查学校的图放进去的样子。
    static let startWayIcons = "startWayIcons"
    /// 演示充值没到开放时间的样子。
    static let startClosed = "startClosed"
    /// 写弹窗的名字，打开几秒后自己点开那个按钮，用来检查变形动画。
    static let startMorph = "startMorph"
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// 应用里的“现在”。演示和截图时可以固定到某个时间，平时就是系统时间。
enum AppClock {
    #if DEBUG
    // 模拟器退后台后快进，不改设备时间，也不把快进量写到下一次启动。
    private(set) static var skipped: TimeInterval = 0
    static func simulateBreak() {
        if UserDefaults.standard.bool(forKey: Preference.demo) {
            skipped += UserDefaults.standard.double(forKey: "skipBackgroundHours") * 3600
        }
    }
    private static var offset: TimeInterval { baseOffset + skipped }
    #else
    private static var offset: TimeInterval { baseOffset }
    #endif

    private static let baseOffset: TimeInterval = {
        guard let text = UserDefaults.standard.string(forKey: Preference.demoNow) else { return 0 }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = SchoolCalendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: text)?.timeIntervalSinceNow ?? 0
    }()

    static var now: Date { adjust(Date()) }

    static func adjust(_ date: Date) -> Date { date.addingTimeInterval(offset) }

    /// 交给系统的时间要换回真实时间。
    static func systemDate(for date: Date) -> Date { date.addingTimeInterval(-offset) }
}
