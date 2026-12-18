import SwiftUI
import UserNotifications

/// 판결에서 정한 약속 날짜에 다시 부르는 알림 — 기기 안에서만 예약한다(서버 없음). 무료 기능이라 요금제 게이트가 없다.
/// 판결문을 쓸 때 약속 날짜를 고르면 켜진다(따로 켜는 스위치가 없다). 그 날짜 · 시각에 한 번 울린다.
/// 기록이 바뀔 때마다(Store.data) 다시 예약한다 — 지켰다고 체크하거나 사건을 지우면 그 알림도 사라진다.
enum ComebackReminder {
    private static let idPrefix = "comeback.promise."
    /// 한꺼번에 걸어 두는 약속 수(64개 한도 안).
    static let limit = 60

    /// 알림을 걸 약속: 날짜가 아직 안 지났고 지키지 않은 것, 가까운 날부터.
    static func upcoming(_ cases: [CourtCase], now: Date = .now) -> [(case: CourtCase, at: Date)] {
        cases.compactMap { c -> (case: CourtCase, at: Date)? in
            guard c.hasPendingPromise, let at = c.verdict?.promiseAt, at > now else { return nil }
            return (c, at)
        }
        .sorted { $0.at < $1.at }
        .prefix(limit)
        .map { $0 }
    }

    /// 지금 기록으로 약속 알림을 다시 건다.
    @MainActor static func refresh() {
        let store = Store.shared
        let center = UNUserNotificationCenter.current()
        Task {
            let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: old)
            for item in upcoming(store.data.cases) {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "오늘은 약속한 날이에요")
                content.body = "\(store.memName(item.case.roles.accused)): \(item.case.verdict?.penalty ?? "") (\(item.case.title))"
                content.sound = .default
                let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: item.at)
                try? await center.add(UNNotificationRequest(
                    identifier: idPrefix + item.case.id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}

/// 앱이 앞에 있어도 배너를 보인다. 누르면 앱이 열린다.
final class ComebackReminderDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ComebackReminderDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// 판결문의 약속 칸 아래: 스위치 하나 + 날짜 · 시각. 처음 켤 때 권한을 묻고, 막혀 있으면 설정 앱으로 가는 한 줄을 보인다.
struct PromiseDateRows: View {
    @Binding var date: Date?
    @State private var denied = false

    var body: some View {
        Toggle("약속 날짜에 알림", isOn: Binding(
            get: { date != nil },
            set: { isOn in
                guard isOn else { date = nil; return }
                date = Self.defaultDate()
                Task {
                    let granted = (try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])) ?? false
                    denied = !granted
                    if !granted { date = nil }
                }
            }))
        if let date {
            DatePicker("날짜", selection: Binding(get: { date }, set: { self.date = $0 }),
                       in: Date.now..., displayedComponents: [.date, .hourAndMinute])
        }
        if denied {
            Button("알림이 꺼져 있어요. 설정에서 켜 주세요.") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.footnote)
        }
    }

    /// 처음 켜면 사흘 뒤 저녁 6시.
    static func defaultDate(from now: Date = .now, calendar: Calendar = .current) -> Date {
        let day = calendar.date(byAdding: .day, value: 3, to: now) ?? now
        return calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
    }
}
