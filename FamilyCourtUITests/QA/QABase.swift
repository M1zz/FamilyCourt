import XCTest

/// QA 테스트 공통 도구. 화면 문구는 한국어로 고정해서 찾는다(다국어 테스트는 따로).
class QABase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() {
        if let app, app.state == .runningForeground {
            let a = XCTAttachment(screenshot: app.screenshot()); a.name = "마지막 화면"; a.lifetime = .deleteOnSuccess; add(a)
            let h = XCTAttachment(string: app.debugDescription); h.name = "화면 계층"; h.lifetime = .deleteOnSuccess; add(h)
        }
    }

    /// 매 테스트가 서로 겹치지 않도록 이름 뒤에 붙이는 짧은 표식.
    lazy var tag: String = String(Int(Date().timeIntervalSince1970) % 100000)

    func launch(lang: String = "ko", locale: String = "ko_KR") {
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        passOnboarding()
    }

    func relaunch() {
        app.terminate()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        passOnboarding()
    }

    /// 첫 실행 안내가 보이면 끝까지 넘긴다(아래쪽 큰 버튼).
    func passOnboarding() {
        var n = 0
        while app.pageIndicators.firstMatch.waitForExistence(timeout: n == 0 ? 3 : 1) && n < 8 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.91)).tap()
            n += 1
            sleep(1)
        }
    }

    /// 키보드를 내리고 화면 가운데를 위로 민다.
    func scrollUp() {
        if app.keyboards.firstMatch.exists { app.typeText("\n") }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
    }

    func tab(_ i: Int) {
        let b = app.tabBars.buttons.element(boundBy: i)
        XCTAssertTrue(b.waitForExistence(timeout: 5), "탭 \(i) 없음")
        b.tap()
    }

    func button(_ label: String, exact: Bool = true) -> XCUIElement {
        let p = exact ? NSPredicate(format: "label == %@", label) : NSPredicate(format: "label CONTAINS %@", label)
        return app.buttons.matching(p).firstMatch
    }

    func text(_ s: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    func tapWhenReady(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        var tries = 0
        while !e.waitForExistence(timeout: tries == 0 ? timeout : 1) && tries < 5 { scrollUp(); tries += 1 }
        XCTAssertTrue(e.exists, "\(what) 이(가) 화면에 없다", file: file, line: line)
        tries = 0
        while !e.isHittable && tries < 4 { scrollUp(); tries += 1 }
        e.tap()
    }

    /// 가족 탭에서 한 명 등록. 등록 뒤 목록에 이름이 보이는지 확인한다.
    func addMember(_ name: String, emoji: String) {
        tab(2)
        let field = app.textFields.firstMatch
        tapWhenReady(field, "이름 칸")
        field.typeText(name + "\n")
        let gone = NSPredicate(format: "exists == false")
        _ = XCTWaiter.wait(for: [expectation(for: gone, evaluatedWith: app.keyboards.firstMatch)], timeout: 3)
        sleep(1)
        tapWhenReady(button(emoji), "이모지 \(emoji)")
        sleep(1)
        tapWhenReady(button("등록하기"), "등록하기")
        if !text(name).waitForExistence(timeout: 3) {
            // 첫 탭이 먹지 않은 경우를 기록해 둔다(앱 문제인지 가르기 위해). 한 번만 다시 누른다.
            XCTContext.runActivity(named: "QA-SUSPECT: 등록하기 첫 탭 무반응 (\(name))") { _ in shot("등록하기 무반응") }
            print("QA-SUSPECT: 등록하기 첫 탭 무반응 \(name)")
            button("등록하기").tap()
        }
        XCTAssertTrue(text(name).waitForExistence(timeout: 3), "등록한 \(name) 이(가) 가족 목록에 없다")
    }

    /// 접수 화면의 고르기 버튼을 눌러 메뉴에서 사람을 고른다.
    func pick(role: String, member: String) {
        tapWhenReady(button(role, exact: false), "\(role) 고르기")
        let item = app.buttons.matching(NSPredicate(format: "label == %@", member)).firstMatch
        tapWhenReady(item, "메뉴의 \(member)")
    }

    struct Cast { let a: String; let b: String; let c: String }

    /// 세 사람(원고/피고/판사)을 준비한다. 무료 가족 수 한도(6명)를 넘지 않도록 같은 이름은 다시 쓴다.
    func makeCast() -> Cast {
        let cast = Cast(a: "👧 Mia", b: "👦 Leo", c: "👩 Ann")
        tab(2)
        for (n, e) in [("Mia", "👧"), ("Leo", "👦"), ("Ann", "👩")] {
            if !app.staticTexts.matching(NSPredicate(format: "label == %@", n)).firstMatch.waitForExistence(timeout: 1) {
                addMember(n, emoji: e)
            }
        }
        return cast
    }

    /// 민사 소송을 접수하고 사건 화면에 들어간 상태로 끝난다.
    func fileCivil(title: String, cast: Cast) {
        tab(0)
        tapWhenReady(button("억울해요, ", exact: false), "억울해요 카드")
        let t = app.textFields.firstMatch
        tapWhenReady(t, "사건 제목 칸")
        t.typeText(title)
        pick(role: "원고 (", member: cast.a)
        pick(role: "피고 (", member: cast.b)
        pick(role: "판사, ", member: cast.c)
        tapWhenReady(button("접수하고 소송 시작", exact: false), "접수 버튼")
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
