import XCTest

/// 스토어 설명이 약속한 핵심 기능을 처음부터 결과까지 따라간다 (한국어).
final class QACoreTests: QABase {

    /// 민사 접수 → 소환 요청 목록에 생기고, 앱을 껐다 켜도 남는다.
    func testCivilCaseFiledShowsInSummonsAndSurvivesRelaunch() {
        launch()
        let cast = makeCast()
        let title = "Cookie case \(tag)"
        fileCivil(title: title, cast: cast)
        XCTAssertTrue(text(title).waitForExistence(timeout: 5), "접수 뒤 사건 화면에 제목이 없다")
        relaunch()
        tab(0)
        tapWhenReady(button("소환 요청 보기", exact: false), "소환 요청 보기")
        XCTAssertTrue(text(title).waitForExistence(timeout: 5), "다시 켠 뒤 소환 요청 목록에 접수한 사건이 없다")
    }

    /// 사건 번호는 '2026민사1호' 처럼 연도에 쉼표가 없어야 한다.
    func testCaseNumberHasNoThousandsSeparator() {
        launch()
        let cast = makeCast()
        fileCivil(title: "Number case \(tag)", cast: cast)
        let nav = app.navigationBars.firstMatch
        XCTAssertTrue(nav.waitForExistence(timeout: 5))
        let year = Calendar.current.component(.year, from: Date())
        let bad = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "\(year / 1000),\(String(format: "%03d", year % 1000))")).firstMatch
        shot("사건 번호")
        XCTAssertFalse(bad.exists, "사건 번호에 연도가 쉼표로 끊겨 보인다: \(bad.exists ? bad.label : "")")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "\(year)민사")).firstMatch.exists, "'\(year)민사' 형식의 사건 번호가 없다")
    }

    /// 판사 고르기 메뉴에는 원고 · 피고로 고른 사람이 없어야 한다(공정함 규칙).
    func testJudgeCannotBePlaintiffOrDefendant() {
        launch()
        let cast = makeCast()
        tab(0)
        tapWhenReady(button("억울해요, ", exact: false), "억울해요 카드")
        pick(role: "원고 (", member: cast.a)
        pick(role: "피고 (", member: cast.b)
        tapWhenReady(button("판사, ", exact: false), "판사 고르기")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == %@", cast.c)).firstMatch.waitForExistence(timeout: 3), "판사 후보에 제3자가 없다")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", cast.a)).firstMatch.exists, "원고가 판사 후보에 있다")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", cast.b)).firstMatch.exists, "피고가 판사 후보에 있다")
    }

    /// 재판 8단계를 지나 판결과 약속을 정하면 판례에 남고, 다시 켜도 판결과 약속이 그대로다.
    func testCivilTrialToVerdictAndPromiseSurvivesRelaunch() {
        launch()
        let cast = makeCast()
        let title = "Verdict case \(tag)"
        let promise = "Write sorry note \(tag)"
        fileCivil(title: title, cast: cast)
        tapWhenReady(button("재판 열기"), "재판 열기")
        tapWhenReady(button("재판 시작!"), "재판 시작!")
        let progress = app.otherElements.matching(NSPredicate(format: "label == %@", "진행")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 5), "재판 진행 화면이 안 뜬다")
        // 의사봉도 한 번 두드려 본다(죽지 않는지).
        tapWhenReady(button("의사봉 두드리기"), "의사봉")
        for _ in 0..<7 { tapWhenReady(button("다음"), "다음") }
        XCTAssertEqual(progress.value as? String, "8/8", "7번 넘기면 8/8 단계여야 한다")
        tapWhenReady(button("판결 내리러 가기", exact: false), "판결 내리러 가기")
        tapWhenReady(button("피고 승소", exact: false), "피고 승소")
        let ruling = app.textViews.firstMatch
        tapWhenReady(ruling, "판결문 칸")
        ruling.typeText("Defendant wins \(tag)")
        let promiseField = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS %@", "사과 편지")).firstMatch
        tapWhenReady(promiseField, "약속 칸")
        promiseField.typeText(promise)
        tapWhenReady(button("판결 확정", exact: false), "판결 확정")
        sleep(2)
        shot("판결 확정 뒤")

        relaunch()
        tab(0)
        tapWhenReady(button("판례 보기", exact: false), "판례 보기")
        XCTAssertTrue(text(title).waitForExistence(timeout: 5), "판결을 확정했는데 다시 켠 판례 목록에 그 사건이 없다")
        text(title).tap()
        sleep(1)
        shot("판례 상세")
        XCTAssertTrue(text("피고 승소").exists || text("피고").exists, "판례에 판결 결과가 없다")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", promise)).firstMatch.waitForExistence(timeout: 3), "다시 켠 판례에 정한 약속이 없다")
    }

    /// 형사 소송 접수 → 소환 요청 목록에 남는다.
    func testCriminalCaseFiled() {
        launch()
        let cast = makeCast()
        let title = "Rule case \(tag)"
        tab(0)
        tapWhenReady(button("법을 어겼어요, ", exact: false), "법을 어겼어요 카드")
        let t = app.textFields.firstMatch
        tapWhenReady(t, "사건 제목 칸")
        t.typeText(title)
        pick(role: "검사 (", member: cast.a)
        pick(role: "피고인 (", member: cast.b)
        pick(role: "판사, ", member: cast.c)
        tapWhenReady(button("제3조 정리정돈", exact: false), "어긴 법 제3조")
        tapWhenReady(button("접수", exact: false).firstMatch.exists ? app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT (label CONTAINS %@)", "접수", "(공소장)")).firstMatch : button("접수", exact: false), "형사 접수 버튼")
        XCTAssertTrue(text(title).waitForExistence(timeout: 5), "접수 뒤 사건 화면에 제목이 없다")
        relaunch()
        tab(0)
        tapWhenReady(button("소환 요청 보기", exact: false), "소환 요청 보기")
        XCTAssertTrue(text(title).waitForExistence(timeout: 5), "다시 켠 뒤 형사 사건이 목록에 없다")
    }
}
