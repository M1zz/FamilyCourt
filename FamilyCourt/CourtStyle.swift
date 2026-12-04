import SwiftUI

// MARK: - 색 (Assets.xcassets, 네 모양: 기본 · 고대비 · 다크 · 다크 고대비)
//
// 나무색(gavel)은 "재판을 움직이는 것"에만 쓴다: 재판 열기 · 다음 같은 주요 단추, 진행 막대, 의사봉.
// 누가 말할 차례인지는 색이 아니라 명패(NamePlate) 모양으로 보인다.
// 그림자 · 그라데이션 · 기울임은 쓰지 않는다. 모두 평평하게.

extension ShapeStyle where Self == Color {
    /// 의사봉 나무 — 주요 단추 바탕, 진행 막대
    static var gavel: Color { Color("Gavel") }
    /// 나무 단추 위 글자 (다크에서는 짙은 글자)
    static var onGavel: Color { Color("OnGavel") }
    /// 먹 갈색 — 글자, 명패 바탕
    static var ink: Color { Color("Ink") }
    /// 조서 종이 — 화면 바탕, 명패 글자
    static var paper: Color { Color("Paper") }
    /// 카드 · 목록 칸 바탕
    static var card: Color { Color("Card") }
    /// 옅은 칸 — 배지, 보조 단추, 진행 막대의 빈 칸
    static var chip: Color { Color("Chip") }
    /// 보조 글자
    static var subInk: Color { Color("SubInk") }
}

// MARK: - 명패

/// 명패에 적는 한 사람: 역할 이름과 맡은 사람.
struct RolePlate: Hashable {
    let role: String
    let name: String
}

/// 법정의 명패 — 역할은 굵게, 맡은 사람은 가늘게. 색이 아니라 이 모양이 "누구 차례"를 말한다.
struct NamePlate: View {
    let plate: RolePlate

    init(_ plate: RolePlate) { self.plate = plate }
    init(role: String, name: String) { plate = RolePlate(role: role, name: name) }

    var body: some View {
        (Text(verbatim: plate.role).fontWeight(.heavy) + Text(verbatim: "  " + plate.name).fontWeight(.regular))
            .scaledFont(14, relativeTo: .subheadline)
            .foregroundStyle(.paper)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ink, in: RoundedRectangle(cornerRadius: 5))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(plate.role) \(plate.name)"))
    }
}

/// 명패 여러 개를 한 줄에 세우고, 넘치면 다음 줄로 넘긴다.
struct PlateRow: View {
    let plates: [RolePlate]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(plates, id: \.self) { NamePlate($0) }
        }
    }
}

/// 왼쪽(아랍어는 오른쪽)부터 채우고 줄이 차면 아래로 넘기는 줄바꿈 배치.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, in: width)
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width == nil ? widest : min(width, max(widest, 0)),
                      height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, in: bounds.width) {
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: bounds.minX + item.x, y: bounds.minY + row.y),
                                           proposal: ProposedViewSize(width: item.size.width, height: item.size.height))
            }
        }
    }

    private struct Row {
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
        var items: [(index: Int, x: CGFloat, size: CGSize)] = []
    }

    private func arrange(_ subviews: Subviews, in width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if !row.items.isEmpty, row.width + spacing + size.width > width {
                rows.append(row)
                row = Row(y: row.y + row.height + spacing)
            }
            let x = row.items.isEmpty ? 0 : row.width + spacing
            row.items.append((index, x, size))
            row.width = x + size.width
            row.height = max(row.height, size.height)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - 단추

/// 주요 단추 — 재판을 움직이는 단추에만 쓴다 (재판 열기 · 다음 · 타이머 시작).
struct GavelButtonStyle: ButtonStyle {
    /// 줄 너비를 다 쓰는가. 타이머처럼 나란히 서는 작은 단추는 false.
    var wide = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.bold)
            .multilineTextAlignment(.center)
            .foregroundStyle(.onGavel)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 50 : 44)
            .background(.gavel, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.45))
    }
}

/// 보조 단추 — 옅은 칸 바탕에 먹 글자 (이전 · 두드리지 않고 다음으로).
struct ChipButtonStyle: ButtonStyle {
    var wide = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 50 : 44)
            .background(.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: - 배지

/// 상태 · 종류 · 판결을 적는 작은 칸. 색으로 가르지 않고 글(과 그림 글자)로 말한다.
struct InkBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .scaledFont(12, weight: .semibold, relativeTo: .caption)
            .foregroundStyle(.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(.chip, in: Capsule())
    }
}

// MARK: - 바탕

extension View {
    /// 목록 · 양식의 회색 바탕을 조서 종이로 바꾼다.
    func courtPaper() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.paper.ignoresSafeArea())
    }

    /// 목록 · 양식 안의 주요 단추 한 줄 (재판 열기 · 재판 시작 · 판결 확정 · 접수).
    func gavelRow() -> some View {
        buttonStyle(GavelButtonStyle())
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
    }
}

/// 조서 종이 바탕의 목록. 칸은 카드색.
struct CourtList<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        List { Group(content: content).listRowBackground(Color.card) }
            .courtPaper()
    }
}

/// 조서 종이 바탕의 양식. 칸은 카드색.
struct CourtForm<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        Form { Group(content: content).listRowBackground(Color.card) }
            .courtPaper()
    }
}
