import XCTest

/// 주요 화면의 누를 것을 눌러 반응 없음 · 죽음 · 막다른 화면을 잡는다(한국어 고정).
final class QAButtonsTests: QABase {

    func testHomeCardsOpenAndComeBack() {
        launch()
        tab(0)
        for (card, expect) in [("소환 요청 보기", "소환"), ("판례 보기", "판례"), ("법원 공부하기", "")] {
            tapWhenReady(button(card, exact: false), card)
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "\(card) 에서 앱이 꺼졌다")
            let back = app.navigationBars.buttons.firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 3), "\(card) 화면에 돌아갈 버튼이 없다")
            if !expect.isEmpty { XCTAssertTrue(app.navigationBars.firstMatch.identifier.contains(expect) || text(expect).exists, "\(card) 를 눌렀는데 그 화면이 아니다") }
            back.tap()
            XCTAssertTrue(button(card, exact: false).waitForExistence(timeout: 3), "\(card) 에서 첫 화면으로 못 돌아온다")
        }
    }

    func testCourtStudyButtonsRespond() {
        launch()
        tab(0)
        tapWhenReady(button("법원 공부하기", exact: false), "법원 공부하기")
        sleep(1)
        shot("법원 공부하기")
        let buttons = app.buttons.allElementsBoundByIndex.filter { $0.exists && $0.isHittable && $0.frame.minY > 120 && $0.frame.minY < 840 }
        XCTAssertFalse(buttons.isEmpty, "법원 공부하기 화면에 누를 것이 없다")
        let labels = buttons.map { $0.label }
        for l in labels.prefix(8) {
            let b = app.buttons.matching(NSPredicate(format: "label == %@", l)).firstMatch
            guard b.exists, b.isHittable else { continue }
            b.tap(); sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "'\(l)' 을 누르자 앱이 꺼졌다")
            // 새 화면 · 창이 열렸으면 닫고 돌아온다.
            if app.navigationBars.buttons["BackButton"].exists && !button("법원 공부하기", exact: false).exists {
                let nb = app.navigationBars.buttons["BackButton"]
                if nb.label != "뒤로" || true { nb.tap(); sleep(1) }
            }
            let close = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "닫기", "완료")).firstMatch
            if close.exists && close.isHittable { close.tap(); sleep(1) }
        }
    }

    func testProScreenOpensAndCloses() {
        launch()
        tab(3)
        tapWhenReady(button("억울해요 Pro 알아보기"), "Pro 알아보기")
        sleep(2)
        shot("Pro 화면")
        XCTAssertEqual(app.state, .runningForeground)
        // 결제 버튼은 누르지 않는다. 닫을 길이 있는지만 본다.
        let close = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR label == %@ OR identifier == %@", "닫기", "취소", "뒤로", "xmark")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 3) || app.navigationBars.buttons.firstMatch.exists, "Pro 화면에서 닫을 길이 없다")
        if close.exists { close.tap() } else { app.navigationBars.buttons.firstMatch.tap() }
        XCTAssertTrue(button("구매 복원").waitForExistence(timeout: 5), "Pro 화면을 닫고 설정으로 못 돌아온다")
    }

    func testTrialPauseAndResumeKeepsStep() {
        launch()
        let cast = makeCast()
        fileCivil(title: "Pause \(tag)", cast: cast)
        tapWhenReady(button("재판 열기"), "재판 열기")
        tapWhenReady(button("재판 시작!"), "재판 시작!")
        for _ in 0..<3 { tapWhenReady(button("다음"), "다음") }
        let progress = app.otherElements.matching(NSPredicate(format: "label == %@", "진행")).firstMatch
        XCTAssertEqual(progress.value as? String, "4/8")
        tapWhenReady(button("재판 잠시 멈추기"), "재판 잠시 멈추기")
        sleep(1)
        shot("멈춘 직후")
        print("QA-PAUSE buttons: " + app.buttons.allElementsBoundByIndex.map { $0.label }.joined(separator: " | "))
        // 멈춘 뒤 사건 화면은 '재판 이어가기' 를 보여야 한다(앱을 그냥 꺼졌을 때는 그렇게 보인다).
        let resume = button("재판 이어가기")
        if !resume.waitForExistence(timeout: 3) {
            XCTContext.runActivity(named: "QA-SUSPECT: 멈춘 뒤 '재판 이어가기' 대신 '재판 열기'") { _ in shot("멈춘 뒤 사건 화면") }
            print("QA-SUSPECT: 멈춘 뒤 재판 이어가기 없음")
            tapWhenReady(button("재판 열기"), "재판 열기")
        } else { resume.tap() }
        let start = button("재판 시작!")
        if start.waitForExistence(timeout: 2) { start.tap() }
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertEqual(progress.value as? String, "4/8", "멈췄다 이어간 재판이 멈춘 단계(4/8)에서 다시 시작하지 않는다")
    }
}
