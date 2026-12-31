import Foundation

/// 学校查到的宿舍电表。
struct ElectricMeter: Equatable, Sendable {
    /// 电表号，充值时要带上。
    var number: String
    var room: String?
    var building: String?
    var left: String

    /// 没有绑定宿舍时学校给的是空的。楼和楼层不一定都有。
    init?(_ result: JSON) {
        guard let number = result["comAddress"].string, let left = result["remaining"].string else { return nil }
        (self.number, self.left) = (number, left)
        building = result["buildingName"].string ?? result["piplineName"].string
        let parts = [building, result["floorName"].string, result["roomName"].string].compactMap { $0 }
        room = parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// 电费。查电量和充值的请求都和学校的“电费充值”网页一致。
extension SchoolClient {
    /// 网页里每个校区还带着另一个编号。
    private static let areas = ["E002": "01", "E001": "03", "E003": "02"]
    private static let noRoom = SchoolError.unavailable("未查到绑定的宿舍，请在网页版选择房间，或联系宿管绑定")

    func electricMeter(of holder: String, in campus: String) async throws -> ElectricMeter? {
        ElectricMeter(try await askCard("/business/queryEleInfoByIdserialNew", ["idserial": holder, "xqh": Self.areas[campus] ?? "", "factorycode": campus]))
    }

    /// 只要剩余电量。不知道是哪个校区时，先问上次选的，再把主校区和开发区各问一次。
    func electricity(in campus: String?, now: Date) async throws -> Electricity {
        guard let holder = session?.studentNumber else { throw SchoolError.needLogin("请先登录") }
        if let campus, let meter = try? await electricMeter(of: holder, in: campus) {
            return Electricity(left: meter.left, campus: campus, room: meter.room, readAt: now, building: meter.building)
        }
        let last = try? await askCard("/myaccount/querywechatUserLastInfo", ["idserial": holder])
        let (found, meter) = try await findMeter(of: holder, last: last?["elelastbind"].string.flatMap { JSON(text: $0) }?["factorycode"].string)
        return Electricity(left: meter.left, campus: found, room: meter.room, readAt: now, building: meter.building)
    }

    private func findMeter(of holder: String, last: String?) async throws -> (campus: String, meter: ElectricMeter) {
        let campuses = [last, "E002", "E001"].compactMap { $0 }
        var problem = Self.noRoom
        for (index, campus) in campuses.enumerated() where campuses.firstIndex(of: campus) == index {
            do {
                if let meter = try await electricMeter(of: holder, in: campus) { return (campus, meter) }
            } catch let error as SchoolError {
                // 学校说这个校区查不到，就换下一个；登录和网络的问题换了也没用。
                switch error {
                case .unavailable, .refused: problem = error
                default: throw error
                }
            }
        }
        throw problem
    }

    func electricityDesk() async throws -> RechargeDesk {
        var desk = try await cardPage(
            "/elepay/openElePay", [("displayflag", "1"), ("id", "30")], missing: "电费页面读取失败，请稍后重试或使用网页版", RechargeDesk.parseElectricity
        )
        let last = try? await askCard("/myaccount/querywechatUserLastInfo", ["idserial": desk.holder])
        if let last { desk.choose(last: last) }
        let (campus, meter) = try await findMeter(of: desk.holder, last: desk.campus)
        desk.campus = campus
        desk.fill(meter)
        return desk
    }

    /// 充电费。除了玉兰卡，都只是开单。用玉兰卡会立刻扣卡里的钱，要用户确认过再调用。
    func openElectricRecharge(_ amount: String, by way: PayWay, at desk: RechargeDesk) async throws -> RechargeOrder {
        guard let campus = desk.campus, let meter = desk.meter else { throw SchoolError.unavailable("请先选择校区") }
        // 盘锦一间宿舍有两块表，要在网页里自己选。
        guard campus != "E003" else { throw SchoolError.unavailable("盘锦校区需要选择房间，请使用网页版充值") }
        let params = [
            "txamt": amount, "payWay": way.code(for: .electricity), "idserial": desk.holder, "factorycode": campus,
            // 学校查得到电表时，网页上的房间那栏空着，发的就是这几个字。
            "payorderno": "", "roomid": "请选择房间", "comAddress": meter
        ]
        let isNew = ["isnewfactory": 1]
        switch way {
        case .wechat:
            let result = try await askCard("/wxpay/consumeFromWxToEle", params.merging(["tradetype": "WAP"]) { $1 }, numbers: isNew.merging(["type": 0]) { $1 })
            guard let address = result["mweb_url"].string.flatMap(URL.init(string:)), address.scheme == "https" else { throw Self.noOrder }
            return order(way, amount, .address(address), result)
        case .alipay, .unionPay:
            let result = try await askCard(way == .alipay ? "/elepay/transferFromAlipay2Ele" : "/elepay/transferFromUnionPayEle", params, numbers: isNew)
            guard let page = result["htmlpost"].string else { throw Self.noOrder }
            return order(way, amount, .page(page), result)
        case .ccb:
            // 表单里没有的几栏，网页写的就是 undefined。
            let blanks = ["buildingid": "undefined", "floorid": "undefined", "schoolid": "undefined", "isnewfactory": "1"]
            return RechargeOrder(way: way, amount: amount, door: .page(try await form("/elepay/transferFromCcb2Ele", params.merging(blanks) { $1 })))
        case .campusCard:
            let reply = try await askCardOnce("/elepay/consumeFromYktToEle", params.merging(["paytxamt": amount, "txdate": ""]) { $1 }, numbers: isNew)
            return RechargeOrder(way: way, amount: amount, door: reply == nil ? .unknown : .paid)
        }
    }
}
