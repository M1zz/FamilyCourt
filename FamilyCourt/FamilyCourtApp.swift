import SwiftUI
import UIKit
import LeeoKit
import TipKit
import UserNotifications

@main
struct FamilyCourtApp: App {
    @StateObject private var store = Store.shared
    /// 억울해요 Pro 권한 · 상품 · 팁 (→ Pro.swift).
    @StateObject private var pro = Pro.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 사용량 기록 · 익명 사용 통계 · 원격 킬스위치 갱신 (FeedbackHub).
        // 크래시 진단은 킬스위치로 끌 수 있게 아래에서 따로 켠다.
        LeeoKit.bootstrap(FamilyCourtSpec.self, flags: FamilyCourtFlag.self, diagnostics: false)
        LeeoDiagnostics.shared.start(
            spec: FamilyCourtSpec.self,
            isEnabled: { LeeoRemoteFlags.isEnabled(FamilyCourtFlag.diagnosticsEnabled) }
        )

        // 사용 팁 (FeatureTips.swift) — 표시 빈도는 TipKit 이 관리한다.
        #if DEBUG
        // 스토어 스크린샷 촬영 중에는 팁 풍선을 띄우지 않는다.
        if ScreenshotScene.current != nil { Tips.hideAllTipsForTesting() }
        #endif
        try? Tips.configure()
        // 약속 날짜 알림이 앱을 쓰는 중에도 보이게 (→ ComebackReminder.swift).
        UNUserNotificationCenter.current().delegate = ComebackReminderDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(pro)
                // 아이폰 듀오: 창 크기로 접힘을 재서 아래로 흘린다. 시트 · 알림창도 접힌 선을 비킨다 (LeeoKit Fold).
                .foldAware()
                .onAppear { UIApplication.shared.installKeyboardDismissTap() }
                .modifier(SatisfactionCheckIfEnabled())
                // 개발자가 보낸 의견에 답장하면, 앱이 앞으로 올 때 답장을 시트로 보여 준다 (LeeoKit).
                .leeoFeedbackReplyNotice(FamilyCourtSpec.self)
                // 유료가 되면 축하, 모든 사용자가 한 번은 감사를 받는다 (LeeoKit).
                .leeoCelebrations(appName: FamilyCourtSpec.displayName)
                // 숫자 0-9 · 양력 (아랍어에서 ١٢٣ 과 섞이지 않게 → Locale.app)
                .environment(\.locale, .app)
                // 사건을 Siri · Spotlight 가 찾게 — 열 때와 뒤로 보낼 때 맞춘다.
                .task { await CaseIndex.reindex(store.data.cases) }
                // 홈 화면 위젯: 켤 때 한 번 맞추고(그 뒤로는 기록이 바뀔 때마다), 누르면 그 사건을 연다.
                .task { store.refreshWidget() }
                .onOpenURL { url in
                    if url.host() == "widget" { ShortcutRouter.shared.pending = .openCase(url.lastPathComponent) }
                }
                // 상품을 한 번이라도 불러와야 무료 한도가 선다 (→ Pro.isSelling).
                .task { await pro.loadProducts() }
                .onReceive(pro.$products) { Pro.noteProducts($0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { Task { await CaseIndex.reindex(store.data.cases) } }
                }
        }
    }
}

/// 만족도 질문 — 원격 킬스위치로 끌 수 있다. 플래그는 실행 중 캐시 값이라 화면이 흔들리지 않는다.
private struct SatisfactionCheckIfEnabled: ViewModifier {
    #if DEBUG
    // 스토어 스크린샷 촬영 중에는 묻지 않는다.
    private let enabled = ScreenshotScene.current == nil
        && LeeoRemoteFlags.isEnabled(FamilyCourtFlag.satisfactionPromptEnabled)
    #else
    private let enabled = LeeoRemoteFlags.isEnabled(FamilyCourtFlag.satisfactionPromptEnabled)
    #endif

    func body(content: Content) -> some View {
        if enabled {
            content.leeoSatisfactionCheck(FamilyCourtSpec.self)
        } else {
            content
        }
    }
}

// MARK: - 아무 곳이나 누르면 키보드 내리기

extension UIApplication {
    func installKeyboardDismissTap() {
        guard let window = connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap({ $0.windows })
            .first(where: { $0.isKeyWindow }) else { return }
        let name = "keyboardDismissTap"
        guard window.gestureRecognizers?.contains(where: { $0.name == name }) != true else { return }
        let tap = UITapGestureRecognizer(target: window, action: #selector(UIView.endEditing))
        tap.name = name
        tap.cancelsTouchesInView = false   // 버튼 등 다른 터치는 그대로 동작해요
        tap.delegate = KeyboardDismissDelegate.shared
        window.addGestureRecognizer(tap)
    }
}

private final class KeyboardDismissDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismissDelegate()
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }
}
