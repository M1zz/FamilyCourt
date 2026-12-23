//
//  JurySummonsView.swift
//  FamilyCourt · FamilyCourtClip
//
//  소환장 화면 — 링크로 불려 온 배심원이 사건을 읽고 판결을 골라 돌려보낸다.
//  앱 클립과 앱이 같이 쓴다(앱이 깔려 있으면 같은 링크가 앱에서 이 화면을 연다). → ClipInvite.swift
//

import SwiftUI

struct JurySummonsView: View {
    let invite: ClipInvite
    @State private var vote: Int?
    @AppStorage("juror.name") private var name = ""

    private var roles: (LocalizedStringKey, LocalizedStringKey) {
        invite.isCriminal ? ("검사", "피고인") : ("원고", "피고")
    }

    /// 판결 고르기 — 저장 값의 차례와 같은 순서다 (→ ClipInvite.verdicts).
    private var options: [(emoji: String, label: LocalizedStringKey)] {
        invite.isCriminal
        ? [("⚡", "유죄 (법을 어긴 게 맞아요)"), ("🕊️", "무죄 (법을 어기지 않았어요)"), ("🤗", "선처 (반성해서 용서해요)")]
        : [("🙋", "원고 승소 (원고 말이 맞아요)"), ("🙇", "피고 승소 (피고 말이 맞아요)"), ("🤝", "화해 (둘 다 조금씩 양보해요)")]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                parties
                if !invite.desc.isEmpty { block("사건 내용", invite.desc) }
                if !invite.want.isEmpty { block(invite.isCriminal ? "구형" : "원하는 것", invite.want) }
                if !invite.defense.isEmpty {
                    let accused = invite.isCriminal ? String(localized: "피고인") : String(localized: "피고")
                    block("\(accused)의 이야기", invite.defense)
                }
                choices
                send
            }
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color("Ink"))
        .background(Color("Paper").ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "⚖️ " + [invite.court, invite.caseNo].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Color("SubInk"))
            Text("소환장").font(.largeTitle.bold())
            Text("배심원으로 불려 왔어요").foregroundStyle(Color("SubInk"))
            Text(invite.title)
                .font(.title2.bold())
                .padding(.top, 8)
        }
    }

    private var parties: some View {
        HStack(spacing: 10) {
            plate(roles.0, invite.accuser)
            Text(verbatim: "⚖️").accessibilityHidden(true)
            plate(roles.1, invite.accused)
        }
    }

    private func plate(_ role: LocalizedStringKey, _ name: String) -> some View {
        VStack(spacing: 4) {
            Text(role).font(.caption.bold()).foregroundStyle(Color("SubInk"))
            Text(name.isEmpty ? "-" : name).font(.headline).lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(Color("Card"), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func block(_ title: LocalizedStringKey, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.bold()).foregroundStyle(Color("SubInk"))
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(Color("Card"), in: RoundedRectangle(cornerRadius: 14))
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("배심원 판결").font(.headline)
            ForEach(options.indices, id: \.self) { i in
                Button { vote = i } label: {
                    HStack(spacing: 10) {
                        Text(verbatim: options[i].emoji).accessibilityHidden(true)
                        Text(options[i].label).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: vote == i ? "checkmark.circle.fill" : "circle")
                    }
                    .padding(14)
                    .background(vote == i ? Color("Chip") : Color("Card"), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(vote == i ? Color("Gavel") : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(vote == i ? .isSelected : [])
            }
            TextField("내 이름", text: $name)
                .textContentType(.givenName)
                .padding(14)
                .background(Color("Card"), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    @ViewBuilder private var send: some View {
        VStack(spacing: 8) {
            if let vote {
                ShareLink(item: invite.reply(vote: vote, juror: name).url, message: Text("배심원 판결이 도착했어요")) {
                    Label("판결 보내기", systemImage: "paperplane.fill")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color("OnGavel"))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color("Gavel"))
                .controlSize(.large)
            }
            Text("고르고 나서 보내면 부른 사람에게 판결이 돌아가요.")
                .font(.footnote)
                .foregroundStyle(Color("SubInk"))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }
}
