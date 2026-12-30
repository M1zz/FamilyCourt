import Combine
import SwiftUI
import LeeoKit

/// 재판 세션 — 역할 확인 → 재판 진행 → 판결 선고까지 한 번에 진행해요.
struct TrialFlowView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    let caseId: String
    /// 설정 ▸ 앞으로 만들 기능의 "새 디자인" 스위치. 꺼져 있으면 지금 재판 진행(LegacyTrialRunView)을 그린다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    private enum Phase { case prep, run, verdict }
    @State private var phase: Phase

    init(caseId: String) {
        self.caseId = caseId
        var start: Phase = Store.shared.courtCase(caseId)?.resumesMidTrial == true ? .run : .prep
        #if DEBUG
        if ScreenshotScene.current == .trial { start = .run }
        #endif
        _phase = State(initialValue: start)
    }

    var body: some View {
        NavigationStack {
            if let c = store.courtCase(caseId) {
                switch phase {
                case .prep:
                    TrialPrepView(courtCase: c) {
                        phase = .run
                    } onCancel: {
                        dismiss()
                    }
                case .run:
                    let onFinish = { phase = .verdict }
                    let onPause = { dismiss() }   // 멈춘 단계는 넘길 때마다 사건에 적어 둔다
                    if newDesign {
                        TrialRunView(courtCase: c, onFinish: onFinish, onPause: onPause)
                    } else {
                        LegacyTrialRunView(courtCase: c, onFinish: onFinish, onPause: onPause)
                    }
                case .verdict:
                    VerdictFormView(courtCase: c) {
                        dismiss()
                    }
                }
            } else {
                Text("사건을 찾을 수 없어요").foregroundStyle(.subInk)
            }
        }
        .interactiveDismissDisabled()
    }
}

// MARK: - 1단계: 역할 확인 (피고는 변호인을 고를 수 있어요)

struct TrialPrepView: View {
    @EnvironmentObject var store: Store

    let courtCase: CourtCase
    var onStart: () -> Void
    var onCancel: () -> Void

    @State private var lawyer = ""
    @State private var clerk = ""
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    private var helperCandidates: [Member] {
        store.data.members.filter {
            $0.id != courtCase.roles.judge &&
            $0.id != courtCase.roles.accuser &&
            $0.id != courtCase.roles.accused
        }
    }

    var body: some View {
        CourtForm {
            Section(header: Text("이 사건의 역할"),
                    footer: Text("역할은 재판을 신청한 사람이 이미 정했어요. 재판에 넘겨지는 사람은 자기를 도와줄 \(store.vocab.eul(store.vocab.lawyer)) 고를 수 있어요!").foregroundStyle(.subInk)) {
                if newDesign {
                    PlateRow(plates: Array(store.plates(for: courtCase).prefix(3)))
                        .padding(.vertical, 4)
                } else {
                    LegacyRoleRows(courtCase: courtCase, helpers: false)
                }
            }

            Section("도와주는 역할 (없어도 돼요)") {
                Picker("🛡️ " + store.vocab.lawyer, selection: $lawyer) {
                    Text("(없음)").tag("")
                    ForEach(helperCandidates) { m in
                        Text(verbatim: "\(m.emoji) \(m.name)").tag(m.id)
                    }
                }
                Picker("✍️ " + store.vocab.clerk, selection: $clerk) {
                    Text("(없음)").tag("")
                    ForEach(store.data.members.filter {
                        $0.id != courtCase.roles.accuser && $0.id != courtCase.roles.accused
                    }) { m in
                        Text(verbatim: "\(m.emoji) \(m.name)").tag(m.id)
                    }
                }
            }

            Section {
                Button {
                    store.update(courtCase.id) {
                        $0.roles.lawyer = lawyer
                        $0.roles.clerk = clerk
                        $0.status = .inTrial
                    }
                    SoundPlayer.shared.gavel()
                    onStart()
                } label: {
                    Label("재판 시작!", systemImage: "hammer.fill")
                }
                .gavelRow()
            }
        }
        .navigationTitle("🎭 역할 확인")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { onCancel() } label: { Label("닫기", systemImage: "xmark") }
            }
        }
        .onAppear {
            lawyer = courtCase.roles.lawyer
            clerk = courtCase.roles.clerk
        }
    }
}

// MARK: - 2단계: 재판 진행 (대본 · 타이머 · 의사봉)

struct TrialRunView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    let courtCase: CourtCase
    var onFinish: () -> Void
    var onPause: () -> Void

    @State private var stepIdx = 0
    @State private var remaining = 0
    @State private var timerOn = false
    /// 이 단계에서 의사봉을 두드린 횟수. 세 번이면 다음 단계로 넘어간다.
    @State private var knocks = 0
    @State private var confirmPause = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private static let knocksToAdvance = 3

    private var steps: [TrialStep] { store.trialSteps(for: courtCase) }

    var body: some View {
        let step = steps[min(stepIdx, steps.count - 1)]

        VStack(spacing: 0) {
            topBar
            progress(step)

            ScrollView {
                VStack(spacing: 20) {
                    // 대사 카드: 누가 말할 차례인지 명패로, 대사는 크게
                    VStack(alignment: .leading, spacing: 14) {
                        PlateRow(plates: step.speakers)
                        Text(step.script)
                            .scaledFont(19, weight: .medium, relativeTo: .title3)
                            .lineSpacing(6)
                            .foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(16)
                    .background(.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    if step.timer != nil {
                        timerView
                    }

                    if step.gavel {
                        gavelView
                    }
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }

            // 이전 / 다음. 의사봉이 나오는 단계는 의사봉이 "다음"이라, 두드리지 않고 넘어가는 길만 작게 둔다.
            HStack(spacing: 10) {
                if stepIdx > 0 {
                    Button {
                        move(-1)
                    } label: {
                        Text("← 이전")
                    }
                    .buttonStyle(ChipButtonStyle(wide: !step.gavel))
                    .accessibilityLabel(Text("이전"))
                }

                if step.gavel {
                    Button {
                        move(1)
                    } label: {
                        Text("두드리지 않고 다음으로")
                    }
                    .buttonStyle(ChipButtonStyle())
                } else {
                    Button {
                        move(1)
                    } label: {
                        if stepIdx == steps.count - 1 { Text("판결 내리러 가기 📜") } else { Text("다음 →") }
                    }
                    .buttonStyle(GavelButtonStyle())
                    .accessibilityLabel(stepIdx == steps.count - 1 ? Text("판결 내리러 가기 📜") : Text("다음"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: 640)
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(courtCase.caseNo)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("재판을 잠시 멈출까요?", isPresented: $confirmPause, titleVisibility: .visible) {
            Button("재판 잠시 멈추기") { onPause() }
        }
        .onAppear {
            stepIdx = min(max(courtCase.trialStep, 0), steps.count - 1)
            #if DEBUG
            if let start = ScreenshotScene.arg("FCStep").flatMap(Int.init) {
                stepIdx = min(max(start, 0), steps.count - 1)
            }
            #endif
            resetTimer()
        }
        .onChange(of: stepIdx) {
            knocks = 0
            resetTimer()
            store.update(courtCase.id) { $0.trialStep = stepIdx }
        }
        .onReceive(ticker) { _ in
            guard timerOn, remaining > 0 else { return }
            remaining -= 1
            if remaining == 0 {
                timerOn = false
                SoundPlayer.shared.beep()
            }
        }
    }

    /// 위쪽 줄: 왼쪽에 멈추기, 가운데 사건번호.
    /// 멈추기는 실수로 누르지 않게 위쪽 구석에 두고, 누르면 한 번 더 묻는다.
    private var topBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                pauseButton
                Spacer(minLength: 0)
                caseNumber
                Spacer(minLength: 0)
                // 사건번호가 한가운데 오도록 오른쪽에 같은 너비를 비워 둔다
                pauseButton.hidden().accessibilityHidden(true)
            }
            // 아주 큰 글씨에서는 겹치지 않게 두 줄로
            VStack(alignment: .leading, spacing: 6) {
                pauseButton
                caseNumber
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(maxWidth: 640)
    }

    private var caseNumber: some View {
        Text(verbatim: courtCase.caseNo)
            .scaledFont(17, weight: .bold, relativeTo: .headline)
            .foregroundStyle(.ink)
            .lineLimit(1)
            .fixedSize()
    }

    private var pauseButton: some View {
        Button { confirmPause = true } label: {
            Label("멈추기", systemImage: "pause.fill")
        }
        .buttonStyle(ChipButtonStyle(wide: false))
        .scaledFont(17, weight: .semibold, relativeTo: .body)
        .accessibilityLabel(Text("재판 잠시 멈추기"))
        .accessibilityInputLabels([Text("멈추기")])
    }

    /// 진행 막대: 단계 수만큼 칸, 지난 만큼 나무색. 아래에 "1/8 · 개정 선언".
    private func progress(_ step: TrialStep) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Capsule()
                        .fill(i <= stepIdx ? Color.gavel : Color.chip)
                        .frame(height: 6)
                }
            }
            Text(verbatim: "\(stepIdx + 1)/\(steps.count) · \(step.title)")
                .scaledFont(17, weight: .bold, relativeTo: .body)
                .foregroundStyle(.ink)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .frame(maxWidth: 640, alignment: .leading)
        // 막대 색 대신 "몇 번째 단계, 무슨 단계"로 읽어 준다
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("진행"))
        .accessibilityValue(Text(verbatim: "\(stepIdx + 1)/\(steps.count), \(step.title)"))
        .accessibilityAddTraits(.isHeader)
    }

    private var timerView: some View {
        VStack(spacing: 8) {
            Text(timeText)
                .scaledFont(56, weight: .bold, design: .rounded, relativeTo: .largeTitle)
                .monospacedDigit()
                .foregroundStyle(remaining <= 10 && remaining > 0 && timerOn ? .red : .ink)
                .accessibilityLabel("남은 시간")
                .accessibilityValue("\(remaining / 60)분 \(remaining % 60)초")
            HStack(spacing: 8) {
                Button {
                    if !timerOn && remaining == 0 { resetTimer() }
                    timerOn.toggle()
                } label: {
                    if timerOn { Text("⏸ 멈춤") } else { Text("▶ 시작") }
                }
                .buttonStyle(GavelButtonStyle(wide: false))
                .accessibilityLabel(timerOn ? Text("타이머 멈추기") : Text("타이머 시작"))
                Button("↺ 다시") {
                    timerOn = false
                    resetTimer()
                }
                .buttonStyle(ChipButtonStyle(wide: false))
                .accessibilityLabel("타이머 처음부터")
                Button("+30초") { remaining += 30 }
                    .buttonStyle(ChipButtonStyle(wide: false))
                    .accessibilityLabel("30초 더하기")
            }
            .scaledFont(17, weight: .semibold, relativeTo: .body)
        }
    }

    /// 의사봉: 누를 때마다 탕 소리. 세 번 두드리면 다음 단계로 넘어간다.
    private var gavelView: some View {
        VStack(spacing: 10) {
            Button {
                knock()
            } label: {
                Image("GavelFace")
                    .resizable()
                    .scaledToFit()
                    .padding(26)
                    .frame(width: 168, height: 168)
                    .background(.chip, in: Circle())
                    .overlay(Circle().strokeBorder(.gavel, lineWidth: 3))
                    .contentShape(Circle())
            }
            .buttonStyle(KnockButtonStyle())
            .accessibilityLabel("의사봉 두드리기")
            .accessibilityValue(Text(verbatim: "\(min(knocks, Self.knocksToAdvance))/\(Self.knocksToAdvance)"))
            // VoiceOver 로는 한 번만 눌러도 넘어간다
            .accessibilityHint(voiceOver ? Text("다음") : Text("의사봉을 세 번 두드리면 다음으로 넘어가요"))

            HStack(spacing: 10) {
                ForEach(0..<Self.knocksToAdvance, id: \.self) { i in
                    Text("탕!", comment: "Sound of one gavel knock; shown three times, each lights up as the gavel is tapped")
                        .scaledFont(20, weight: i < knocks ? .heavy : .regular, relativeTo: .title3)
                        .foregroundStyle(i < knocks ? Color.accentColor : Color.subInk)
                }
            }
            .accessibilityHidden(true)

            Text("의사봉을 세 번 두드리면 다음으로 넘어가요")
                .scaledFont(17, relativeTo: .body)
                .foregroundStyle(.subInk)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private func knock() {
        guard knocks < Self.knocksToAdvance else { return }
        SoundPlayer.shared.gavel()
        knocks = voiceOver ? Self.knocksToAdvance : knocks + 1
        guard knocks == Self.knocksToAdvance else { return }
        // 세 번째 "탕!"이 보이고 들린 뒤에 넘어간다
        let from = stepIdx
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            if stepIdx == from { move(1) }
        }
    }

    private var timeText: String {
        String(format: "%d:%02d", remaining / 60, remaining % 60)
    }

    private func resetTimer() {
        timerOn = false
        remaining = steps[min(stepIdx, steps.count - 1)].timer ?? 0
    }

    private func move(_ delta: Int) {
        let next = stepIdx + delta
        if next < 0 { return }
        if next >= steps.count {
            timerOn = false
            onFinish()
            return
        }
        stepIdx = next
    }
}

/// 의사봉 단추: 누르는 동안 살짝 흐려진다 (그림자 · 입체 효과 없이).
private struct KnockButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - 3단계: 판결 선고

struct VerdictFormView: View {
    @EnvironmentObject var store: Store

    let courtCase: CourtCase
    var onDone: () -> Void

    @State private var result = ""
    @State private var text = ""
    @State private var penalty = ""
    @State private var promiseAt: Date?
    @State private var showEmptyAlert = false
    @State private var showSuggestions = false

    var body: some View {
        CourtForm {
            // 링크로 부른 배심원의 판결 — 판사가 정하기 전에 본다.
            if !courtCase.jury.isEmpty {
                Section("배심원 판결") { JuryVoteRows(courtCase: courtCase) }
            }
            Section(header: Text(store.vocab.verdictResultLabel),
                    footer: Text("\(store.vocab.ga(store.vocab.judge)) 양쪽 이야기를 잘 듣고 공정하게 정해요.").foregroundStyle(.subInk)) {
                Picker("결과", selection: $result) {
                    ForEach(store.vocab.verdictOptions(courtCase.type)) { option in
                        Text(option.label).tag(option.value)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            }

            Section(store.vocab.verdictTextLabel) {
                TextEditor(text: $text)
                    .accessibilityLabel(Text(verbatim: store.vocab.verdictTextLabel))
                    .frame(minHeight: 100)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("예: 내 과자를 허락 없이 먹어 제2조를 어겼으므로...")
                                .foregroundColor(Color(.placeholderText))
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
            }

            Section(header: Text(store.vocab.penaltyLabel(courtCase.type)),
                    footer: Text("벌칙은 짧고 지킬 수 있게! \(store.vocab.ga(store.vocab.accused(courtCase.type))) 스스로 제안한 벌칙이 가장 잘 지켜져요.").foregroundStyle(.subInk)) {
                TextField(penaltyPrompt, text: $penalty)
                Button {
                    showSuggestions = true
                } label: {
                    Label("추천 벌칙 보기", systemImage: "lightbulb.fill")
                }
                // 약속한 날에 알림 — 무료 (→ ComebackReminder.swift)
                if !penalty.trimmingCharacters(in: .whitespaces).isEmpty {
                    PromiseDateRows(date: $promiseAt)
                }
            }

            Section {
                Button {
                    saveVerdict()
                } label: {
                    Label("판결 확정 (탕탕탕!)", systemImage: "hammer.fill")
                }
                .gavelRow()
            }
        }
        // 피사계 심도: 추천 벌칙 시트가 뜬 동안 판결 양식이 뒤로 물러난다
        .leeoDepth(showSuggestions)
        .navigationTitle(store.vocab.verdictFormTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if result.isEmpty {
                result = store.vocab.verdictOptions(courtCase.type).first?.value ?? ""
            }
        }
        .alert("판결문을 써 주세요", isPresented: $showEmptyAlert) {
            Button("알겠어요", role: .cancel) {}
        }
        .sheet(isPresented: $showSuggestions) {
            PenaltySuggestionsView { picked in
                penalty = picked
            }
        }
    }

    private var penaltyPrompt: String {
        guard courtCase.type == .criminal, !courtCase.want.isEmpty else {
            return String(localized: "예: 사과 편지 쓰기, 설거지 3번 돕기")
        }
        let v = store.vocab
        return String(localized: "\(v.accuser(.criminal))의 \(v.wantShort(.criminal)): \(courtCase.want)",
                      comment: "Placeholder: prosecutor's demanded penalty")
    }

    private func saveVerdict() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showEmptyAlert = true
            return
        }
        store.update(courtCase.id) {
            $0.verdict = Verdict(
                result: result,
                text: trimmed,
                penalty: penalty.trimmingCharacters(in: .whitespaces),
                penaltyDone: false,
                decidedAt: store.todayString(),
                judge: $0.roles.judge,
                promiseAt: penalty.trimmingCharacters(in: .whitespaces).isEmpty ? nil : promiseAt
            )
            $0.status = .decided
        }
        SoundPlayer.shared.gavel()
        // 허브 품질 탭의 '핵심 기능' 칸 (docs/usage-spec.json 의 coreAction)
        LeeoAnalyticsCenter.track(.custom(name: "verdict_delivered", parameters: [:]))
        onDone()
    }
}

// MARK: - 추천 벌칙 고르기 (처벌보다 회복이 먼저!)

struct PenaltySuggestionsView: View {
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void

    var body: some View {
        NavigationStack {
            CourtList {
                Section {
                    Text("좋은 벌칙은 잘못을 되돌리고 마음을 회복하는 거예요. 위에 있을수록 교육 효과가 커요. 골라서 우리 집에 맞게 고쳐 써도 좋아요!")
                        .font(.body)
                        .foregroundStyle(.subInk)
                }
                ForEach(PenaltyCategory.all) { category in
                    Section(header: Text(verbatim: "\(category.emoji) \(category.title)"),
                            footer: Text(category.hint).foregroundStyle(.subInk)) {
                        ForEach(category.items, id: \.self) { item in
                            Button {
                                onPick(item)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(item)
                                        .foregroundStyle(.ink)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .accessibilityHint("이 벌칙을 판결에 넣어요")
                        }
                    }
                }
            }
            .navigationTitle("💡 추천 벌칙")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("닫기", systemImage: "xmark") }
                }
            }
        }
    }
}
