import XCTest
@testable import Core

/// 付款码和充值。网页的写法照诊断记录，里面的数值都是编的。
final class PayTests: XCTestCase {
    let card = FakeCard(), store = MemoryStore()
    let codePage = """
    <body class="qrcode-bdbg"><input type="hidden" id="openid" value="OPEN/ID+1="/> <script>var a = '支付成功';</script>
    <div class="code"><img id="qrcode" onclick="refreshPaycode();" src="data:image/png;base64,aGVs\r\nbG8g\nd29y bGQ="></div>
    <input type="hidden" id="code" value="ABCDEF0123456789ABCDEF0123456789"/> <input type="hidden" id="idserial" value="S"/></body>
    """
    let rechargePage = """
    <body><input type="hidden" id="openid" value="OPEN/ID+1="/>
    <button class="btn-toggle active" value="10" id="price20" onclick="checkprice(this.id)">10元</button> <button class="btn-toggle" value="300">300元</button>
    <button class="btn-toggle" value="0" id="pricediy">自定义</button> <button class="btn-toggle2" value="0" id="autorecharge">自动充值</button>
    <input type="radio" class="fr" id="pay6" name="payWay" value="05"> <input type="radio" id="pay4" name="payWay" value="4"> <input type="radio" id="pay1" name="payWay" value="1">
    <input type="hidden" id="idserial" name="idserial" value="2099&amp;1"/></body>
    """

    private func signedIn() async throws -> SchoolClient {
        let client = SchoolClient(transport: card, store: store, encryptor: FakeEncryptor(),
                                  device: DeviceProfile(clientID: "C", systemVersion: "27.3", model: "iPhone"), cardCipher: ReversingCipher())
        _ = try await client.login(studentNumber: "S", password: "pw", remember: false)
        return client
    }

    // 合成数据只覆盖能直接读取的结构。网页改版时应改走列表读取，不能误报满员。
    func testBathQueryDoesNotApplyForWaterCode() async throws {
        card.replies["/bathroom/getBathroomInfo"] = #"{"success":true,"resultData":{"data":[{"areacode":"001","areaname":"西山公寓"},{"areacode":"002","areaname":"北山公寓"}]}}"#
        card.replies["/bathroom/getBuildBathroom"] = #"{"success":true,"data":[{"bathroomname":"北山1舍浴室","areacode":"002","status":"营业中","freeNum":"0","total":20}]}"#
        let client = try await signedIn()
        let report = try await client.bathReport(areaID: "002", room: "西山1舍", campus: nil)
        XCTAssertEqual(report?.area.name, "北山公寓")
        XCTAssertEqual(report?.halls.first?.available, 0)
        XCTAssertEqual(card.sent.last?.body["areacode"].string, "002")
        XCTAssertFalse(card.log.contains { $0.contains("orderBathroom") || $0.contains("getOrderList") })
        let unknown = try await client.bathReport(areaID: "001", room: "", campus: nil)
        XCTAssertNil(unknown, "不能把北山的读数算给西山")
    }

    func testReadsPayCodeAndItsOutcome() async throws {
        card.pages["/virtualcard/openVirtualcard"] = codePage
        card.replies["/virtualcard/queryOrderStatus"] = #"{"message":"成功","resultData":{"paytime":"2026-12-23 07:32:38","message":"支付失败，付款码未使用","status":"5"},"success":true}"#
        let client = try await signedIn()
        let code = try await client.payCode()
        XCTAssertEqual(code, PayCode(id: "ABCDEF0123456789ABCDEF0123456789", image: Data("hello world".utf8)))
        XCTAssertEqual(card.sent.last?.body["query"].string, "openid=OPEN%2FID%2B1%3D&displayflag=1&id=19")
        let waiting = try await client.outcome(of: code)
        XCTAssertFalse(waiting.isUsed); XCTAssertFalse(waiting.isPaid)
        XCTAssertEqual(card.sent.last?.body["paycode"].string, code.id)
        card.replies["/virtualcard/queryOrderStatus"] = #"{"success":true,"resultData":{"message":"支付成功","status":"1"}}"#
        let paid = try await client.outcome(of: code)
        XCTAssertTrue(paid.isUsed && paid.isPaid)
        XCTAssertEqual(PayOutcome.parse(JSON(["status": "2", "message": "余额不足"])), PayOutcome(isUsed: true, isPaid: false, message: "余额不足"))
        XCTAssertFalse(PayOutcome.parse(JSON(nil)).isUsed)
        XCTAssertFalse(PayOutcome.parse(JSON(["status": "2", "message": "支付处理中"])).isUsed)
    }

    func testPayCodeEntersAgainWhenPassExpires() async throws {
        card.pages["/virtualcard/openVirtualcard"] = "<html>登录</html>"
        let client = try await signedIn()
        do { _ = try await client.payCode(); XCTFail() }
        catch { guard case .needLogin = error as? SchoolError else { return XCTFail("\(error)") } }
        XCTAssertGreaterThan(card.log.filter { $0 == "GET /homerj/openHomePage" }.count, 1)
        card.pages["/virtualcard/openVirtualcard"] = #"<input id="openid" value="OPEN/ID+1=">维护中"#
        do { _ = try await client.payCode(); XCTFail() }
        catch { guard case .unavailable = error as? SchoolError else { return XCTFail("\(error)") } }
    }

    func testReadsRechargePage() async throws {
        card.pages["/cardpay/openCardPayNew"] = rechargePage
        let desk = try await signedIn().rechargeDesk()
        XCTAssertEqual(desk, RechargeDesk(holder: "2099&1", amounts: [10, 300], ways: [.wechat, .alipay, .unionPay]))
        XCTAssertNil(RechargeDesk.parse("<body></body>"))
        XCTAssertEqual(RechargeDesk.parse(#"<input name="idserial" value="1">"#)?.amounts, RechargeKind.card.usualAmounts)
    }

    /// 学校没到开放时间时给的网页，三种充值一样。
    let closedPage = """
    <html><head><title>不在缴费期间</title><style>.a{}</style></head><body><header>不在缴费期间</header><h1>不在缴费期间</h1>
    <ul><li><span>失败原因：</span><em>不在缴费期间，请稍后重试</em></li><li><span>开放时间：</span><em>01:00-23:50</em></li></ul><a>关闭</a></body></html>
    """

    func testSaysWhenRechargeIsClosed() async throws {
        let notice = ClosedNotice(reason: "不在缴费期间", hours: "01:00 至 23:50")
        let clock = Clock()
        clock.now = Fixture.date(2026, 12, 22, 0, 12)
        let client = SchoolClient(transport: card, store: store, encryptor: FakeEncryptor(), device: DeviceProfile(clientID: "C", systemVersion: "27.3", model: "iPhone"),
                                  cardCipher: ReversingCipher(), now: { clock.now })
        _ = try await client.login(studentNumber: "S", password: "pw", remember: true)
        func problem(_ kind: RechargeKind) async -> SchoolError? {
            do { _ = try await client.desk(kind); return nil } catch { return error as? SchoolError }
        }
        for path in ["/cardpay/openCardPayNew", "/netpay/openNetPay", "/elepay/openElePay"] { card.pages[path] = closedPage }
        for kind in RechargeKind.allCases {
            let found = await problem(kind)
            XCTAssertEqual(found, .closed(notice), "\(kind)")
        }
        XCTAssertEqual(SchoolError.closed(notice).message, "不在缴费期间，开放时间为 01:00 至 23:50")
        XCTAssertEqual(card.log.filter { $0 == "GET /homerj/openHomePage" }.count, 1, "没开放不是登录的问题，不用重新进")

        // 说明认不出来时，按平时的开放时间判断；开放的时候照旧说读取失败。
        card.pages["/cardpay/openCardPayNew"] = #"<input id="openid" value="OPEN/ID+1=">系统繁忙"#
        let atNight = await problem(.card)
        XCTAssertEqual(atNight, .closed(notice))
        clock.now = Fixture.date(2026, 12, 22, 9, 0)
        let byDay = await problem(.card)
        guard case .unavailable = byDay else { return XCTFail("\(String(describing: byDay))") }
        // 白天临时停办，也照学校写的说。
        card.pages["/netpay/openNetPay"] = closedPage
        let suspended = await problem(.network)
        XCTAssertEqual(suspended, .closed(notice))
        // 网页能打开，只是余额接口说没开放。
        card.pages["/netpay/openNetPay"] = networkPage
        card.replies["/channel/queryNetAccBalance"] = #"{"success":false,"message":"不在缴费期间，请稍后重试"}"#
        let refused = await problem(.network)
        XCTAssertEqual(refused, .closed(ClosedNotice(reason: "不在缴费期间")))
    }

    func testReadsClosedNotice() {
        XCTAssertEqual(ClosedNotice("失败原因:系统结算中&nbsp;开放时间: 1:00 ~ 22:50:00"), ClosedNotice(reason: "系统结算中", hours: "01:00 至 22:50"))
        XCTAssertEqual(ClosedNotice("不在服务时间内"), ClosedNotice(reason: "不在服务时间内"))
        for other in ["", "系统维护中", "失败原因：余额不足", "微信支付开放时间：01:00-23:50", rechargePage, networkPage] { XCTAssertNil(ClosedNotice(other), other) }
        // 银行的两种关得早。
        let late = Fixture.date(2026, 12, 25, 23, 0)
        XCTAssertEqual(PayWay.unionPay.closedNotice(at: late), "云闪付不在缴费期间，开放时间为 01:00 至 22:50")
        XCTAssertNil(PayWay.wechat.closedNotice(at: late)); XCTAssertNil(ClosedNotice.recharge(at: late))
        XCTAssertEqual(PayWay.wechat.closedNotice(at: Fixture.date(2026, 12, 25, 0, 12)), "微信支付不在缴费期间，开放时间为 01:00 至 23:50")
    }

    func testAmountFollowsSchoolRules() {
        for good in ["10", "0.01", "12.5", "12.50", "1000", " 20 "] { XCTAssertEqual(RechargeDesk.amount(good), good.trimmingCharacters(in: .whitespaces), good) }
        for bad in ["", "0", "0.00", "1000.01", "1001", "-5", "1e2", "10.555", "010", "10.", ".5", "十", "1,000", "10 0"] { XCTAssertNil(RechargeDesk.amount(bad), bad) }
    }

    func testOpensOrdersTheWayThePageDoes() async throws {
        card.replies["/wxpay/transferFromWx2Card"] = #"{"success":true,"message":"CORE10008","resultData":{"partnerjourno":"000111","mweb_url":"https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=wx1&package=2","returnurl":"AB+C/1="}}"#
        card.replies["/alipay/transferFromAlipay2Card"] = #"{"success":true,"resultData":{"partnerjourno":"000222","htmlpost":"<form></form><script>1</script>","returnurl":"R"}}"#
        card.replies["/alipay/transferFromUnionPayCard"] = #"{"success":false,"message":"不在缴费期间"}"#
        let client = try await signedIn()
        let wechat = try await client.openRecharge("10", by: .wechat, for: "2099")
        XCTAssertEqual(wechat.door, .address(URL(string: "https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=wx1&package=2")!))
        // type 是数字，不带引号，和网页发的一样。
        XCTAssertEqual(JSON.encode(card.sent.last!.body.raw!), #"{"idserial":"2099","openid":"OPEN/ID+1=","payWay":"1","tradetype":"WAP","txamt":"10","type":0}"#)
        let alipay = try await client.openRecharge("12.5", by: .alipay, for: "2099")
        XCTAssertEqual(alipay, RechargeOrder(way: .alipay, amount: "12.5", door: .page("<form></form><script>1</script>"), serial: "000222", returnURL: "R"))
        XCTAssertEqual(JSON.encode(card.sent.last!.body.raw!), #"{"idserial":"2099","openid":"OPEN/ID+1=","payWay":"4","txamt":"12.5"}"#)
        do { _ = try await client.openRecharge("10", by: .unionPay, for: "2099"); XCTFail() }
        catch { XCTAssertEqual(error as? SchoolError, .refused("不在缴费期间")) }
        let count = card.sent.count
        let bank = try await client.openRecharge("10", by: .ccb, for: "20\"99")
        guard case .page(let page) = bank.door else { return XCTFail() }
        XCTAssertTrue(page.contains(#"name="idserial" value="20&quot;99""#) && page.contains("/ccbpay/transferFromCcb2Card") && page.contains(#"name="openid" value="OPEN/ID+1=""#))
        XCTAssertEqual(card.sent.count, count, "建行这一步还没有向学校发请求")

        // 结果页不一定带通行证，不能因此当成登录过期。
        card.pages["/wxpay/queryWxWapPayStatus"] = "<body><p>支付成功</p></body>"
        let result = try await client.result(of: wechat)
        XCTAssertEqual(result, .paid)
        XCTAssertEqual(card.sent.last?.body["query"].string, "openid=OPEN%2FID%2B1%3D&partnerjourno=000111&returnurl=AB%2BC%2F1%3D")
        let unknown = try await client.result(of: bank)
        XCTAssertEqual(unknown, .pending(nil))
    }

    let networkPage = """
    <body class="bdbg"><input id="openid" value="OPEN/ID+1=" type="hidden"><select id="factorycode"><option value="">请选择校区</option>
    <option value="N001" schoolid="">凌水主校区</option> <option schoolid="" value="N002"> 开发区校区 </option><option value="N003">盘锦校区</option></select>
    <input placeholder="网费账号" id="idserial" value="2099" readonly="" type="text"> <input readonly="" type="number" value="88.80" id="balance">
    <input class="fr" id="pay6" name="pay" type="radio" value="05"><input checked="" id="pay2" name="pay" type="radio" value="2"> <input id="pay3" name="pay" type="radio" value="3">
    <input id="pay1" name="pay" type="radio" value="1"> <input id="pay4" name="pay" type="radio" value="4"><input id="departnameStr" value="某学院,开发区校区" type="hidden"></body>
    """

    func testReadsNetworkDesk() async throws {
        card.pages["/netpay/openNetPay"] = networkPage
        card.replies["/myaccount/querywechatUserLastInfo"] = #"{"success":true,"resultData":{"netlastbind":"{\"factorycode\":\"N001\"}","paylastbind":"{\"cardpayWay\":\"4\",\"netpayWay\":\"2\"}"}}"#
        card.replies["/channel/queryNetAccBalance"] = #"{"success":true,"message":"CORE10008","resultData":{"netaccbal":"36.5"}}"#
        let desk = try await signedIn().networkDesk()
        XCTAssertEqual(desk.campuses.map(\.name), ["凌水主校区", "开发区校区", "盘锦校区"])
        XCTAssertEqual([desk.holder, desk.campus, desk.balance], ["2099", "N001", "36.5"]); XCTAssertEqual(desk.lastWay, .campusCard)
        XCTAssertEqual(desk.ways, [.campusCard, .wechat, .alipay, .unionPay, .ccb]); XCTAssertEqual(desk.amounts.last, 100)
        XCTAssertEqual(JSON.encode(card.sent.last!.body.raw!), #"{"factorycode":"N001","netaccno":"2099","openid":"OPEN/ID+1="}"#)
        // 没有上次的记录时，按学校记的院系猜校区。
        XCTAssertEqual(RechargeDesk.parseNetwork(networkPage)?.campus, "N002"); XCTAssertNil(RechargeDesk.parseNetwork("<body></body>"))
        XCTAssertNil(RechargeDesk.amount("100.01", upTo: RechargeKind.network.largest)); XCTAssertEqual(RechargeDesk.amount("100", upTo: RechargeKind.network.largest), "100")
        for (yuan, fen) in ["36.5": "3650", "0.05": "5", "0.5": "50", "12": "1200", "12.": "1200", "7.129": "712", "0.00": "0", "0": "0", "": "0"] { XCTAssertEqual(RechargeDesk.fen(yuan), fen, yuan) }
    }

    /// 小组件只要余额：知道校区就直接问，不知道就先看上次选的。
    func testReadsNetworkFee() async throws {
        card.pages["/netpay/openNetPay"] = networkPage
        card.replies["/myaccount/querywechatUserLastInfo"] = #"{"success":true,"resultData":{"netlastbind":"{\"factorycode\":\"N003\"}"}}"#
        card.replies["/channel/queryNetAccBalance"] = #"{"success":true,"resultData":{"netaccbal":"36.50"}}"#
        let client = try await signedIn(), now = Fixture.date(2026, 12, 23, 10, 0)
        let first = try await client.networkFee(in: nil, now: now)
        XCTAssertEqual(first, NetworkFee(amount: "36.50", campus: "N003", readAt: now))
        let count = card.sent.count
        let second = try await client.networkFee(in: "N001", now: now)
        XCTAssertEqual(second.campus, "N001"); XCTAssertEqual(card.sent.count, count + 1)
        XCTAssertEqual(card.sent.last?.body["netaccno"].string, "S")
        // 新读到的留下，旧的不覆盖新的；上一版存下的内容里没有网费也读得出。
        let old = NetworkFee(amount: "1.00", campus: "N001", readAt: now.addingTimeInterval(-60))
        XCTAssertEqual(WidgetSnapshot(network: old).keepingNewer(from: WidgetSnapshot(network: first)).network, first)
        XCTAssertEqual(WidgetSnapshot(network: first).keepingNewer(from: WidgetSnapshot(network: old)).network, first)
    }

    // MARK: 付款方式的图标

    /// 写法照学校的网页：一行里先是标志，再是选中用的圆钮，云闪付的名字后面还跟着一张小图。
    func testReadsIconsOfPayWays() {
        func page(_ name: String, _ codes: [String]) -> String {
            let icons = ["05": "/images/ccbyl_icon_a.png", "1": "/images/wechat.png", "4": "https://card.m.dlut.edu.cn/images/alipay.png", "2": "images/ccb_icon.png", "3": "http://other.example/a.png"]
            return "<link href='/a.css'><input id=\"idserial\" value=\"2099\"><ul class=\"payment-method\">" + codes.map {
                """
                <li> <img class="fl" src="\(icons[$0]!)"> <div class="mode" style="background-image: url(&quot;/images/grey-no.png&quot;);"> <!--方式-->
                <label class="fl"><p>名字 <img src="/images/ccbyl_icon_b.png"></p></label> <input class="fr" name="\(name)" type="radio" value="\($0)"> </div> </li>
                """
            }.joined() + "</ul><ul><li><img src=\"/images/icon-tips.png\">提示</li></ul>"
        }
        let base = "https://card.m.dlut.edu.cn/images/"
        let card = RechargeDesk.parse(page("payWay", ["05", "2", "1", "4"]))
        XCTAssertEqual(card?.icons, [.unionPay: base + "ccbyl_icon_a.png", .ccb: base + "ccb_icon.png", .wechat: base + "wechat.png", .alipay: base + "alipay.png"])
        // 充网费和电费时编号的意思不一样：2 是玉兰卡，3 才是银行卡。不加密的地址不要。
        let network = RechargeDesk.parseNetwork(page("pay", ["2", "3", "1"]))
        XCTAssertEqual(network?.icons, [.campusCard: base + "ccb_icon.png", .wechat: base + "wechat.png"])
        XCTAssertEqual(network?.ways, [.campusCard, .wechat, .ccb])
        XCTAssertEqual(RechargeDesk.parse(rechargePage)?.icons, [:])
    }

    // MARK: 电费

    private let electricPage = """
    <body><input id="openid" type="hidden" value="OPEN/ID+1="><select id="factorycode"><option value="">请选择校区</option>
    <option value="E002" schoolid="">凌水主校区</option><option value="E001" schoolid="">开发区校区</option><option value="E003" schoolid="1">盘锦校区</option></select>
    <input id="idserial" type="hidden" value="2099"><input name="pay" value="05"><input name="pay" value="2"><input name="pay" value="3"><input name="pay" value="1"><input name="pay" value="4"></body>
    """
    private let meterReply = #"{"success":true,"message":"成功","resultData":{"comAddress":"000000000001","piplineName":"示例楼","roomName":"312","remaining":"64.80"}}"#

    func testReadsElectricityPage() async throws {
        card.pages["/elepay/openElePay"] = electricPage
        card.replies["/myaccount/querywechatUserLastInfo"] = #"{"success":true,"resultData":{"elelastbind":"{\"factorycode\":\"E002\"}","paylastbind":"{\"elepayWay\":\"2\"}"}}"#
        card.replies["/business/queryEleInfoByIdserialNew"] = meterReply
        let desk = try await signedIn().electricityDesk()
        XCTAssertEqual(desk.campuses.map(\.id), ["E002", "E001", "E003"]); XCTAssertEqual(desk.lastWay, .campusCard)
        XCTAssertEqual([desk.holder, desk.campus, desk.balance, desk.meter, desk.room], ["2099", "E002", "64.80", "000000000001", "示例楼 312"])
        XCTAssertEqual(desk.ways, [.campusCard, .wechat, .alipay, .unionPay, .ccb])
        XCTAssertEqual(JSON.encode(card.sent.last!.body.raw!), #"{"factorycode":"E002","idserial":"2099","openid":"OPEN/ID+1=","xqh":"01"}"#)
    }

    /// 小组件只要剩余电量：知道校区就只问一次；没有绑定宿舍时两个校区都问过再说查不到。
    func testReadsElectricityLeft() async throws {
        card.replies["/myaccount/querywechatUserLastInfo"] = #"{"success":true,"resultData":{}}"#
        card.replies["/business/queryEleInfoByIdserialNew"] = meterReply
        let client = try await signedIn(), now = Fixture.date(2026, 12, 23, 15, 0)
        let first = try await client.electricity(in: nil, now: now)
        XCTAssertEqual(first, Electricity(left: "64.80", campus: "E002", room: "示例楼 312", readAt: now, building: "示例楼"))
        let count = card.sent.count
        _ = try await client.electricity(in: "E002", now: now)
        XCTAssertEqual(card.sent.count, count + 1)
        card.replies["/business/queryEleInfoByIdserialNew"] = #"{"success":true,"resultData":{}}"#
        do { _ = try await client.electricity(in: nil, now: now); XCTFail("没有绑定宿舍不能当成 0 度") } catch SchoolError.unavailable(let text) { XCTAssertTrue(text.contains("宿舍")) }
        XCTAssertEqual(card.sent.suffix(2).map { $0.body["factorycode"].string }, ["E002", "E001"])
        let old = Electricity(left: "1", campus: "E002", readAt: now.addingTimeInterval(-60))
        XCTAssertEqual(WidgetSnapshot(electricity: old).keepingNewer(from: WidgetSnapshot(electricity: first)).electricity, first)
    }

    func testOpensElectricityOrdersTheWayThePageDoes() async throws {
        card.replies["/wxpay/consumeFromWxToEle"] = #"{"success":true,"resultData":{"partnerjourno":"000333","mweb_url":"https://wx.tenpay.com/a?b=1","returnurl":"R="}}"#
        card.replies["/elepay/transferFromAlipay2Ele"] = #"{"success":true,"resultData":{"partnerjourno":"000444","htmlpost":"<form></form>","returnurl":"R"}}"#
        card.replies["/elepay/consumeFromYktToEle"] = #"{"success":true,"message":"成功","resultData":null}"#
        let client = try await signedIn()
        var desk = RechargeDesk(kind: .electricity, holder: "2099")
        do { _ = try await client.openElectricRecharge("20", by: .wechat, at: desk); XCTFail("没查到电表不能开单") } catch {}
        (desk.campus, desk.balance, desk.meter) = ("E002", "64.80", "000000000001")
        let wechat = try await client.openElectricRecharge("20", by: .wechat, at: desk)
        XCTAssertEqual(wechat, RechargeOrder(way: .wechat, amount: "20", door: .address(URL(string: "https://wx.tenpay.com/a?b=1")!), serial: "000333", returnURL: "R="))
        XCTAssertEqual(
            JSON.encode(card.sent.last!.body.raw!),
            #"{"comAddress":"000000000001","factorycode":"E002","idserial":"2099","isnewfactory":1,"openid":"OPEN/ID+1=","payorderno":"","payWay":"1","roomid":"请选择房间","tradetype":"WAP","txamt":"20","type":0}"#
        )
        let alipay = try await client.openElectricRecharge("20", by: .alipay, at: desk)
        XCTAssertEqual(alipay.door, .page("<form></form>")); XCTAssertEqual(card.sent.last?.body["payWay"].string, "4")
        // 用玉兰卡是当场扣钱，只发一次。
        let count = card.sent.count
        let paid = try await client.openElectricRecharge("20", by: .campusCard, at: desk)
        XCTAssertEqual(paid.door, .paid); XCTAssertEqual(card.sent.count, count + 1)
        XCTAssertEqual(
            JSON.encode(card.sent.last!.body.raw!),
            #"{"comAddress":"000000000001","factorycode":"E002","idserial":"2099","isnewfactory":1,"openid":"OPEN/ID+1=","payorderno":"","paytxamt":"20","payWay":"2","roomid":"请选择房间","txamt":"20","txdate":""}"#
        )
        let bank = try await client.openElectricRecharge("20", by: .ccb, at: desk)
        guard case .page(let form) = bank.door else { return XCTFail("建行要给一段表单") }
        XCTAssertTrue(form.contains("/elepay/transferFromCcb2Ele") && form.contains(#"name="payWay" value="3""#) && form.contains(#"name="isnewfactory" value="1""#))
        desk.campus = "E003"
        do { _ = try await client.openElectricRecharge("20", by: .wechat, at: desk); XCTFail("盘锦要在网页里选房间") } catch {}
    }

    func testOpensNetworkOrdersTheWayThePageDoes() async throws {
        card.replies["/wxpay/consumeFromWxToNet"] = #"{"success":true,"resultData":{"partnerjourno":"000333","mweb_url":"https://wx.tenpay.com/a?b=1","returnurl":"R="}}"#
        card.replies["/netpay/transferFromAlipay2Net"] = #"{"success":true,"resultData":{"partnerjourno":"000444","htmlpost":"<form></form>","returnurl":"R"}}"#
        let client = try await signedIn()
        var desk = RechargeDesk(kind: .network, holder: "2099")
        do { _ = try await client.openNetworkRecharge("20", by: .wechat, at: desk); XCTFail("没选校区不能开单") } catch {}
        (desk.campus, desk.balance) = ("N001", "36.50")
        let wechat = try await client.openNetworkRecharge("20", by: .wechat, at: desk)
        XCTAssertEqual(wechat, RechargeOrder(way: .wechat, amount: "20", door: .address(URL(string: "https://wx.tenpay.com/a?b=1")!), serial: "000333", returnURL: "R="))
        XCTAssertEqual(
            JSON.encode(card.sent.last!.body.raw!),
            #"{"factorycode":"N001","idserial":"2099","netbalance":"3650","openid":"OPEN/ID+1=","payorderno":"","payWay":"1","tradetype":"WAP","txamt":"20","type":0}"#
        )
        let alipay = try await client.openNetworkRecharge("20", by: .alipay, at: desk)
        XCTAssertEqual(alipay.serial, "000444")
        let bank = try await client.openNetworkRecharge("20", by: .ccb, at: desk)
        guard case .page(let page) = bank.door else { return XCTFail() }
        XCTAssertTrue(page.contains("/netpay/transferFromCcb2Net") && page.contains(#"name="payWay" value="3""#) && page.contains(#"name="netbalance" value="3650""#))
    }

    /// 用玉兰卡付会当场扣钱，出什么错都不能再发一次。
    func testPaysFromCardOnlyOnce() async throws {
        let path = "/netpay/consumeFromYktToNet", client = try await signedIn()
        var desk = RechargeDesk(kind: .network, holder: "2099")
        (desk.campus, desk.balance) = ("N001", "0.5")
        func sent() -> Int { card.log.filter { $0 == "POST " + path }.count }

        card.replies[path] = #"{"success":true,"message":"CORE10008","resultData":null}"#
        let paid = try await client.openNetworkRecharge("20", by: .campusCard, at: desk)
        XCTAssertEqual(paid.door, .paid); XCTAssertEqual(sent(), 1)
        XCTAssertEqual(
            JSON.encode(card.sent.last!.body.raw!),
            #"{"factorycode":"N001","idserial":"2099","netbalance":"50","openid":"OPEN/ID+1=","partnerjourno":"","payorderno":"","paytxamt":"20","payWay":"2","txamt":"20","txdate":""}"#
        )
        card.replies[path] = #"{"success":false,"message":"余额不足"}"#
        do { _ = try await client.openNetworkRecharge("20", by: .campusCard, at: desk); XCTFail() }
        catch { XCTAssertEqual(error as? SchoolError, .refused("余额不足")) }
        XCTAssertEqual(sent(), 2)
        card.replies[path] = "<html>登录</html>"
        let unknown = try await client.openNetworkRecharge("20", by: .campusCard, at: desk)
        XCTAssertEqual(unknown.door, .unknown); XCTAssertEqual(sent(), 3, "没有明确的答复也不重发")
    }

    func testReadsPaymentResult() {
        let waiting = """
        <body><script>mh_dialogShow('支付成功!')</script><!-- 支付成功 --><div class="result"><p class="c4">支付订单查询中</p></div>
        <div class="bdba"><p class="fl c2">失败原因：</p> <p class="fr" id="message">支付订单查询中</p></div></body>
        """
        XCTAssertEqual(RechargeResult.parse(waiting), .pending("支付订单查询中"))
        XCTAssertEqual(RechargeResult.parse("<p>充值成功</p>"), .paid)
        XCTAssertEqual(RechargeResult.parse(""), .pending(nil))
        XCTAssertEqual(RechargeResult.parse("<p>支付订单查询中</p><p>支付成功后请返回</p>"), .pending(nil))
    }

    func testAlipayReturnsToThisApp() {
        let raw = "alipay://alipayclient/?%7B%22requestType%22%3A%22SafePay%22%2C%22fromAppUrlScheme%22%3A%22alipays%22%2C%22dataString%22%3A%22a%3D%5C%221%5C%22%22%7D"
        XCTAssertEqual(PaymentApp.address(URL(string: raw)!, returningTo: "idut").absoluteString, raw.replacingOccurrences(of: "%22alipays%22", with: "%22idut%22"))
        // 新版支付宝的地址里还有第二处。
        let new = raw.replacingOccurrences(of: "%22%7D", with: "%22%2C%22h5FromAppUrlScheme%22%3A%22https%22%2C%22sourceSceneType%22%3A%22h5Route%22%7D")
        let changed = PaymentApp.address(URL(string: new)!, returningTo: "idut").absoluteString
        XCTAssertTrue(changed.contains("%22fromAppUrlScheme%22%3A%22idut%22")); XCTAssertTrue(changed.contains("%22h5FromAppUrlScheme%22%3A%22idut%22"))
        XCTAssertTrue(changed.contains("%22sourceSceneType%22%3A%22h5Route%22"))
        let wechat = URL(string: "weixin://wap/pay?prepayid%3D1&package=2")!
        XCTAssertEqual(PaymentApp.address(wechat, returningTo: "idut"), wechat)
    }

    func testWechatReturnsToThisApp() {
        let raw = "https://wx.tenpay.com/cgi-bin/mmpayweb-bin/checkmweb?prepay_id=wx1&ct=17&sign=a%2Bb%3D&package=3"
        let back = "&redirect_url=card.m.dlut.edu.cn%3A%2F%2Fwxpay%2F"
        XCTAssertEqual(PaymentApp.returning(URL(string: raw)!).absoluteString, raw + back)
        XCTAssertEqual(PaymentApp.returning(URL(string: raw + "&redirect_url=https%3A%2F%2Fcard.m.dlut.edu.cn%2Fa")!).absoluteString, raw + back)
        XCTAssertEqual(PaymentApp.returning(PaymentApp.returning(URL(string: raw)!)).absoluteString, raw + back)
        for text in ["card.m.dlut.edu.cn://wxpay/", "CARD.m.dlut.edu.cn://", "idut://safepay/?%7B%7D", "idut://"] {
            XCTAssertTrue(PaymentApp.isReturn(URL(string: text)!), text)
        }
        for text in ["idut://card", "idut://paycode", "https://card.m.dlut.edu.cn/", "weixin://wap/pay"] {
            XCTAssertFalse(PaymentApp.isReturn(URL(string: text)!), text)
        }
    }

    func testPaymentHours() {
        func at(_ hour: Int, _ minute: Int) -> Date { Fixture.date(2026, 12, 23, hour, minute) }
        XCTAssertNotNil(PayWay.wechat.closedNotice(at: at(0, 59))); XCTAssertNil(PayWay.wechat.closedNotice(at: at(1, 0)))
        XCTAssertNil(PayWay.wechat.closedNotice(at: at(23, 50))); XCTAssertNotNil(PayWay.alipay.closedNotice(at: at(23, 51)))
        XCTAssertNil(PayWay.ccb.closedNotice(at: at(22, 50))); XCTAssertNotNil(PayWay.unionPay.closedNotice(at: at(22, 51)))
        XCTAssertNil(PayWay.campusCard.closedNotice(at: at(23, 50)))
    }
}
