//
//  PromiseWidget.swift
//
//  홈 · 잠금 화면: 판결에서 정했고 아직 지키지 않은 약속. 무료. 앱이 앱 그룹에 적어 둔 WidgetRow 만 읽는다.
//

import SwiftUI
import WidgetKit

struct RowsEntry: TimelineEntry {
    let date: Date
    let rows: [WidgetRow]
}

struct RowsProvider: TimelineProvider {
    func placeholder(in context: Context) -> RowsEntry { RowsEntry(date: .now, rows: WidgetRow.load()) }

    func getSnapshot(in context: Context, completion: @escaping (RowsEntry) -> Void) {
        completion(placeholder(in: context))
    }

    /// 앱이 줄을 바꿀 때마다 직접 다시 그리게 하므로 정해진 때가 없다.
    func getTimeline(in context: Context, completion: @escaping (Timeline<RowsEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

struct RowsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let rows: [WidgetRow]

    private var tint: Color {
        scheme == .dark ? Color(red: 0.941, green: 0.702, blue: 0.42) : Color(red: 0.541, green: 0.29, blue: 0.063)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.background, for: .widget)
    }

    @ViewBuilder private var content: some View {
        if let first = rows.first {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 0) {
                    Text(first.title).font(.headline).lineLimit(first.value.isEmpty ? 2 : 1).widgetAccentable()
                    Text(first.value.isEmpty ? first.detail : first.value).font(.body).lineLimit(1)
                }
                .privacySensitive()
                .accessibilityElement(children: .combine)
            case .systemSmall:
                VStack(alignment: .leading, spacing: 4) {
                    label
                    Text(first.title).font(.headline).lineLimit(first.value.isEmpty ? 3 : 2)
                    // 글이 본문 크기라 작은 칸에는 셋까지만 들어간다. 값이 있으면 덧붙임 글을 뺀다.
                    if !first.value.isEmpty {
                        Text(first.value)
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit().lineLimit(1)
                    } else {
                        Spacer(minLength: 0)
                        Text(first.detail).font(.body).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
            default:
                VStack(alignment: .leading, spacing: 5) {
                    label
                    ForEach(rows.prefix(family == .systemLarge ? 7 : 3), id: \.id) { row in
                        // 글이 본문 크기라 한 약속이 한 줄이다. 누가 · 언제는 줄 끝에 옅게 둔다.
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.title).font(.body.weight(.semibold)).lineLimit(1)
                            Spacer(minLength: 8)
                            if row.value.isEmpty {
                                Text(row.detail).font(.body).foregroundStyle(.secondary).lineLimit(1).layoutPriority(1)
                            } else {
                                Text(row.value)
                                    .font(.system(.body, design: .rounded, weight: .bold))
                                    .monospacedDigit().lineLimit(1).layoutPriority(1)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        } else {
            Text("아직 지키지 않은 약속이 없어요.")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private var label: some View {
        Text("지킬 약속")
            .font(.body.weight(.semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .widgetAccentable()
    }
}

@main
struct PromiseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PromiseWidget", provider: RowsProvider()) { entry in
            RowsWidgetView(rows: entry.rows)
                .widgetURL(entry.rows.first.map { URL(string: "com.family.familycourt://widget/\($0.id)")! })
        }
        .configurationDisplayName("지킬 약속")
        .description("판결에서 정한 약속이나 벌칙 가운데 아직 지키지 않은 것을 알려 줘요.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
