import XCTest
@testable import Core

final class TraceTests: XCTestCase {
    private let redactor = TraceRedactor(secrets: ["张小明", "20231234567", "s3cr3t-skey", ""])

    func testRemovesKnownIdentity() {
        let clean = redactor.clean(#"<p>张小明 20231234567</p> name=%E5%BC%A0%E5%B0%8F%E6%98%8E&x=1 cookie whistlekey=s3cr3t-skey"#)
        for leak in ["张小明", "20231234567", "%E5%BC%A0", "s3cr3t"] { XCTAssertFalse(clean.contains(leak), clean) }
    }

    func testRemovesPartlyHiddenIdentity() {
        for text in ["张*明", "张**", "**明", "2023****567", "138****0000"] {
            XCTAssertEqual(redactor.clean("<b>\(text)</b>"), "<b>〔已抹掉〕</b>", text)
        }
        XCTAssertEqual(redactor.clean("洗浴服务 /* 注释 */"), "洗浴服务 /* 注释 */")
    }

    func testMasksSensitiveParametersButKeepsNames() {
        let clean = redactor.clean("https://card.m.dlut.edu.cn/bath/openPage?openid=oABC123&from=rj&code=abcdef&ticket=ST-1")
        XCTAssertTrue(clean.contains("bath/openPage?openid=〔7个字符〕&from=rj&code=〔6个字符〕&ticket=〔4个字符〕"), clean)
    }

    func testMasksJSONAndInputs() {
        let clean = redactor.clean(#"{"accName":"李四","phone":"13800001111","expire":300,"useCode":"482913","balance":"12.34"} <input type="hidden" id="idserial" value="abc123">"#)
        for leak in ["李四", "13800001111", "482913", "12.34", "abc123"] { XCTAssertFalse(clean.contains(leak), clean) }
        for kept in ["accName", "\"expire\":300", "\"useCode\":\"〔6位数字〕\"", "id=\"idserial\""] { XCTAssertTrue(clean.contains(kept), clean) }
    }

    func testHidesWhenAndHowMuchWasSpent() {
        let clean = redactor.clean(#"200 /selftrade/queryCardSelfTradeList {"mername":"一食堂","txdate":"2026-12-21 11:42:07","txamt":"-12.50"}"#)
        XCTAssertTrue(clean.contains(#""txdate":"2000-01-01 00:00:00","txamt":"-0.00""#), clean)
    }

    func testMasksLiveCodeInPageText() {
        XCTAssertEqual(redactor.clean("<div class=\"num\">4829</div><p>2026-12-22 22:50:10 前有效</p>"),
                       "<div class=\"num\">〔4位数字〕</div><p>2026-12-22 22:50:10 前有效</p>")
        XCTAssertEqual(redactor.clean("48 29"), "48 29")
    }

    func testMasksLongTokensAndNumbers() {
        let clean = redactor.clean("a=eyJhbGciOiJIUzI1NiJ9abcdefg12345 t=1766415000000")
        XCTAssertFalse(clean.contains("eyJ")); XCTAssertTrue(clean.contains("〔13位数字〕"), clean)
    }

    func testKeepsProgramLogic() {
        let script = "setTimeout(function(){ $.post('/bath/getCode', {name: n}, cb) }, 60000); var key = value;"
        XCTAssertEqual(redactor.clean(script, isCode: true), script)
    }

    func testMasksValuesWrittenIntoScripts() {
        let clean = redactor.clean("var openid = 'rj88x'; var useCode = \"482913\"; var url = '/bath/getCode'; sleep(60000)", isCode: true)
        XCTAssertEqual(clean, "var openid = '〔5个字符〕'; var useCode = \"〔6位数字〕\"; var url = '/bath/getCode'; sleep(60000)")
    }

    func testTraceStopsAtLimit() {
        var trace = PageTrace(secrets: [], limit: 20)
        trace.add("页面", at: 0, String(repeating: "好", count: 10))
        trace.add("页面", at: 1, "不该出现")
        XCTAssertFalse(trace.text.contains("不该出现")); XCTAssertTrue(trace.text.contains("记录已满"))
    }
}
