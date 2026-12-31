import Foundation

struct SchoolService: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var summary: String
    var url: String
    /// 学校标的打开方式：websso、proxy、lightapp、native 等。
    var kind: String
    var iconURL: String?

    var canOpen: Bool { url.hasPrefix("http") }

    static let baths = SchoolService(id: "idut.baths", name: "浴室空位", summary: "洗浴位置空余情况、营业状态和常用浴室", url: "", kind: "native")

    var isBathQuery: Bool {
        if id == Self.baths.id || ["公寓浴室智能水控", "浴室空位", "洗浴位置空余情况", "洗浴空位查询"].contains(name) { return true }
        return URL(string: url).map(Self.isBathPage) == true
    }

    static func isBathPage(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "card.m.dlut.edu.cn" && url.path == "/waterpage/openMBathroomDevice"
    }

    /// 学校的网页入口要带上当前令牌才能免登录。
    /// 规则移植自 my-dut（GPL-3.0）的 data/SportsPlatform.kt。
    func signedURL(verify: String?) -> String {
        guard let verify, !verify.isEmpty else { return url }
        switch kind.lowercased() {
        case "websso": return FormEncoding.append([("ip", "service.m.dlut.edu.cn"), ("verify", verify)], to: url)
        case "proxy": return FormEncoding.append([("token", verify)], to: url)
        default: return url
        }
    }

    /// 解析一页学校服务。返回条目和总数。
    static func parsePage(_ root: JSON) -> (services: [SchoolService], total: Int?) {
        let data = root["data"].object != nil ? root["data"] : root
        let list = data["list_data"].array ?? data["list"].array ?? data["apps"].array ?? []
        let services = list.compactMap { item -> SchoolService? in
            guard let name = item.firstString("app_name", "name") else { return nil }
            let url = item.firstString("url", "card_url") ?? ""
            return SchoolService(
                id: item["app_id"].string ?? "\(name)|\(url)",
                name: name,
                summary: item["describe"].string ?? "",
                url: url,
                kind: item["type"].string ?? "",
                iconURL: item["icon"].string.map(absoluteIcon)
            )
        }
        return (services, data["total"].int)
    }

    private static func absoluteIcon(_ raw: String) -> String {
        if raw.hasPrefix("http://") || raw.hasPrefix("https://") { return raw }
        if raw.hasPrefix("//") { return "https:" + raw }
        return "https://store.m.dlut.edu.cn/" + raw.drop { $0 == "/" }
    }
}

/// 服务分类。学校只给名字，所以按名字里的关键词归类。
enum ServiceCategory: String, CaseIterable, Identifiable, Sendable {
    case study = "学习"
    case library = "图书馆"
    case life = "生活"
    case sport = "体育"
    case office = "办事"
    case other = "更多"

    var id: String { rawValue }

    private var keywords: [String] {
        switch self {
        case .study: ["教务", "成绩", "课", "考试", "选课", "培养", "学习", "教学", "实验", "英语", "学分", "竞赛", "科研", "论文", "研究生", "慕课"]
        case .library: ["图书", "借阅", "座位", "阅览", "文献", "馆藏"]
        case .life: ["卡", "充值", "缴费", "网络", "网费", "宿舍", "公寓", "电费", "水", "食堂", "餐", "班车", "校车", "地图", "医", "快递", "洗衣", "报修", "维修", "失物", "招领"]
        case .sport: ["体育", "体质", "健身", "运动", "跑", "球", "场馆", "游泳"]
        case .office: ["办事", "审批", "申请", "学工", "证明", "流程", "服务大厅", "请假", "报销", "财务", "资产", "会议", "邮箱", "活动", "志愿", "团", "就业", "招聘", "奖", "助"]
        case .other: []
        }
    }

    static func of(_ service: SchoolService) -> ServiceCategory {
        if service.isBathQuery { return .life }
        // 图书馆和体育的关键词更具体，先判断。
        let order: [ServiceCategory] = [.library, .sport, .study, .office, .life]
        return order.first { category in category.keywords.contains { service.name.contains($0) } } ?? .other
    }
}

/// 学校服务里默认放到首页的几个，按名字匹配。
enum DefaultPins {
    static let names = ["智慧学工", "办事大厅", "成绩查询", "图书借阅", "智慧图书馆", "活动报名", "大工教务", "体质"]

    static func pick(from services: [SchoolService]) -> [String] {
        var ids: [String] = []
        for name in names {
            let hit = services.first { $0.name == name && $0.canOpen }
                ?? services.first { $0.name.contains(name) && $0.canOpen }
            if let hit, !ids.contains(hit.id) { ids.append(hit.id) }
        }
        return ids
    }
}
