import XCTest
import LeeoKit
@testable import FamilyCourt

/// 재판 대본의 문장을 만드는 조사 규칙 — 틀리면 아이가 읽는 대본이 어색해진다.
final class VocabParticleTests: XCTestCase {
    private let v = Vocab(level: .standard)

    func testSubjectParticleFollowsFinalConsonant() {
        XCTAssertEqual(v.ga("판사"), "판사가")       // 받침 없음
        XCTAssertEqual(v.ga("심판"), "심판이")       // 받침 있음
        XCTAssertEqual(v.ga("재판장"), "재판장이")
    }

    func testTopicObjectAndConjunctionParticles() {
        XCTAssertEqual(v.neun("검사"), "검사는")
        XCTAssertEqual(v.neun("피고인"), "피고인은")
        XCTAssertEqual(v.eul("변호인"), "변호인을")
        XCTAssertEqual(v.eul("서기"), "서기를")
        XCTAssertEqual(v.wa("원고"), "원고와")
        XCTAssertEqual(v.wa("억울한 사람"), "억울한 사람과")
    }

    func testNonHangulEndingUsesVowelForm() {
        // 이모지·영문으로 끝나는 이름은 받침을 알 수 없으니 받침 없는 꼴을 쓴다.
        XCTAssertEqual(v.ga("Tom"), "Tom가")
        XCTAssertEqual(v.eul("🐶"), "🐶를")
        XCTAssertEqual(v.ga(""), "가")
    }
}

/// 어휘 난이도에 따라 역할 이름이 바뀌는지.
final class VocabLevelTests: XCTestCase {
    func testRoleNamesPerLevel() {
        XCTAssertEqual(Vocab(level: .easy).judge, "심판")
        XCTAssertEqual(Vocab(level: .standard).judge, "판사")
        XCTAssertEqual(Vocab(level: .formal).judge, "재판장")
        XCTAssertEqual(Vocab(level: .standard).accuser(.civil), "원고")
        XCTAssertEqual(Vocab(level: .standard).accuser(.criminal), "검사")
        XCTAssertEqual(Vocab(level: .easy).accused(.criminal), "대답하는 사람")
    }

    func testVerdictValuesAreStableAcrossLevels() {
        // 판결은 표준 값으로 저장된다 — 난이도가 바뀌어도 저장 값이 달라지면 안 된다.
        for level in VocabLevel.allCases {
            let v = Vocab(level: level)
            XCTAssertEqual(v.verdictOptions(.civil).map(\.value), ["원고 승소", "피고 승소", "화해 권고"])
            XCTAssertEqual(v.verdictOptions(.criminal).map(\.value), ["유죄", "무죄", "선처"])
        }
    }

    func testStatusTextShowsPendingPromise() {
        let v = Vocab(level: .standard)
        var c = CourtCase(id: "c", caseNo: "2026민사1호", type: .civil, title: "", desc: "", want: "",
                          lawIds: [], roles: Roles(judge: "", accuser: "", accused: "", lawyer: "", clerk: ""),
                          status: .decided, createdAt: "",
                          verdict: Verdict(result: "원고 승소", text: "", penalty: "사과하기",
                                           penaltyDone: false, decidedAt: "", judge: ""))
        XCTAssertEqual(v.statusText(c), "약속 남음")
        c.verdict?.penaltyDone = true
        XCTAssertEqual(v.statusText(c), "끝남 ✔")
        c.status = .waiting
        XCTAssertEqual(v.statusText(c), "재판 대기")
    }
}

/// 백업 파일 호환 — 예전 웹 버전·이전 앱 버전의 기록을 그대로 불러올 수 있어야 한다.
final class BackupCompatibilityTests: XCTestCase {
    private func decode(_ json: String) throws -> AppState {
        try JSONDecoder().decode(AppState.self, from: Data(json.utf8))
    }

    func testEmptyObjectFallsBackToDefaults() throws {
        let s = try decode("{}")
        XCTAssertEqual(s.courtName, "우리 집 가정법원")
        XCTAssertTrue(s.members.isEmpty)
        XCTAssertTrue(s.cases.isEmpty)
        XCTAssertEqual(s.vocabLevel, .standard)
    }

    func testLegacyValuesAreReadSafely() throws {
        let s = try decode("""
        {
          "courtName": "김씨네 가정법원",
          "vocabLevel": "kindergarten",
          "members": [{"id": "m1", "name": "아빠", "emoji": "👨"}],
          "cases": [
            {"id": "c1", "title": "과자 사건", "status": "접수됨", "roles": {"judge": "m1"}},
            {"title": "끝난 사건", "type": "criminal", "status": "판결완료",
             "verdict": {"result": "유죄"}}
          ]
        }
        """)
        XCTAssertEqual(s.courtName, "김씨네 가정법원")
        XCTAssertEqual(s.vocabLevel, .standard)              // 모르는 난이도 → 기본
        XCTAssertEqual(s.cases[0].status, .waiting)          // "접수됨" → 재판 대기
        XCTAssertEqual(s.cases[0].roles.judge, "m1")
        XCTAssertEqual(s.cases[0].roles.accuser, "")         // 빠진 역할은 빈 값
        XCTAssertEqual(s.cases[0].type, .civil)              // 종류가 없으면 민사
        XCTAssertFalse(s.cases[1].id.isEmpty)                // id 가 없으면 새로 만든다
        XCTAssertEqual(s.cases[1].status, .decided)
        XCTAssertEqual(s.cases[1].verdict?.result, "유죄")
        XCTAssertEqual(s.cases[1].verdict?.penaltyDone, false)
    }

    /// 재판을 멈춘 단계가 기록에 남아야 이어가기가 그 단계에서 시작한다.
    func testPausedTrialStepSurvivesSaving() throws {
        let s = try decode(#"{"cases": [{"id": "c1", "status": "재판중", "trialStep": 3}, {"id": "c2", "status": "재판중"}]}"#)
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any]
        let cases = saved?["cases"] as? [[String: Any]]
        XCTAssertEqual(cases?[0]["trialStep"] as? Int, 3)
        XCTAssertEqual(cases?[1]["trialStep"] as? Int, 0)   // 예전 기록은 처음부터
    }

    /// 예전 판이 쉼표를 넣어 저장한 사건번호는 읽을 때 바로잡는다.
    func testGroupedYearInSavedCaseNumberIsRepaired() throws {
        let s = try decode("""
        {"cases": [{"caseNo": "2,026민사1호"}, {"caseNo": "Zivil 2.026-12"}, {"caseNo": "Civil 2\u{202F}026-3"},
                   {"caseNo": "แพ่ง 2/2,026"}, {"caseNo": "2026형사4호"}]}
        """)
        XCTAssertEqual(s.cases.map(\.caseNo),
                       ["2026민사1호", "Zivil 2026-12", "Civil 2026-3", "แพ่ง 2/2026", "2026형사4호"])
    }

    func testCaseNumberHasNoThousandsSeparator() {
        XCTAssertEqual(CaseType.civil.caseNumber(year: 2026, seq: 1), "2026민사1호")
        XCTAssertEqual(CaseType.criminal.caseNumber(year: 2026, seq: 4), "2026형사4호")
    }

    func testRoundTripKeepsEverything() throws {
        var s = AppState()
        s.courtName = "우리 집"
        s.laws = AppState.defaultLaws
        s.members = [Member(id: "m1", name: "엄마", emoji: "👩")]
        s.caseSeq = 3
        s.vocabLevel = .formal
        let back = try JSONDecoder().decode(AppState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.courtName, s.courtName)
        XCTAssertEqual(back.laws, s.laws)
        XCTAssertEqual(back.members, s.members)
        XCTAssertEqual(back.caseSeq, 3)
        XCTAssertEqual(back.vocabLevel, .formal)
    }
}

/// 억울해요 Pro 의 무료 한도 — 어긋나면 무료 가족이 일곱 번째 식구를 못 넣기 전에 막히거나, 끝없이 열린다.
final class ProGateTests: XCTestCase {
    func testFreeFamilyGetsSixMembersAndTwelveLaws() {
        let free = LeeoGate(policy: Pro.gatePolicy, hasPro: false, isTrialActive: false)
        XCTAssertTrue(free.evaluate(Pro.Gate.members, current: 5).isAllowed)    // 여섯 번째
        XCTAssertFalse(free.evaluate(Pro.Gate.members, current: 6).isAllowed)   // 일곱 번째
        XCTAssertTrue(free.evaluate(Pro.Gate.laws, current: 11).isAllowed)      // 열두 번째
        XCTAssertFalse(free.evaluate(Pro.Gate.laws, current: 12).isAllowed)     // 열세 번째
        XCTAssertFalse(free.allows(Pro.Gate.siri))
        XCTAssertFalse(free.allows(Pro.Gate.courtName))
    }

    func testProOpensEverything() {
        let pro = LeeoGate(policy: Pro.gatePolicy, hasPro: true, isTrialActive: false)
        XCTAssertTrue(pro.evaluate(Pro.Gate.members, current: 30).isAllowed)
        XCTAssertTrue(pro.evaluate(Pro.Gate.laws, current: 99).isAllowed)
        XCTAssertTrue(pro.allows(Pro.Gate.siri))
        XCTAssertTrue(pro.allows(Pro.Gate.courtName))
    }

    func testTipsNeverUnlockPro() {
        XCTAssertTrue(Set(Pro.tipProductIDs).isDisjoint(with: FamilyCourtSpec.paywall?.entitlementIDs ?? []))
        XCTAssertTrue(FamilyCourtSpec.paywall?.entitlementIDs.contains(Pro.graduateID) == true)
    }

    /// 선물 상품이 판매 · 권한 목록에 들어가면 선물을 산 사람 자신이 Pro 가 된다.
    func testGiftProductsDoNotUnlockTheBuyer() throws {
        let config = try XCTUnwrap(FamilyCourtSpec.paywall)
        let giftIDs = config.gifts.map(\.productID)
        XCTAssertEqual(giftIDs.count, 3)
        for id in giftIDs {
            XCTAssertFalse(config.productIDs.contains(id), "\(id) 가 판매 목록에 있다")
            XCTAssertFalse(config.entitlementIDs.contains(id), "\(id) 가 권한 목록에 있다")
        }
    }
}

/// Siri "지킬 약속" 이 고르는 사건 — 판결에서 정한 약속 · 벌칙이 있고 아직 안 지킨 것만.
final class PendingPromiseTests: XCTestCase {
    private func court(_ penalty: String?, done: Bool = false) -> CourtCase {
        CourtCase(id: UUID().uuidString, caseNo: "", type: .civil, title: "과자", desc: "", want: "", lawIds: [],
                  roles: Roles(judge: "", accuser: "", accused: "", lawyer: "", clerk: ""),
                  status: penalty == nil ? .waiting : .decided, createdAt: "",
                  verdict: penalty.map { Verdict(result: "원고 승소", text: "", penalty: $0, penaltyDone: done, decidedAt: "", judge: "") })
    }

    func testOnlyUnkeptPromisesArePending() {
        XCTAssertTrue(court("설거지 사흘").hasPendingPromise)
        XCTAssertFalse(court("설거지 사흘", done: true).hasPendingPromise)
        XCTAssertFalse(court("  \n").hasPendingPromise)   // 빈 약속은 약속이 아니다
        XCTAssertFalse(court(nil).hasPendingPromise)      // 판결 전
    }
}

/// 약속 돌아보기: 약속이 있는 판결만 세고, 식구(피고)마다 오래된 약속부터 지켰는지를 세운다.
final class PromiseReviewTests: XCTestCase {
    private func court(_ accused: String, penalty: String?, done: Bool = false) -> CourtCase {
        CourtCase(id: UUID().uuidString, caseNo: "", type: .civil, title: "과자", desc: "", want: "", lawIds: [],
                  roles: Roles(judge: "", accuser: "", accused: accused, lawyer: "", clerk: ""),
                  status: penalty == nil ? .waiting : .decided, createdAt: "",
                  verdict: penalty.map { Verdict(result: "원고 승소", text: "", penalty: $0, penaltyDone: done, decidedAt: "", judge: "") })
    }

    func testTallyCountsOnlyVerdictsWithAPromise() {
        var state = AppState()
        state.members = [Member(id: "a", name: "하나", emoji: "🐰"), Member(id: "b", name: "두리", emoji: "🐻")]
        // cases 는 새 사건이 맨 앞이다
        state.cases = [court("b", penalty: "설거지", done: true),
                       court("a", penalty: "  "),              // 빈 약속은 세지 않는다
                       court("a", penalty: "사과하기"),
                       court("gone", penalty: "정리하기", done: true),   // 등록부에서 지운 식구
                       court("a", penalty: nil),               // 판결 전
                       court("a", penalty: "장난감 돌려주기", done: true)]

        XCTAssertEqual(state.promiseTally.total, 4)
        XCTAssertEqual(state.promiseTally.kept, 3)

        let rows = state.promiseTallyByMember
        XCTAssertEqual(rows.map(\.id), ["a", "b", "gone"])            // 등록부 차례, 지운 식구는 끝
        XCTAssertEqual(rows[0].tally.marks, [true, false])            // 오래된 약속부터
        XCTAssertEqual(rows[1].tally.marks, [true])
    }

    func testNoPromisesMeansEmptyTally() {
        XCTAssertEqual(AppState().promiseTally, PromiseTally())
        XCTAssertTrue(AppState().promiseTallyByMember.isEmpty)
    }
}

/// 약속 날짜 알림 — 지키지 않았고 날짜가 아직 안 지난 약속만, 가까운 날부터 건다.
final class PromiseReminderTests: XCTestCase {
    private func courtCase(_ id: String, penalty: String, done: Bool = false, at: Date?) throws -> CourtCase {
        var verdict: [String: Any] = ["penalty": penalty, "penaltyDone": done]
        if let at { verdict["promiseAt"] = at.timeIntervalSinceReferenceDate }
        let json = try JSONSerialization.data(withJSONObject: ["id": id, "title": id, "verdict": verdict])
        return try JSONDecoder().decode(CourtCase.self, from: json)
    }

    func testOnlyUpcomingUnkeptPromisesNearestFirst() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let cases = [
            try courtCase("later", penalty: "설거지", at: now.addingTimeInterval(3 * 86_400)),
            try courtCase("sooner", penalty: "사과 편지", at: now.addingTimeInterval(86_400)),
            try courtCase("past", penalty: "청소", at: now.addingTimeInterval(-60)),
            try courtCase("kept", penalty: "정리", done: true, at: now.addingTimeInterval(86_400)),
            try courtCase("no date", penalty: "산책", at: nil),
        ]
        XCTAssertEqual(ComebackReminder.upcoming(cases, now: now).map(\.case.id), ["sooner", "later"])
    }

    func testDefaultPromiseIsThreeDaysLaterAtSixInTheEvening() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 21))!
        XCTAssertEqual(PromiseDateRows.defaultDate(from: now, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 18)))
    }

    // MARK: - 홈 화면 위젯

    @MainActor func testWidgetShowsPendingPromisesSoonestFirst() throws {
        let store = Store.shared, before = store.data
        defer { store.data = before }
        store.data.cases = [
            try courtCase("no date", penalty: "산책", at: nil),
            try courtCase("later", penalty: "설거지", at: .now.addingTimeInterval(200_000)),
            try courtCase("kept", penalty: "정리", done: true, at: .now.addingTimeInterval(1_000)),
            try courtCase("sooner", penalty: "청소", at: .now.addingTimeInterval(100_000)),
        ]
        XCTAssertEqual(store.promiseRows.map(\.id), ["sooner", "later", "no date"])
        XCTAssertEqual(WidgetRow.load(), store.promiseRows)
    }
}

// MARK: - 소환장 링크 (앱 클립)

final class ClipInviteTests: XCTestCase {

    /// 사건이 링크를 거쳐 그대로 돌아온다.
    func testSummonsRoundTrip() throws {
        let sent = ClipInvite(caseId: "1F2E3D4C-0000-4000-8000-ABCDEF123456", isCriminal: true, caseNo: "2026형사3호",
                              title: "과자 몰래 먹은 사건", desc: "식탁 위 과자를\n허락 없이 먹었어요", want: "설거지 3번",
                              defense: "배가 너무 고팠어요\n미안해요",
                              accuser: "🐻 아빠", accused: "🐰 동생", court: "우리 집 가정법원")
        XCTAssertEqual(sent.url.host, "appclip.apple.com")
        let received = try XCTUnwrap(ClipInvite(url: sent.url))
        XCTAssertEqual(received, sent)
        XCTAssertFalse(received.isReply)
    }

    /// 피고가 적은 이야기는 저장되고, 배심원 링크와 자기 차례 대본에 함께 나온다. 없으면 대본은 그대로다.
    @MainActor func testDefenseReachesJuryAndTrial() throws {
        for type in [CaseType.civil, .criminal] {
            var c = CourtCase(id: "c", caseNo: "", type: type, title: "과자", desc: "", want: "", lawIds: [],
                              roles: Roles(judge: "", accuser: "", accused: "", lawyer: "", clerk: ""),
                              status: .waiting, createdAt: "", verdict: nil)
            let store = Store()
            XCTAssertFalse(store.trialSteps(for: c).contains { $0.script.contains("📝") })
            c.defense = " 형이 먼저 준다고 했어요\n"
            let saved = try JSONDecoder().decode(CourtCase.self, from: JSONEncoder().encode(c))
            XCTAssertEqual(saved.defense, c.defense)
            XCTAssertEqual(store.summons(for: saved).defense, "형이 먼저 준다고 했어요")
            XCTAssertEqual(store.trialSteps(for: saved).filter { $0.script.contains("“형이 먼저 준다고 했어요”") }.count, 1)
        }
    }

    /// 배심원이 고른 판결이 돌려보내는 링크로 돌아와, 그 사건에 표준 값으로 적힌다.
    func testReplyCarriesVote() throws {
        let summons = ClipInvite(caseId: "case-1", isCriminal: true, title: "과자 사건")
        let reply = try XCTUnwrap(ClipInvite(url: summons.reply(vote: 1, juror: "할머니").url))
        XCTAssertTrue(reply.isReply)
        XCTAssertEqual(reply.vote, 1)
        XCTAssertEqual(reply.juror, "할머니")
        XCTAssertEqual(reply.caseId, "case-1")
        XCTAssertEqual(ClipInvite.verdicts(criminal: true)[1], "무죄")
    }

    /// 링크에 싣는 판결 차례는 앱이 저장하는 판결 값과 같은 순서다.
    func testVerdictOrderMatchesApp() {
        let v = Vocab(level: .standard)
        XCTAssertEqual(ClipInvite.verdicts(criminal: false), v.verdictOptions(.civil).map(\.value))
        XCTAssertEqual(ClipInvite.verdicts(criminal: true), v.verdictOptions(.criminal).map(\.value))
    }

    /// 남의 주소 · 이상한 사건 번호 · 없는 판결 · 빈 소환장은 버리고, 긴 글은 자른다.
    func testRejectsOddLinks() {
        let base = "https://appclip.apple.com/id?p=com.family.familycourt.Clip"
        XCTAssertNil(ClipInvite(url: URL(string: "https://example.com/id?c=abc&t=x")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=a%20b&t=x")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=abc&v=7")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=abc")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&t=x")))
        let long = ClipInvite(url: URL(string: base + "&c=abc&t=" + String(repeating: "가", count: 500)))
        XCTAssertEqual(long?.title.count, 60)
        XCTAssertEqual(ClipInvite(url: URL(string: base + "&c=abc&t=x&a=%07tab"))?.accuser, "tab")
    }
}
