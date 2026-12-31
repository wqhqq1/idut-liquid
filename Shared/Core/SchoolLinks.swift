import Foundation

/// 学校网页入口。地址取自 my-dut（GPL-3.0）的 data/ModuleCatalog.kt。
enum SchoolLinks {
    static let api = "https://service.m.dlut.edu.cn/whistlenew/index.php"
    static let cardBalance = "https://lightapp.m.dlut.edu.cn/api/library/library/ecard"

    static let academicBase = "http://jxgl.dlut.edu.cn/student"
    static let courseTable = academicBase + "/for-std/course-table"
    static let examArrange = academicBase + "/for-std/exam-arrange"
    static let gradeSheet = academicBase + "/for-std/grade/sheet"
    static let academicLogin = academicBase + "/ucas-sso/login"

    static let cardHome = "https://api.m.dlut.edu.cn/oauth/authorize"
        + "?client_id=19b32196decf419a"
        + "&redirect_uri=https%3A%2F%2Fcard.m.dlut.edu.cn%2Fhomerj%2FopenRjOAuthPage"
        + "&response_type=code&scope=base_api&state=weishao"

    static let networkHelp = "https://api.m.dlut.edu.cn/oauth/authorize?client_id=9qXqHnRQuhhViycC"
        + "&redirect_uri=https%3a%2f%2flightapp.m.dlut.edu.cn%2fcheck%2fnethelp"
        + "&response_type=code&scope=base_api&state=dlut"

    static let campusMap = "https://webvpn.dlut.edu.cn/http/"
        + "57787a7876706e323032336b6579402475191256f80f865ae449fe2ddfb88b"

    /// 卡系统的子页面要先登录首页，再从首页里找带参数的真实入口。
    enum CardPage: String, Sendable {
        case recharge = "openCardPayNew"
        case autoRecharge
        case transactions = "openQueryCardSelfTrade"
        case payCode = "openVirtualcard"
        case waterCode = "boilingWater"
        case baths = "openMBathroomDevice"
        case netPay = "openNetPay"
        case electricity = "openElePay"
    }
}
