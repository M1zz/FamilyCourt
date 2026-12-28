//
//  PromiseReviewView.swift
//  FamilyCourt
//
//  약속 돌아보기 (Pro): 판결에서 정한 약속 · 벌칙을 얼마나 지켰는지 모아 본다.
//
//  자료는 새로 만들지 않는다. 판결의 `penalty`(약속 · 벌칙)와 `penaltyDone`(지켰다는 체크)을 센다.
//  지켰다고 체크하는 일은 사건 화면 · Siri 에서 누구나 무료로 한다. 모아 보는 이 화면만 Pro 다 (→ Pro.Gate.promiseReview).
//

import SwiftUI
import LeeoKit

// MARK: - 셈

/// 약속을 몇 개 했고 그중 몇 개를 지켰는가.
struct PromiseTally: Equatable {
    /// 약속한 차례대로(오래된 것부터) 지켰는지.
    var marks: [Bool] = []

    var kept: Int { marks.filter { $0 }.count }
    var total: Int { marks.count }

    /// "약속 5개 중 3개 지킴". 잠긴 자리의 맛보기 한 줄이기도 하다.
    var summary: String {
        String(localized: "약속 \(total)개 중 \(kept)개 지킴", locale: .app,
               comment: "Promise review summary. First %lld = promises made, second %lld = promises kept")
    }
}

/// 한 식구가 맡은 약속들.
struct MemberPromises: Identifiable, Equatable {
    /// 식구(`Member`)의 id
    let id: String
    let tally: PromiseTally
}

extension CourtCase {
    /// 판결에서 정한 약속 · 벌칙이 있는가 (지켰든 아니든)
    var hasPromise: Bool {
        guard let v = verdict else { return false }
        return !v.penalty.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

extension AppState {
    /// 약속이 있는 사건, 오래된 것부터 (`cases` 는 새 사건이 맨 앞이다).
    var promiseCases: [CourtCase] { cases.filter(\.hasPromise).reversed() }

    /// 우리 집 전체
    var promiseTally: PromiseTally { PromiseTally(marks: promiseCases.map(\.isPromiseKept)) }

    /// 식구마다. 약속을 맡은 사람은 피고(피고인)다. 위젯 · 알림 · Siri 가 보는 사람과 같다.
    /// 가족 등록부 차례로 세우고, 등록부에서 지운 식구의 약속은 끝에 둔다.
    var promiseTallyByMember: [MemberPromises] {
        let groups = Dictionary(grouping: promiseCases, by: \.roles.accused)
        let listed = members.map(\.id).filter { groups[$0] != nil }
        let gone = groups.keys.filter { id in !members.contains { $0.id == id } }.sorted()
        return (listed + gone).map { id in
            MemberPromises(id: id, tally: PromiseTally(marks: (groups[id] ?? []).map(\.isPromiseKept)))
        }
    }
}

private extension CourtCase {
    var isPromiseKept: Bool { verdict?.penaltyDone ?? false }
}

// MARK: - 화면

struct PromiseReviewView: View {
    @EnvironmentObject var store: Store

    private var pending: [CourtCase] { store.data.cases.filter(\.hasPendingPromise) }

    var body: some View {
        CourtList {
            if store.data.promiseTally.total == 0 {
                EmptyNotice(emoji: "🤙", text: String(localized: "아직 판결에서 정한 약속이 없어요."))
            } else {
                Section {
                    PromiseMeter(title: store.data.promiseTally.summary, tally: store.data.promiseTally)
                }
                Section {
                    ForEach(store.data.promiseTallyByMember) { row in
                        PromiseMeter(title: store.memName(row.id), tally: row.tally, showsFlow: true)
                    }
                } header: {
                    Text("식구마다")
                }
                if !pending.isEmpty {
                    Section {
                        ForEach(pending) { c in
                            NavigationLink(value: HomeDest.caseDetail(c.id)) {
                                CaseRow(courtCase: c)
                            }
                        }
                    } header: {
                        Text("지킬 약속")
                    } footer: {
                        Text("약속을 지켰으면 사건을 열어 체크해요.")
                            .font(.body)
                    }
                }
            }
        }
        .navigationTitle("약속 돌아보기")
    }
}

/// 지킨 만큼 차는 막대 한 줄. 식구 줄에는 약속한 차례대로 지켰는지(흐름)도 함께 세운다.
private struct PromiseMeter: View {
    let title: String
    let tally: PromiseTally
    var showsFlow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: title)
                    .font(.headline)
                    .foregroundStyle(.ink)
                Spacer()
                if showsFlow {
                    Text(verbatim: AppText.ltr("\(tally.kept)/\(tally.total)"))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.subInk)
                }
            }
            ProgressView(value: Double(tally.kept), total: Double(max(tally.total, 1)))
                .tint(.gavel)
            if showsFlow {
                // 흐름: 오래된 약속부터 최근 약속까지. 많으면 최근 열두 개만.
                FlowLayout(spacing: 4) {
                    ForEach(Array(tally.marks.suffix(12).enumerated()), id: \.offset) { mark in
                        Image(systemName: mark.element ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(mark.element ? .gavel : .subInk)
                    }
                }
                .font(.body)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: showsFlow ? "\(title), \(tally.summary)" : title))
    }
}

/// 판례 화면 맨 위의 들어가는 줄. 잠겨 있어도 내 약속으로 센 한 줄은 보인다.
struct PromiseReviewEntry: View {
    let tally: PromiseTally
    let locked: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ProLock.promiseReview.icon)
                .font(.title2)
                .foregroundStyle(.gavel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("약속 돌아보기")
                    .font(.headline)
                    .foregroundStyle(.ink)
                Text(verbatim: tally.summary)
                    .font(.body)
                    .foregroundStyle(.subInk)
            }
            Spacer()
            if locked {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.subInk)
                    .accessibilityLabel(Text(verbatim: "Pro"))
            }
        }
        .padding(.vertical, 2)
    }
}
