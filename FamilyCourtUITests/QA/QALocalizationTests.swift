import XCTest

/// 지정 언어로 켜서 주요 화면을 돌며 번역 구멍 · 키 노출 · 화면이 안 뜨는 것을 잡는다.
/// 문구가 아니라 자리(탭 순서 · 카드 순서)로 찾는다.
final class QALocalizationTests: QABase {

    private func hasHangul(_ s: String) -> Bool { s.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) || (0x3131...0x318E).contains($0.value) } }
    private func looksLikeKey(_ s: String) -> Bool { s.range(of: #"^[a-z][a-zA-Z0-9]*(\.[a-zA-Z0-9_]+)+$"#, options: .regularExpression) != nil && !s.contains(" ") }

    /// 지금 화면의 글 중 문제 있는 것을 모은다.
    private func scan(_ screen: String, forbidHangul: Bool, into problems: inout [String]) {
        sleep(1)
        shot("\(screen)")
        let labels = (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex).compactMap { $0.exists ? $0.label : nil }
        let userNames: Set<String> = ["Mia", "Leo", "Ann"]
        for l in labels where !l.isEmpty {
            if forbidHangul && hasHangul(l) { problems.append("[\(screen)] 한글: \(l)") }
            if looksLikeKey(l) && !userNames.contains(l) && !l.contains("fill") && !l.hasPrefix("person") { problems.append("[\(screen)] 키: \(l)") }
        }
    }

    private func walk(lang: String, locale: String) -> [String] {
        launch(lang: lang, locale: locale)
        let foreign = lang != "ko"
        var p: [String] = []
        tab(0); scan("\(lang)-법원", forbidHangul: foreign, into: &p)
        // 첫 번째 카드(민사 접수)
        func card(_ i: Int) -> XCUIElement { app.buttons.allElementsBoundByIndex.filter { $0.frame.height > 200 }[i] }
        let count = app.buttons.allElementsBoundByIndex.filter { $0.frame.height > 200 }.count
        if count >= 5 {
            card(0).tap(); scan("\(lang)-민사접수", forbidHangul: foreign, into: &p)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
            card(1).tap(); scan("\(lang)-형사접수", forbidHangul: foreign, into: &p)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
            card(2).tap(); scan("\(lang)-소환요청", forbidHangul: foreign, into: &p)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
            card(3).tap(); scan("\(lang)-판례", forbidHangul: foreign, into: &p)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
            card(4).tap(); scan("\(lang)-법원공부", forbidHangul: foreign, into: &p)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
        } else {
            p.append("[\(lang)-법원] 첫 화면 카드가 5개가 아니다(\(count))")
        }
        tab(1); scan("\(lang)-법전", forbidHangul: foreign, into: &p)
        tab(2); scan("\(lang)-가족", forbidHangul: foreign, into: &p)
        tab(3); scan("\(lang)-설정", forbidHangul: foreign, into: &p)
        scrollUp(); scan("\(lang)-설정2", forbidHangul: foreign, into: &p)
        XCTAssertEqual(app.state, .runningForeground, "\(lang) 에서 앱이 꺼졌다")
        return p
    }

    func testEnglishHasNoUntranslatedText() {
        let p = walk(lang: "en-US", locale: "en_US")
        let joined = Array(Set(p)).sorted().joined(separator: "\n")
        print("QA-L10N en-US:\n\(joined)")
        XCTAssertTrue(p.isEmpty, "영어 화면에 번역 안 된 글:\n\(joined)")
    }

    func testKoreanHasNoRawKeys() {
        let p = walk(lang: "ko", locale: "ko_KR")
        let joined = Array(Set(p)).sorted().joined(separator: "\n")
        print("QA-L10N ko:\n\(joined)")
        XCTAssertTrue(p.isEmpty, "한국어 화면 문제:\n\(joined)")
    }
}
