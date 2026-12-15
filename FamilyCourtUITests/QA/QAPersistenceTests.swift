import XCTest

/// 만든 것 · 고친 것 · 지운 것이 앱을 강제로 끄고 다시 켠 뒤에도 그대로인지 본다.
final class QAPersistenceTests: QABase {

    func testNewLawSurvivesRelaunch() {
        launch()
        let name = "Screen time \(tag)"
        tab(1)
        tapWhenReady(button("새로운 법 만들기"), "새로운 법 만들기")
        let f = app.textFields.firstMatch
        tapWhenReady(f, "법 이름 칸")
        f.typeText(name)
        let body = app.textViews.firstMatch
        tapWhenReady(body, "내용 칸")
        body.typeText("Games end at eight \(tag)")
        tapWhenReady(button("법전에 올리기"), "법전에 올리기")
        XCTAssertTrue(text(name).waitForExistence(timeout: 5), "올린 법이 법전에 없다")
        relaunch()
        tab(1)
        var n = 0
        while !text(name).exists && n < 5 { scrollUp(); n += 1 }
        XCTAssertTrue(text(name).exists, "다시 켠 법전에 새 법이 없다")
    }

    // 법원 이름 · 어휘 난이도 바꾸기는 어른 확인(Pro) 뒤에 있어 자동 검사에서 뺐다(보고서 '사람이 볼 것').

    func testDeletedCaseStaysDeletedAfterRelaunch() {
        launch()
        let cast = makeCast()
        let title = "Delete me \(tag)"
        fileCivil(title: title, cast: cast)
        XCTAssertTrue(text(title).waitForExistence(timeout: 5))
        tapWhenReady(button("이 사건 삭제하기"), "이 사건 삭제하기")
        // 확인 창이 뜨면 '삭제' 쪽을 누른다.
        let confirm = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label != %@", "삭제", "이 사건 삭제하기")).firstMatch
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
        sleep(1)
        relaunch()
        tab(0)
        tapWhenReady(button("소환 요청 보기", exact: false), "소환 요청 보기")
        sleep(1)
        XCTAssertFalse(text(title).exists, "지운 사건이 다시 켠 뒤 목록에 남아 있다")
    }
}
