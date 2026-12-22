//
//  FamilyCourtClipApp.swift
//  FamilyCourtClip
//
//  소환장 링크를 누르면 앱 없이 열린다. 사건을 읽고 배심원 판결을 골라 링크로 돌려보낸다.
//  소환장은 담아 두었다가 앱을 받으면 그대로 열린다 (→ ClipInvite.swift · JurySummonsView.swift).
//

import StoreKit
import SwiftUI

@main
struct FamilyCourtClipApp: App {
    @State private var invite: ClipInvite?
    @State private var showsStore = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let invite, !invite.isReply {
                    JurySummonsView(invite: invite)
                } else {
                    empty
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { showsStore = true } label: {
                    Label("앱 받기", systemImage: "arrow.down.circle").fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Color("Gavel"))
                .controlSize(.large)
                .frame(maxWidth: 520)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Color("Paper").ignoresSafeArea())
            }
            .appStoreOverlay(isPresented: $showsStore) { SKOverlay.AppClipConfiguration(position: .bottom) }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { open($0.webpageURL) }
            .onOpenURL { open($0) }
            #if DEBUG
            // 시뮬레이터 확인용: simctl 로 띄우면 링크가 활동으로 오지 않아 환경 변수에서 읽는다.
            .task { if invite == nil { open(ProcessInfo.processInfo.environment["_XCAppClipURL"].flatMap(URL.init(string:))) } }
            #endif
        }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            Text(verbatim: "⚖️").font(.system(size: 64)).accessibilityHidden(true)
            Text("소환장").font(.largeTitle.bold())
            Text("친구가 보낸 소환장 링크를 열면 여기에 사건이 보여요.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Color("SubInk"))
        }
        .foregroundStyle(Color("Ink"))
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("Paper").ignoresSafeArea())
    }

    private func open(_ url: URL?) {
        guard let found = ClipInvite(url: url) else { return }
        invite = found
        if !found.isReply { found.keepForApp() }
    }
}
