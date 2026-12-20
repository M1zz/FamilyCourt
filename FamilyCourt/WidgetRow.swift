import Foundation
import WidgetKit

/// 홈 화면 위젯(PromiseWidget)이 그릴 줄들: 판결에서 정했고 아직 지키지 않은 약속.
/// 앱이 앱 그룹에 적어 두고 위젯은 읽기만 한다 — 문구는 앱이 앱 언어로 만들어 넘긴다.
struct WidgetRow: Codable, Equatable {
    /// 누르면 여는 것의 id.
    let id: String
    let title: String
    var detail = ""
    /// 줄 끝의 짧은 값.
    var value = ""

    static let group = "group.com.family.familycourt"
    private static let key = "widget.rows"

    static func load() -> [WidgetRow] {
        UserDefaults(suiteName: group)?.data(forKey: key)
            .flatMap { try? JSONDecoder().decode([WidgetRow].self, from: $0) } ?? []
    }

    /// 바뀌었을 때만 적고 위젯을 다시 그리게 한다.
    static func save(_ rows: [WidgetRow]) {
        guard rows != load() else { return }
        UserDefaults(suiteName: group)?.set(try? JSONEncoder().encode(rows), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
