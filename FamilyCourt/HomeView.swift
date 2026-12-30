import SwiftUI
import LeeoKit

// MARK: - 홈 탭에서 이동하는 곳들

enum HomeDest: Hashable {
    case caseDetail(String)
    case summons
    case archive
    case learn
    case promiseReview
}

extension HomeDest {
    /// 이 자리에 서는 화면. 법원 탭과 펼친 화면의 사건 판이 같이 쓴다.
    @ViewBuilder
    var screen: some View {
        switch self {
        case .caseDetail(let id): CaseDetailView(caseId: id)
        case .summons: SummonsView()
        case .archive: ArchiveView()
        case .learn: LearnView()
        case .promiseReview: PromiseReviewView()
        }
    }
}

// MARK: - 홈 (기다리는 사건 · 새로 접수하기 · 판례 · 공부)

/// 홈에서 바로 여는 재판 한 건.
private struct TrialTarget: Identifiable {
    let id: String
}

struct HomeView: View {
    @EnvironmentObject var store: Store
    @Binding var path: NavigationPath
    @State private var filingType: CaseType?
    /// 단축어가 넘겨준 사건 제목 (접수 화면에 미리 적힌다)
    @State private var filingTitle = ""
    /// "재판 열기" 로 여는 재판. 끝나서 판결이 났으면 그 사건 화면으로 간다.
    @State private var trial: TrialTarget?
    @State private var lastTrialId: String?
    @ObservedObject private var router = ShortcutRouter.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 두 쪽으로 서면 소환 요청 목록이 옆 판에 늘 서 있다 — 같은 목록으로 가는 길은 그리지 않는다
    @Environment(\.foldLayout) private var fold
    @EnvironmentObject private var pro: LeeoStore
    @State private var lock: ProLock?
    /// 무료로 단축어를 한 번 써 봤는가. 처음 한 번은 그대로 열고, 다음 실행부터 Pro 를 안내한다.
    @AppStorage("pro.triedShortcut") private var triedShortcut = false
    /// 설정 ▸ 앞으로 만들 기능의 "새 디자인" 스위치. 꺼져 있으면 지금 홈(LegacyHomeTiles)을 그린다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    /// 접수 두 칸은 나란히 — 아주 큰 글씨에서는 한 줄에 하나씩
    private var row: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    /// 가장 먼저 열 사건: 하다 멈춘 재판이 있으면 그것, 없으면 목록 맨 위.
    private var nextCase: CourtCase? {
        store.openCases.first { $0.status == .inTrial } ?? store.openCases.first
    }

    var body: some View {
        Group {
            if newDesign {
                newHome
            } else {
                LegacyHomeTiles(filingType: $filingType)
            }
        }
        // 피사계 심도: 접수 시트가 뜬 동안 홈이 뒤로 물러난다
        .leeoDepth(filingType != nil)
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(router.$pending) { action in
            guard let action else { return }
            // 다른 구독자(ContentView 의 탭 전환)도 같은 값을 받은 뒤에 비운다.
            DispatchQueue.main.async { router.pending = nil }
            // Siri · 단축어(접수 · 신고 · 기다리는 재판)는 Pro. Spotlight 에서 사건 하나 여는 건 잠그지 않는다.
            if case .openCase = action {} else if !pro.limits.allows(Pro.Gate.siri) {
                if triedShortcut {
                    filingType = nil
                    lock = .siri
                    return
                }
                triedShortcut = true
            }
            switch action {
            case .file(let type, let title):
                filingTitle = title
                filingType = type
            case .summons:
                filingType = nil
                path = NavigationPath()
                path.append(HomeDest.summons)
            case .openCase(let id):
                filingType = nil
                path = NavigationPath()
                path.append(HomeDest.caseDetail(id))
            }
        }
        #if DEBUG
        .onAppear {
            switch ScreenshotScene.current {
            case .filing: filingType = .civil
            case .paywall: lock = .browse
            default: break
            }
        }
        #endif
        .sheet(item: $filingType, onDismiss: { filingTitle = "" }) { type in
            FilingView(type: type, initialTitle: filingTitle) { newId in
                path.append(HomeDest.caseDetail(newId))
            }
        }
        .fullScreenCover(item: $trial, onDismiss: showVerdictIfDecided) { target in
            TrialFlowView(caseId: target.id)
                .coverConfined()
        }
        .unlockSheet($lock)
    }

    // MARK: 새 홈 (새 디자인을 켰을 때)

    private var newHome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                docket
                Text("새로 접수하기")
                    .scaledFont(17, weight: .bold, relativeTo: .body)
                    .foregroundStyle(.subInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
                row {
                    Button { filingType = .civil } label: {
                        ActionTile(emoji: "😤", title: store.vocab.civilTileTitle,
                                   subtitle: store.vocab.civilTileSub)
                    }
                    Button { filingType = .criminal } label: {
                        ActionTile(emoji: "🚨", title: store.vocab.criminalTileTitle,
                                   subtitle: store.vocab.criminalTileSub)
                    }
                }
                .buttonStyle(.plain)
                VStack(spacing: 0) {
                    NavigationLink(value: HomeDest.archive) {
                        HomeRow(emoji: "📚", title: store.vocab.archiveTileTitle,
                                subtitle: store.vocab.archiveTileSub(store.doneCases.count))
                    }
                    Rectangle().fill(.chip).frame(height: 1).padding(.horizontal, 16)
                    NavigationLink(value: HomeDest.learn) {
                        HomeRow(emoji: "🎓", title: String(localized: "법원 공부하기"),
                                subtitle: String(localized: "역할과 재판 순서 배우기"))
                    }
                }
                .buttonStyle(.plain)
                .background(.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 8)
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.paper.ignoresSafeArea())
    }

    /// 방금 닫은 재판이 판결까지 갔으면 그 사건 화면(판결 · 약속 체크)을 보여 준다.
    private func showVerdictIfDecided() {
        guard let id = lastTrialId, store.courtCase(id)?.status == .decided else { return }
        path.append(HomeDest.caseDetail(id))
    }

    // MARK: 재판을 기다리는 사건

    @ViewBuilder
    private var docket: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let next = nextCase {
                docketHeader
                Text(verbatim: next.title)
                    .scaledFont(20, weight: .bold, relativeTo: .title3)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                PlateRow(plates: store.plates(for: next))
                Button {
                    lastTrialId = next.id
                    trial = TrialTarget(id: next.id)
                } label: {
                    Label(next.status == .inTrial ? store.vocab.trialButtonResume : store.vocab.trialButtonOpen,
                          systemImage: "hammer.fill")
                }
                .buttonStyle(GavelButtonStyle())
                .padding(.top, 2)
            } else {
                Text("지금은 조용해요 🕊️")
                    .scaledFont(18, weight: .bold, relativeTo: .headline)
                    .foregroundStyle(.ink)
                Text("억울한 일이 생기면 아래에서 접수해요.")
                    .scaledFont(17, relativeTo: .body)
                    .foregroundStyle(.subInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// 카드 머리: 기다리는 사건 수. 누르면 전체 목록(소환 요청 보기)으로 간다.
    @ViewBuilder
    private var docketHeader: some View {
        let count = Text(store.vocab.summonsTileSub(store.openCases.count))
            .scaledFont(17, weight: .heavy, relativeTo: .body)
            .foregroundStyle(Color.accentColor)
        if fold.isUnfolded {
            count
        } else {
            NavigationLink(value: HomeDest.summons) {
                HStack(spacing: 6) {
                    count
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.subInk)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -8)
            .accessibilityHint(Text(verbatim: store.vocab.summonsTileTitle))
        }
    }
}

/// 새로 접수하기의 한 칸.
struct ActionTile: View {
    let emoji: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(emoji).scaledFont(28, relativeTo: .largeTitle)
                .accessibilityHidden(true)
            Text(title)
                .scaledFont(17, weight: .bold, relativeTo: .body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .scaledFont(17, relativeTo: .body)
                .foregroundStyle(.subInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        // 음성 명령은 제목만 말해도 누를 수 있게
        .accessibilityInputLabels([Text(verbatim: title)])
    }
}

/// 홈 아래쪽의 한 줄 (판례 보기 · 법원 공부하기).
struct HomeRow: View {
    let emoji: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Text(emoji).scaledFont(24, relativeTo: .title2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(17, weight: .bold, relativeTo: .body)
                    .foregroundStyle(.ink)
                Text(subtitle)
                    .scaledFont(17, relativeTo: .body)
                    .foregroundStyle(.subInk)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.subInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityInputLabels([Text(verbatim: title)])
    }
}

// MARK: - 사건 한 줄 (목록용)

struct CaseRow: View {
    @EnvironmentObject var store: Store
    let courtCase: CourtCase

    var body: some View {
        HStack(spacing: 12) {
            Text(courtCase.type.badgeEmoji).scaledFont(28, relativeTo: .largeTitle)
                .accessibilityLabel(store.vocab.typeName(courtCase.type))
            // 상태 배지는 제목 줄에만 선다. 아랫글까지 배지 옆에 가두면 "서준 vs…" 로 상대 이름이 잘린다.
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(courtCase.title)
                        .scaledFont(17, weight: .semibold, relativeTo: .body)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    StatusBadge(courtCase: courtCase)
                }
                Text(String(localized: "\(courtCase.caseNo) · \(store.memName(courtCase.roles.accuser)) vs \(store.memName(courtCase.roles.accused))", comment: "Case row: case number, plaintiff vs defendant"))
                    .scaledFont(17, relativeTo: .body)
                    .foregroundStyle(.subInk)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct StatusBadge: View {
    @EnvironmentObject var store: Store
    let courtCase: CourtCase

    var body: some View {
        InkBadge(text: store.vocab.statusText(courtCase))
    }
}

// MARK: - 소환 요청 (재판을 기다리는 사건)

struct SummonsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        CourtList {
            if store.openCases.isEmpty {
                EmptyNotice(emoji: "🕊️", text: String(localized: "재판을 기다리는 사건이 없어요.\n평화로운 우리 집!"))
            } else {
                Section {
                    ForEach(store.openCases) { c in
                        NavigationLink(value: HomeDest.caseDetail(c.id)) {
                            CaseRow(courtCase: c)
                        }
                    }
                }
            }
        }
        .navigationTitle(store.vocab.summonsTileTitle)
    }
}

// MARK: - 판례 (끝난 사건)

struct ArchiveView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject private var pro: LeeoStore
    @State private var lock: ProLock?

    var body: some View {
        CourtList {
            if store.doneCases.isEmpty {
                EmptyNotice(emoji: "📚", text: String(localized: "아직 끝난 사건이 없어요."))
            } else {
                // 약속 돌아보기 (Pro). 약속을 한 번이라도 정한 집에만 보인다.
                if store.data.promiseTally.total > 0 {
                    Section {
                        if pro.limits.allows(Pro.Gate.promiseReview) {
                            NavigationLink(value: HomeDest.promiseReview) {
                                PromiseReviewEntry(tally: store.data.promiseTally, locked: false)
                            }
                        } else {
                            Button { lock = .promiseReview } label: {
                                PromiseReviewEntry(tally: store.data.promiseTally, locked: true)
                            }
                        }
                    }
                }
                Section {
                    ForEach(store.doneCases) { c in
                        NavigationLink(value: HomeDest.caseDetail(c.id)) {
                            CaseRow(courtCase: c)
                        }
                    }
                }
            }
        }
        .navigationTitle("우리 집 판례")
        .unlockSheet($lock)
    }
}

struct EmptyNotice: View {
    let emoji: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Text(emoji).scaledFont(38, relativeTo: .largeTitle)
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(17, relativeTo: .body)
                .foregroundStyle(.subInk)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .listRowBackground(Color.clear)
    }
}
