import Charts
import SwiftUI

struct JournalView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    private static let days = 14

    var body: some View {
        NavigationStack {
            Group {
                if model.journal.isEmpty { empty } else { list }
            }
            .background(Palette.page)
            .navigationTitle("Journal")
            .navigationSubtitle(model.journal.isEmpty ? "" : "The last two weeks")
        }
    }

    private var list: some View {
        let entries = shown
        let reasons = Self.ranked(entries.compactMap { $0.reason.flatMap(UrgeReason.init) })
        let places = Self.ranked(entries.compactMap(\.target))
        return List {
            if reasons.isEmpty { Section { Text(entries.isEmpty ? "Nothing pulled at you." : "No reasons yet.").foregroundStyle(.secondary) } }
            else { Section { ring(reasons).listRowInsets(EdgeInsets(top: 22, leading: 18, bottom: 22, trailing: 18)) } }
            if !places.isEmpty {
                Section("Where") {
                    ForEach(places.prefix(6), id: \.item) { TargetLabel(target: $0.item).lineLimit(1).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading) }
                }
            }
            let notes = entries.filter { $0.note?.isEmpty == false }.suffix(10).reversed()
            if !notes.isEmpty {
                Section("When you needed it") {
                    ForEach(Array(notes)) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.note ?? "")
                            Text(entry.date.formatted(.dateTime.weekday(.wide).hour().minute())).font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func ring(_ reasons: [(item: UrgeReason, share: Double)]) -> some View {
        VStack(spacing: 24) {
            Chart(reasons, id: \.item) { reason in
                SectorMark(angle: .value("Share", reason.share), innerRadius: .ratio(0.66), angularInset: reasons.count > 1 ? 2.5 : 0)
                    .cornerRadius(8).foregroundStyle(reason.item.tint.gradient)
            }
            .chartLegend(.hidden)
            .frame(height: 240)
            .accessibilityHidden(true)
            .overlay {
                if let first = reasons.first?.item, !largeType {
                    VStack(spacing: 2) {
                        Text("Mostly").font(.subheadline).foregroundStyle(.secondary)
                        Text(first.title).font(.rounded(.title3, .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                    }
                    .frame(width: 124)
                    .accessibilityElement(children: .combine)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: largeType ? 1 : 2), alignment: .leading, spacing: 14) {
                ForEach(reasons, id: \.item) { reason in
                    HStack(spacing: 9) {
                        Circle().fill(reason.item.tint.gradient).frame(width: 12, height: 12).accessibilityHidden(true)
                        Text(reason.item.title).font(.subheadline.weight(.medium))
                    }
                }
            }
        }
    }

    private var shown: [JournalEntry] {
        let calendar = Calendar.current
        guard let first = calendar.date(byAdding: .day, value: 1 - Self.days, to: calendar.startOfDay(for: model.now)) else { return model.journal }
        return model.journal.filter { $0.date >= first }
    }

    static func ranked<Item: Hashable>(_ items: [Item]) -> [(item: Item, share: Double)] {
        var counts: [Item: Int] = [:], order: [Item] = []
        for item in items { if counts[item] == nil { order.append(item) }; counts[item, default: 0] += 1 }
        let most = Double(counts.values.max() ?? 1)
        return order.enumerated().sorted { (counts[$1.element] ?? 0, $0.offset) < (counts[$0.element] ?? 0, $1.offset) }
            .map { ($0.element, Double(counts[$0.element] ?? 0) / most) }
    }

    private var empty: some View {
        ContentUnavailableView {
            LumiAtFence(mood: .curious, isUp: true, light: .white)
                .padding(.top, 20).background(Color.accentColor.opacity(0.14)).clipShape(.rect(cornerRadius: 28, style: .continuous)).frame(maxWidth: 300)
            Text("Nothing here yet").font(.rounded(.title2, .bold)).padding(.top, 8)
        } description: {
            Text("When you reach for something blocked, where and why shows up here.")
        }
    }
}
