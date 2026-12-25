import Combine
import SwiftUI
import LeeoKit

// 지금 화면 (새 디자인을 켜지 않았을 때) — 홈의 타일, 역할 줄, 재판 진행.
// 새 디자인은 설정 ▸ 앞으로 만들 기능의 "새 디자인" 스위치(`LeeoPreview.key("design.new")`)를 켰을 때만 보인다.
// 새 디자인을 모두에게 내는 배포에서 이 파일을 지운다 (부르는 자리의 `newDesign` 갈래도 함께).

// MARK: - 홈 (액션 런처)

struct LegacyHomeTiles: View {
    @EnvironmentObject var store: Store
    @Binding var filingType: CaseType?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 넓은 아이패드의 왼쪽 판은 아이폰보다 훨씬 길다 — 타일이 끝까지 늘어나지 않게 아이폰 한 화면 높이로 묶는다
    @Environment(\.isWidePadPanes) private var widePad
    /// 두 쪽으로 서면 소환 요청 목록이 옆 판에 늘 서 있다 — 같은 목록을 여는 타일은 그리지 않는다
    @Environment(\.foldLayout) private var fold

    /// 타일 두 개씩 한 줄 — 아주 큰 글씨에서는 한 줄에 하나씩, 화면을 넘치면 스크롤
    private var row: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        VStack(spacing: 12) {
            row {
                Button { filingType = .civil } label: {
                    LegacyActionTile(emoji: "😤", title: store.vocab.civilTileTitle,
                                     subtitle: store.vocab.civilTileSub,
                                     gradient: [Color(red: 0, green: 0.48, blue: 1), Color(red: 0.35, green: 0.34, blue: 0.84)])
                }
                Button { filingType = .criminal } label: {
                    LegacyActionTile(emoji: "🚨", title: store.vocab.criminalTileTitle,
                                     subtitle: store.vocab.criminalTileSub,
                                     gradient: [Color(red: 1, green: 0.23, blue: 0.19), Color(red: 1, green: 0.58, blue: 0)])
                }
            }
            row {
                if !fold.isUnfolded {
                    NavigationLink(value: HomeDest.summons) {
                        LegacyActionTile(emoji: "📨", title: store.vocab.summonsTileTitle,
                                         subtitle: store.vocab.summonsTileSub(store.openCases.count))
                    }
                }
                NavigationLink(value: HomeDest.archive) {
                    LegacyActionTile(emoji: "📚", title: store.vocab.archiveTileTitle,
                                     subtitle: store.vocab.archiveTileSub(store.doneCases.count))
                }
            }
            // 셋째 줄은 타일 하나 — 줄 너비를 다 쓴다 (법전은 아래 탭에 있다)
            NavigationLink(value: HomeDest.learn) {
                LegacyActionTile(emoji: "🎓", title: String(localized: "법원 공부하기"),
                                 subtitle: String(localized: "역할과 재판 순서 배우기"))
            }
        }
        .padding(16)
        .frame(maxHeight: widePad ? 760 : .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .scrollIfNeeded()
        .background(Color.paper.ignoresSafeArea())
    }
}

struct LegacyActionTile: View {
    let emoji: String
    let title: String
    let subtitle: String
    var gradient: [Color]? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(emoji).scaledFont(30, relativeTo: .largeTitle)
                .accessibilityHidden(true)
            Spacer(minLength: 4)
            Text(title)
                .scaledFont(16, weight: .bold, relativeTo: .callout)
                .foregroundStyle(gradient == nil ? Color.ink : .white)
                .minimumScaleFactor(0.8)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            Text(subtitle)
                .scaledFont(12, relativeTo: .caption)
                .foregroundStyle(gradient == nil ? Color.subInk : .white.opacity(0.88))
                .multilineTextAlignment(.leading)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(
            Group {
                if let g = gradient {
                    LinearGradient(colors: g, startPoint: .topLeading, endPoint: .bottomTrailing)
                        // '대비 증가'에서는 흰 글씨가 또렷하도록 바탕을 한 톤 눌러 준다
                        .overlay(Color.black.opacity(contrast == .increased ? 0.3 : 0))
                } else {
                    Color.card
                }
            }
        )
        .cornerRadius(16)
        .accessibilityElement(children: .combine)
        // 음성 명령은 타일 제목만 말해도 누를 수 있게
        .accessibilityInputLabels([Text(verbatim: title)])
    }
}

// MARK: - 역할 줄 (사건 화면 · 역할 확인)

/// 이 사건의 역할을 한 줄에 하나씩. `helpers` 가 참이면 정해진 변호인 · 서기도 보인다.
struct LegacyRoleRows: View {
    @EnvironmentObject var store: Store
    let courtCase: CourtCase
    var helpers = true

    var body: some View {
        let v = store.vocab
        let c = courtCase
        LegacyRoleRow(role: "👨‍⚖️ \(v.judge)", name: store.memName(c.roles.judge))
        LegacyRoleRow(role: "\(c.type.accuserEmoji) \(v.accuser(c.type))", name: store.memName(c.roles.accuser))
        LegacyRoleRow(role: "\(c.type.accusedEmoji) \(v.accused(c.type))", name: store.memName(c.roles.accused))
        if helpers, !c.roles.lawyer.isEmpty {
            LegacyRoleRow(role: "🛡️ \(v.lawyer)", name: store.memName(c.roles.lawyer))
        }
        if helpers, !c.roles.clerk.isEmpty {
            LegacyRoleRow(role: "✍️ \(v.clerk)", name: store.memName(c.roles.clerk))
        }
    }
}

struct LegacyRoleRow: View {
    let role: String
    let name: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 아주 큰 글씨에서는 역할을 이름 위에 얹는다 (좁은 칸에서 한 글자씩 꺾이지 않게)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout())
        layout {
            Text(role)
                .scaledFont(13, weight: .bold, relativeTo: .footnote)
                .foregroundStyle(.subInk)
                .frame(width: typeSize.isAccessibilitySize ? nil : 96, alignment: .leading)
            Text(name)
                .scaledFont(16, weight: .semibold, relativeTo: .callout)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 재판 진행 (대본 · 타이머 · 의사봉)

struct LegacyTrialRunView: View {
    @EnvironmentObject var store: Store

    let courtCase: CourtCase
    var onFinish: () -> Void
    var onPause: () -> Void

    @State private var stepIdx = 0
    @State private var remaining = 0
    @State private var timerOn = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var steps: [TrialStep] { store.trialSteps(for: courtCase) }

    var body: some View {
        let step = steps[min(stepIdx, steps.count - 1)]

        VStack(spacing: 14) {
            // 진행 점
            HStack(spacing: 8) {
                ForEach(0..<steps.count, id: \.self) { i in
                    Circle()
                        .fill(i < stepIdx ? Color.gavel : (i == stepIdx ? Color.accentColor : Color.chip))
                        .frame(width: 8, height: 8)
                        .scaleEffect(i == stepIdx ? 1.3 : 1)
                }
            }
            .padding(.top, 6)
            // 점 색 대신 "몇 번째 단계"로 읽어 준다
            .accessibilityElement()
            .accessibilityLabel(Text("진행"))
            .accessibilityValue(Text(verbatim: "\(stepIdx + 1)/\(steps.count)"))

            // 지금 말할 사람
            Text(verbatim: step.speakers.map { "\($0.role) · \($0.name)" }.joined(separator: " ↔ "))
                .scaledFont(14, weight: .bold, relativeTo: .subheadline)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(.chip, in: Capsule())

            Text(verbatim: "\(stepIdx + 1). \(step.title)")
                .font(.headline)
                .foregroundStyle(.ink)
                .accessibilityAddTraits(.isHeader)

            ScrollView {
                Text(step.script)
                    .scaledFont(16, relativeTo: .callout)
                    .lineSpacing(5)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(.card, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)

                if step.timer != nil {
                    timerView
                }

                if step.gavel {
                    gavelView
                }
            }

            // 이전 / 다음
            HStack(spacing: 10) {
                Button {
                    move(-1)
                } label: {
                    Text("← 이전").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .opacity(stepIdx == 0 ? 0 : 1)
                .disabled(stepIdx == 0)
                .accessibilityHidden(stepIdx == 0)
                .accessibilityLabel(Text("이전"))

                Button {
                    move(1)
                } label: {
                    Group {
                        if stepIdx == steps.count - 1 { Text("판결 내리러 가기 📜") } else { Text("다음 →") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(stepIdx == steps.count - 1 ? Text("판결 내리러 가기 📜") : Text("다음"))
            }
            .padding(.horizontal, 16)

            Button(role: .destructive) {
                onPause()
            } label: {
                Text("재판 잠시 멈추기")
                    .font(.footnote)
            }
            .padding(.bottom, 8)
        }
        .background(Color.paper.ignoresSafeArea())
        .navigationTitle(courtCase.caseNo)
        .navigationBarTitleDisplayMode(.inline)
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
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(timerOn ? Text("타이머 멈추기") : Text("타이머 시작"))
                Button("↺ 다시") {
                    timerOn = false
                    resetTimer()
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("타이머 처음부터")
                Button("+30초") { remaining += 30 }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("30초 더하기")
            }
            .scaledFont(14, weight: .semibold, relativeTo: .subheadline)
        }
        .padding(.top, 12)
    }

    private var gavelView: some View {
        VStack(spacing: 6) {
            Button {
                SoundPlayer.shared.gavel()
            } label: {
                Text(verbatim: "🔨")
                    .scaledFont(40, relativeTo: .largeTitle)
                    .minimumScaleFactor(0.5)
                    .frame(width: 88, height: 88)
                    .background(.chip, in: Circle())
            }
            .accessibilityLabel("의사봉 두드리기")
            Text("의사봉을 눌러 보세요! (탕탕탕)")
                .font(.caption)
                .foregroundStyle(.subInk)
        }
        .padding(.top, 12)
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
