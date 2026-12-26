import AppIntents
import CoreSpotlight
import SwiftUI

// MARK: - 단축어가 앱에 남기는 "이리 가 주세요" 메모

enum ShortcutAction: Equatable {
    case file(CaseType, title: String) // 소송 접수 화면 열기 (넘겨받은 제목이 있으면 미리 적는다)
    case summons          // 재판을 기다리는 사건 보기
    case openCase(String) // 사건 하나 열기 (Siri · Spotlight)
}

/// 단축어(App Intents)가 앱을 연 뒤 어느 화면으로 갈지 전한다.
/// ContentView 는 [법원] 탭으로 옮기고, HomeView 가 접수 시트나 소환 목록을 연다.
@MainActor
final class ShortcutRouter: ObservableObject {
    static let shared = ShortcutRouter()
    @Published var pending: ShortcutAction?
}

// MARK: - 단축어 (화면을 여는 것)
//
// 접수는 식구 · 판사를 고르는 화면이 있어야 한다 — 앱을 연다. 다른 앱 · 단축어가 넘긴 글은 사건 제목으로 미리 적는다.

struct FileCivilCaseIntent: AppIntent {
    static var title: LocalizedStringResource = "억울한 일 접수하기"
    static var description = IntentDescription("억울한 일을 민사 소송으로 접수하는 화면을 열어요.")
    static var openAppWhenRun = true

    @Parameter(title: LocalizedStringResource("사건 제목", comment: "Siri: case title parameter"))
    var caseTitle: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.pending = .file(.civil, title: caseTitle ?? "")
        return .result()
    }
}

struct FileCriminalCaseIntent: AppIntent {
    static var title: LocalizedStringResource = "약속 어김 신고하기"
    static var description = IntentDescription("우리 집 법을 어긴 일을 형사 소송으로 접수하는 화면을 열어요.")
    static var openAppWhenRun = true

    @Parameter(title: LocalizedStringResource("사건 제목", comment: "Siri: case title parameter"))
    var caseTitle: String?

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.pending = .file(.criminal, title: caseTitle ?? "")
        return .result()
    }
}

struct OpenSummonsIntent: AppIntent {
    static var title: LocalizedStringResource = "기다리는 재판 보기"
    static var description = IntentDescription("아직 재판을 열지 않은 사건 목록을 보여 줘요.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.pending = .summons
        return .result()
    }
}

// MARK: - 단축어 (앱을 열지 않고 대답하는 것)
//
// 사건 · 약속은 가족의 기록이다 — 잠긴 화면에서는 묻지 않는다(기기 잠금 해제 뒤에만).
// Siri · 단축어는 Pro 다. 화면 단축어와 같은 규칙으로, 무료는 처음 한 번만 그대로 쓴다.

@MainActor
enum SiriGate {
    static func check() throws {
        guard !Pro.shared.limits.allows(Pro.Gate.siri) else { return }
        let key = "pro.triedShortcut"   // HomeView 의 @AppStorage 와 같은 열쇠 — 한 번은 어디서든 한 번
        guard UserDefaults.standard.bool(forKey: key) else {
            UserDefaults.standard.set(true, forKey: key)
            return
        }
        throw CourtIntentError.needsPro
    }
}

enum CourtIntentError: Error, CustomLocalizedStringResourceConvertible {
    case needsPro
    case noPromise
    case notFound

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .needsPro:
            LocalizedStringResource("Siri와 단축어는 Pro에서 열려요. 앱에서는 언제나 무료로 볼 수 있어요.", comment: "Siri: answering needs Pro")
        case .noPromise:
            LocalizedStringResource("이 사건에는 지킬 약속이 없어요.", comment: "Siri: the case has no promise or penalty to keep")
        case .notFound:
            LocalizedStringResource("그 사건을 찾지 못했어요.", comment: "Siri: case not found")
        }
    }
}

extension CourtCase {
    /// 판결에서 정한 약속 · 벌칙이 있고 아직 지키지 않았는가
    var hasPendingPromise: Bool {
        guard let v = verdict else { return false }
        return !v.penalty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !v.penaltyDone
    }
}

/// "억울해요 기다리는 재판 있어?" — 재판을 기다리거나 하다 멈춘 사건을 돌려준다.
struct WaitingCasesIntent: AppIntent {
    static let title = LocalizedStringResource("기다리는 재판", comment: "Siri: cases waiting for trial")
    static let description = IntentDescription(
        LocalizedStringResource("아직 판결이 나지 않은 사건을 알려 줘요. 앱을 열지 않아도 돼요.", comment: "Siri: waiting cases description")
    )
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[CaseEntity]> & ProvidesDialog {
        try SiriGate.check()
        let open = Store.shared.openCases
        guard let first = open.first else {
            return .result(value: [], dialog: IntentDialog(LocalizedStringResource("재판을 기다리는 사건이 없어요.", comment: "Siri: no waiting cases")))
        }
        return .result(
            value: open.map(CaseEntity.init),
            dialog: IntentDialog(LocalizedStringResource("재판을 기다리는 사건이 \(open.count)건 있어요. 맨 위 사건: 「\(first.title)」",
                                                         comment: "Siri: number of waiting cases, then the title of the first one"))
        )
    }
}

/// "억울해요 지킬 약속 알려줘" — 판결에서 정했는데 아직 지키지 않은 약속 · 벌칙을 한 줄씩 돌려준다.
struct PendingPromisesIntent: AppIntent {
    static let title = LocalizedStringResource("지킬 약속", comment: "Siri: promises still to keep")
    static let description = IntentDescription(
        LocalizedStringResource("판결에서 정한 약속이나 벌칙 가운데 아직 지키지 않은 것을 알려 줘요.", comment: "Siri: pending promises description")
    )
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[String]> & ProvidesDialog {
        try SiriGate.check()
        let store = Store.shared
        let pending = store.data.cases.filter(\.hasPendingPromise)
        guard let first = pending.first, let promise = first.verdict?.penalty else {
            return .result(value: [], dialog: IntentDialog(LocalizedStringResource("아직 지키지 않은 약속이 없어요.", comment: "Siri: no pending promises")))
        }
        // "🙇 민수: 설거지 사흘 (과자 사건)" — 메모 · 미리 알림으로 그대로 넘어간다.
        let lines = pending.map { "\(store.memName($0.roles.accused)): \($0.verdict?.penalty ?? "") (\($0.title))" }
        return .result(
            value: lines,
            dialog: IntentDialog(LocalizedStringResource("아직 지키지 않은 약속이 \(pending.count)개 있어요. \(store.memName(first.roles.accused)): \(promise)",
                                                         comment: "Siri: number of pending promises, then who must keep the first and what it is"))
        )
    }
}

/// "억울해요에서 과자 사건 약속 지켰어" — 사건의 약속 · 벌칙을 지켰다고 적는다. 사건 화면의 체크와 같다.
struct KeepPromiseIntent: AppIntent {
    static let title = LocalizedStringResource("약속 지킴 표시", comment: "Siri: mark a verdict promise as kept")
    static let description = IntentDescription(
        LocalizedStringResource("판결에서 정한 약속이나 벌칙을 지켰다고 표시해요.", comment: "Siri: keep promise description")
    )
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: LocalizedStringResource("사건", comment: "Siri/Spotlight: one family court case"),
               requestValueDialog: IntentDialog(LocalizedStringResource("어느 사건의 약속을 지켰나요?", comment: "Siri: asks which case")))
    var target: CaseEntity

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$target) 약속 지킴")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<CaseEntity> & ProvidesDialog {
        try SiriGate.check()
        let store = Store.shared
        guard let c = store.courtCase(target.id) else { throw CourtIntentError.notFound }
        guard let v = c.verdict, !v.penalty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CourtIntentError.noPromise }
        if !v.penaltyDone {
            store.update(c.id) { $0.verdict?.penaltyDone = true }
        }
        let saved = store.courtCase(c.id) ?? c
        return .result(
            value: CaseEntity(saved),
            dialog: IntentDialog(LocalizedStringResource("「\(c.title)」 약속을 지켰다고 적었어요.", comment: "Siri: promise marked as kept. Argument is the case title"))
        )
    }
}

// MARK: - 사건 (Siri · Spotlight)
//
// 접수한 사건을 Spotlight 에 싣는다. 누르면 [법원] 탭에서 그 사건이 열린다.

struct CaseEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("사건", comment: "Siri/Spotlight: one family court case")
    )
    static let defaultQuery = CaseQuery()

    let id: String
    let caseNo: String
    let title: String
    let desc: String
    /// 판결 · 약속. 판결이 안 났으면 빈 글.
    let verdict: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(caseNo)")
    }

    init(_ c: CourtCase) {
        id = c.id
        caseNo = c.caseNo
        title = c.title
        desc = c.desc
        if let v = c.verdict {
            verdict = [v.text, v.penalty].filter { !$0.isEmpty }.joined(separator: "\n")
        } else {
            verdict = ""
        }
    }

    /// 다른 앱으로 넘기는 글
    var text: String {
        ["\(caseNo) · \(title)", desc, verdict].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

@available(iOS 18.0, *)
extension CaseEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.textContent = desc
        return set
    }
}

/// 단축어에서 글을 받는 동작으로 넘기면 "사건번호 · 제목", 내용, 판결 · 약속이 간다.
extension CaseEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { $0.text }
    }
}

/// 사건은 앱이 쓰는 그 기록(`Store.shared`)에서 찾는다.
struct CaseQuery: EntityStringQuery {
    @MainActor private func cases() -> [CourtCase] { Store.shared.data.cases }

    func entities(for identifiers: [String]) async throws -> [CaseEntity] {
        let wanted = Set(identifiers)
        return await cases().filter { wanted.contains($0.id) }.map(CaseEntity.init)
    }

    func entities(matching string: String) async throws -> [CaseEntity] {
        func matches(_ s: String) -> Bool { s.range(of: string, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return await cases().filter { matches($0.title) || matches($0.desc) || matches($0.caseNo) }.map(CaseEntity.init)
    }

    /// 약속이 남은 사건 · 기다리는 사건을 먼저 보인다.
    func suggestedEntities() async throws -> [CaseEntity] {
        let all = await cases()
        let first = all.filter { $0.hasPendingPromise || $0.status != .decided }
        return (first + all.filter { !first.contains($0) }).map(CaseEntity.init)
    }
}

/// 사건을 연다. Spotlight · Siri 결과를 누르면 여기로 온다.
struct OpenCaseIntent: OpenIntent {
    static let title = LocalizedStringResource("사건 열기", comment: "Siri/Spotlight: open a family court case")
    static let description = IntentDescription(
        LocalizedStringResource("접수한 사건을 열어 재판을 이어 가거나 판결을 봐요.", comment: "Siri: open case description")
    )

    @Parameter(title: LocalizedStringResource("사건", comment: "Siri/Spotlight: one family court case"),
               description: LocalizedStringResource("열어 볼 사건", comment: "Siri: case parameter description"))
    var target: CaseEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutRouter.shared.pending = .openCase(target.id)
        return .result()
    }
}

enum CaseIndex {
    /// Spotlight 에 싣는 사건을 지금 것에 맞춘다. 앱을 열 때와 뒤로 보낼 때 부른다.
    static func reindex(_ cases: [CourtCase]) async {
        guard #available(iOS 18.0, *) else { return }
        let index = CSSearchableIndex.default()
        try? await index.deleteAppEntities(ofType: CaseEntity.self)
        try? await index.indexAppEntities(cases.filter { !$0.title.isEmpty }.map(CaseEntity.init))
        // "억울해요에서 ○○ 사건 약속 지켰어" — Siri 가 사건 이름을 알아듣게
        FamilyCourtShortcuts.updateAppShortcutParameters()
    }
}

// MARK: - Siri 문구

struct FamilyCourtShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FileCivilCaseIntent(),
            phrases: [
                "\(.applicationName) 억울한 일 접수해 줘",
                "\(.applicationName) 재판 신청",
                "\(.applicationName)에서 억울한 일 접수"
            ],
            shortTitle: "억울한 일 접수",
            systemImageName: "exclamationmark.bubble"
        )
        AppShortcut(
            intent: FileCriminalCaseIntent(),
            phrases: [
                "\(.applicationName) 약속 어긴 일 신고할래",
                "\(.applicationName) 약속 어김 신고",
                "\(.applicationName)에서 법 어긴 일 신고"
            ],
            shortTitle: "약속 어김 신고",
            systemImageName: "light.beacon.max"
        )
        AppShortcut(
            intent: WaitingCasesIntent(),
            phrases: [
                "\(.applicationName) 앱에 기다리는 재판 몇 개야",
                "\(.applicationName) 기다리는 재판 있어",
                "\(.applicationName)에 재판 몇 개 남았어"
            ],
            shortTitle: "기다리는 재판",
            systemImageName: "envelope.badge"
        )
        AppShortcut(
            intent: PendingPromisesIntent(),
            phrases: [
                "\(.applicationName) 앱에서 남은 약속 알려 줘",
                "\(.applicationName) 지킬 약속 알려줘",
                "\(.applicationName)에서 안 지킨 약속 뭐야"
            ],
            shortTitle: "지킬 약속",
            systemImageName: "hand.raised.fingers.spread"
        )
        AppShortcut(
            intent: KeepPromiseIntent(),
            phrases: [
                "\(.applicationName) 앱에 약속 지켰다고 표시해 줘",
                "\(.applicationName)에서 \(\.$target) 약속 지켰어",
                "\(.applicationName)에서 약속 지켰어"
            ],
            shortTitle: "약속 지킴",
            systemImageName: "checkmark.seal"
        )
        AppShortcut(
            intent: OpenSummonsIntent(),
            phrases: [
                "\(.applicationName) 앱에서 기다리는 재판 보여 줘",
                "\(.applicationName) 기다리는 재판 보기",
                "\(.applicationName)에서 소환 확인"
            ],
            shortTitle: "기다리는 재판 보기",
            systemImageName: "list.bullet.rectangle"
        )
        AppShortcut(
            intent: OpenCaseIntent(),
            phrases: [
                "\(.applicationName) 앱에서 \(\.$target) 보여 줘",
                "\(.applicationName)에서 \(\.$target) 열어줘"
            ],
            shortTitle: "사건 열기",
            systemImageName: "doc.text.magnifyingglass"
        )
    }
}
