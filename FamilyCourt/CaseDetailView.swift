import SwiftUI
import LeeoKit

/// 판결로 마무리한 다툼이 이만큼 쌓였을 때 응원을 부탁한다. 큰 것부터.
enum FamilyCourtTipMoments {
    static let decided = [30, 10, 5]

    static func reached(decided total: Int) -> [LeeoTipMoment] {
        decided.filter { total >= $0 }.map { threshold in
            LeeoTipMoment(id: "decided.\(threshold)",
                          message: String(localized: "지금까지 우리 집 다툼 \(total)건을 판결로 풀었어요",
                                          locale: .app,
                                          comment: "Tip ask card: number of family disputes settled with a verdict"))
        }
    }
}

/// 사건 허브 — 한 사건의 접수 → 재판 → 판결 → 약속을 이 화면에서 끝까지 보조해요.
struct CaseDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let caseId: String
    @State private var showTrial = false
    @State private var confirmDelete = false
    @EnvironmentObject private var pro: LeeoStore
    @State private var lock: ProLock?
    /// 세 번째 판결 뒤 판결 화면에서 Pro 를 한 번만 알린다.
    @AppStorage("pro.verdictNudgeShown") private var verdictNudgeShown = false
    @State private var showsNudge = false
    /// 설정 ▸ 앞으로 만들 기능의 "새 디자인" 스위치. 꺼져 있으면 역할을 지금처럼 한 줄씩 보인다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    var body: some View {
        if let c = store.courtCase(caseId) {
            ScrollViewReader { proxy in
            CourtList {
                headerSection(c)
                rolesSection(c)
                contentSection(c)
                if c.status != .decided || !c.defense.isEmpty { defenseSection(c) }
                if c.status != .decided || !c.jury.isEmpty { jurySection(c) }
                if let v = c.verdict { verdictSection(c, v).id("verdict") }
                if c.status == .decided {
                    if showsNudge {
                        proNudgeSection
                    } else if pro.hasPro, let tipJar = pro.tipJar {
                        // 방금 판결이 난 자리. Pro 를 가진 집에만, 풀어낸 다툼이 숫자로 보일 때 드물게 응원을 부탁한다.
                        LeeoTipAskSlot<FamilyCourtSpec>(tipJar: tipJar,
                                                        reached: FamilyCourtTipMoments.reached(decided: store.doneCases.count))
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
                actionSection(c)
            }
            #if DEBUG
            .onAppear {
                switch ScreenshotScene.current {
                case .trial: showTrial = true
                case .verdict:
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo("verdict", anchor: .center) }
                default: break
                }
            }
            #endif
            }
            // 조명 변화: 약속까지 다 끝난 사건이면 화면에 따뜻한 빛이 든다
            .leeoWarmth(progress(c) == 4)
            .navigationTitle(c.caseNo)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear(perform: nudgeIfDue)
            .onChange(of: store.doneCases.count) { nudgeIfDue() }
            .unlockSheet($lock)
            .fullScreenCover(isPresented: $showTrial) {
                TrialFlowView(caseId: caseId)
                    .coverConfined()
            }
            .confirmationDialog("이 사건을 삭제할까요?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("삭제하기", role: .destructive) {
                    store.deleteCase(caseId)
                    dismiss()
                }
            }
        } else {
            Text("사건을 찾을 수 없어요")
                .foregroundStyle(.subInk)
        }
    }

    // MARK: - Pro 안내 (세 번째 판결 뒤 한 번)

    private func nudgeIfDue() {
        guard !verdictNudgeShown, !pro.hasPro, store.doneCases.count >= 3,
              store.courtCase(caseId)?.status == .decided else { return }
        verdictNudgeShown = true
        showsNudge = true
    }

    private var proNudgeSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("판결이 벌써 \(store.doneCases.count)건 쌓였어요. 재판은 언제나 무료예요. 식구가 많고 법이 많은 집이라면 Pro도 둘러보세요.",
                     comment: "Case screen, once after the third verdict. %lld = number of verdicts")
                    .fixedSize(horizontal: false, vertical: true)
                Button { lock = .browse } label: {
                    Label("억울해요 Pro 알아보기", systemImage: "crown.fill")
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 개요 + 진행 단계

    private func headerSection(_ c: CourtCase) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(verbatim: c.createdAt)
                        .font(.body)
                        .foregroundStyle(.subInk)
                    TypeBadge(type: c.type)
                }
                Text(c.title)
                    .font(.title3.bold())
                StepTrack(current: progress(c))
                Text(nextTodo(c))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.chip, in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(.vertical, 4)
        }
    }

    private func progress(_ c: CourtCase) -> Int {
        // 단계: 0 접수 → 1 재판 → 2 판결 → 3 약속 (4 = 모두 끝)
        guard c.status == .decided else { return 1 }
        if let v = c.verdict, !v.penalty.isEmpty, !v.penaltyDone { return 3 }
        return 4
    }

    private func nextTodo(_ c: CourtCase) -> String {
        let v = store.vocab
        switch c.status {
        case .waiting:
            return String(localized: "👉 다음 할 일: 가족을 모아 재판을 열어요. \(v.judge) \(store.memName(c.roles.judge)) 님이 진행해요.")
        case .inTrial:
            return String(localized: "👉 재판이 진행 중이에요. 이어서 진행해 주세요!")
        case .decided:
            if let verdict = c.verdict, !verdict.penalty.isEmpty, !verdict.penaltyDone {
                return String(localized: "👉 다음 할 일: \(store.memName(c.roles.accused)) 님이 약속을 지키면 아래에 체크해요.")
            }
            return String(localized: "🎉 이 사건은 모두 끝났어요. 서로 안아주고 화해했나요?")
        }
    }

    // MARK: - 역할

    private func rolesSection(_ c: CourtCase) -> some View {
        let v = store.vocab
        return Section(header: Text("이 사건의 역할: \(v.ga(v.accuser(c.type))) 정했어요")) {
            if newDesign {
                PlateRow(plates: store.plates(for: c))
                    .padding(.vertical, 4)
            } else {
                LegacyRoleRows(courtCase: c)
            }
        }
    }

    // MARK: - 사건 내용

    private func contentSection(_ c: CourtCase) -> some View {
        Section("사건 내용") {
            InfoRow(icon: "📄", text: c.desc.isEmpty ? String(localized: "(적은 내용이 없어요)") : c.desc)
            if !c.lawIds.isEmpty {
                InfoRow(icon: "📜", text: String(localized: "어긴 법: \(store.lawLabels(c.lawIds))"))
            }
            if !c.want.isEmpty {
                InfoRow(icon: "🎯", text: "\(store.vocab.wantShort(c.type)): \(c.want)")
            }
        }
    }

    // MARK: - 피고의 이야기 — 고소한 쪽 글만 남지 않게, 판결 전까지 피고가 직접 적는다

    private func defenseSection(_ c: CourtCase) -> some View {
        Section {
            if c.status == .decided {
                InfoRow(icon: "📝", text: c.defense)
            } else {
                TextField("정말 그런 일이 있었나요? 내 생각을 써 주세요.",
                          text: Binding(get: { store.courtCase(caseId)?.defense ?? "" },
                                        set: { text in store.update(caseId) { $0.defense = text } }),
                          axis: .vertical)
                    .lineLimit(2...8)
            }
        } header: {
            Text("\(store.vocab.accused(c.type))의 이야기")
        } footer: {
            if c.status != .decided {
                Text("배심원에게도 함께 보여요.").foregroundStyle(.subInk)
            }
        }
    }

    // MARK: - 배심원 (링크로 부르기 → ClipInvite.swift)

    private func jurySection(_ c: CourtCase) -> some View {
        Section {
            JuryVoteRows(courtCase: c)
            if c.status != .decided {
                ShareLink(item: store.summons(for: c).url,
                          message: Text("우리 집 법정에 배심원으로 불렀어요. 사건을 보고 판결을 보내 주세요.")) {
                    Label("배심원 부르기", systemImage: "envelope.badge")
                }
            }
        } header: {
            Text("배심원 판결")
        } footer: {
            if c.status != .decided {
                Text("앱이 없어도 링크를 열어 사건을 보고 판결을 보내요.").foregroundStyle(.subInk)
            }
        }
    }

    // MARK: - 판결

    private func verdictSection(_ c: CourtCase, _ v: Verdict) -> some View {
        Section("판결") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("판결일 \(v.decidedAt) · \(store.vocab.judge) \(store.memName(v.judge))")
                        .font(.body)
                        .foregroundStyle(.subInk)
                    VerdictBadge(courtCase: c)
                }
                Text(verbatim: "📜 \(v.text)")
                    .scaledFont(17, relativeTo: .body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.chip, in: RoundedRectangle(cornerRadius: 10))
            }
            .padding(.vertical, 4)

            if !v.penalty.isEmpty {
                Toggle(isOn: Binding(
                    get: { v.penaltyDone },
                    set: { done in store.update(caseId) { $0.verdict?.penaltyDone = done } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(store.vocab.penaltyShort(c.type)): \(v.penalty)")
                            .scaledFont(17, relativeTo: .body)
                            .strikethrough(v.penaltyDone)
                            .foregroundStyle(v.penaltyDone ? .subInk : .ink)
                        // 약속한 날 (그때 알림이 간다)
                        if let at = v.promiseAt, !v.penaltyDone {
                            Label(at.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: .app)), systemImage: "bell")
                                .scaledFont(17, relativeTo: .body)
                                .foregroundStyle(.subInk)
                        }
                    }
                }
                .tint(.gavel)
            }
        }
    }

    // MARK: - 행동

    @ViewBuilder
    private func actionSection(_ c: CourtCase) -> some View {
        if c.status != .decided {
            Section {
                Button {
                    showTrial = true
                } label: {
                    Label(c.status == .inTrial ? store.vocab.trialButtonResume : store.vocab.trialButtonOpen,
                          systemImage: "hammer.fill")
                }
                .gavelRow()
            }
        }
        Section {
            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Text("이 사건 삭제하기")
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - 작은 부품들

/// 크기를 정해 둔 글씨도 '더 큰 텍스트'를 따라 커지게 — 평소 크기와 비율은 그대로.
private struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                    relativeTo style: Font.TextStyle = .body) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design, relativeTo: style))
    }

    /// 화면에 다 들어가면 그대로, 아주 큰 글씨로 넘치면 스크롤되게
    func scrollIfNeeded() -> some View {
        ViewThatFits(in: .vertical) {
            self
            ScrollView { self }
        }
    }
}

struct InfoRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(icon)
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(17, relativeTo: .body)
                .foregroundStyle(.subInk)
        }
    }
}

struct TypeBadge: View {
    @EnvironmentObject var store: Store
    let type: CaseType

    var body: some View {
        InkBadge(text: "\(type.badgeEmoji) \(store.vocab.typeName(type))")
    }
}

/// 배심원들이 보낸 판결 — 한 사람에 한 줄.
struct JuryVoteRows: View {
    @EnvironmentObject var store: Store
    let courtCase: CourtCase

    var body: some View {
        ForEach(courtCase.jury, id: \.self) { vote in
            HStack {
                Text(vote.name.isEmpty ? String(localized: "배심원") : vote.name)
                Spacer()
                InkBadge(text: store.vocab.verdictBadge(vote.result))
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// 판결 결과 — 색으로 가르지 않고 그림 글자와 글로 말한다 (⚡ 유죄 · 🕊️ 무죄 · 🤗 선처).
struct VerdictBadge: View {
    @EnvironmentObject var store: Store
    let courtCase: CourtCase

    var body: some View {
        InkBadge(text: store.vocab.verdictBadge(courtCase.verdict?.result ?? ""))
    }
}

/// 접수 → 재판 → 판결 → 약속 진행 트랙
struct StepTrack: View {
    let current: Int   // 0...4 (4면 모두 완료)

    private let steps: [(emoji: String, label: String)] = [
        ("📮", String(localized: "접수", comment: "Case progress step: filed")),
        ("🔨", String(localized: "재판", comment: "Case progress step: trial")),
        ("📜", String(localized: "판결", comment: "Case progress step: verdict")),
        ("🤝", String(localized: "약속", comment: "Case progress step: promise kept"))
    ]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<4, id: \.self) { i in
                if i > 0 {
                    Rectangle()
                        .fill(lineColor(i))
                        .frame(height: 2.5)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 13)
                        .padding(.horizontal, -2)
                }
                dot(i)
            }
        }
        // 네 칸이 한 줄에 서야 하는 트랙 — 큰 글씨에서도 여기까지만 키운다 (VoiceOver 는 단계마다 읽어 준다)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func dot(_ i: Int) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(i < current ? Color.gavel : Color.chip)
                    .frame(width: 28, height: 28)
                if i == current {
                    // 지금 단계는 색을 채우지 않고 나무색 테로 두른다
                    Circle().strokeBorder(.gavel, lineWidth: 2.5).frame(width: 28, height: 28)
                }
                if i < current {
                    Image(systemName: "checkmark")
                        .scaledFont(12, weight: .bold, relativeTo: .caption)
                        .foregroundStyle(.onGavel)
                } else {
                    Text(steps[i].emoji).scaledFont(17, relativeTo: .body)
                }
            }
            Text(steps[i].label)
                .scaledFont(17, weight: i == current ? .bold : .medium, relativeTo: .body)
                .foregroundStyle(i == current ? .ink : .subInk)
                .lineLimit(1)
                .fixedSize()   // 긴 말(독일어 등)이 "…" 로 잘리지 않게 — 잇는 선이 대신 줄어든다
        }
        // VoiceOver: 그림 글자와 체크 표시 대신 "재판, 지금 단계"처럼 읽어 준다.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(steps[i].label)
        .accessibilityValue(i < current ? Text("끝남") : (i == current ? Text("지금 단계") : Text("아직")))
    }

    private func lineColor(_ i: Int) -> Color {
        i <= current ? .gavel : .chip
    }
}
