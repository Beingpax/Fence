import ActivityKit
import SwiftUI
import WidgetKit

@main
struct FenceWidgets: WidgetBundle {
    var body: some Widget {
        StatusWidget()
        AccessActivityWidget()
    }
}

// MARK: - What's up

struct StatusEntry: TimelineEntry {
    var date: Date
    var words: StatusWords

    init(date: Date, state: FenceState?) {
        self.date = date
        words = StatusWords(state: state, hasAccess: Preference.isOn(Preference.accessKey), at: date)
    }

    static var saved: FenceState? {
        switch FenceState.saved() { case .state(let state): state; case .none: FenceState(); case .unreadable: nil }
    }
}

struct StatusProvider: TimelineProvider {
    func placeholder(in context: Context) -> StatusEntry { StatusEntry(date: .now, state: FenceState()) }
    func getSnapshot(in context: Context, completion: @escaping (StatusEntry) -> Void) { completion(StatusEntry(date: .now, state: StatusEntry.saved)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatusEntry>) -> Void) {
        let state = StatusEntry.saved, now = Date.now, horizon = now.addingTimeInterval(86_400)
        var moments: Set<Date> = [now]
        for block in state?.blocks ?? [] {
            moments.formUnion([block.runEndsAt, block.lock.engagedUntil, block.currentStretch(at: now)?.end, block.nextStart(after: now)].compactMap { $0 })
            if let start = block.nextStart(after: now), let end = block.currentStretch(at: start)?.end { moments.insert(end) }
        }
        let entries = moments.filter { $0 >= now && $0 < horizon }.sorted().prefix(20).map { StatusEntry(date: $0, state: state) }
        completion(Timeline(entries: entries, policy: .after(entries.count > 1 ? entries[entries.count - 1].date.addingTimeInterval(60) : now.addingTimeInterval(6 * 3600))))
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "status", provider: StatusProvider()) { StatusWidgetView(entry: $0) }
            .configurationDisplayName("Fence")
            .description("What’s blocked, and until when.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

private struct StatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatusEntry

    private var words: StatusWords { entry.words }
    private var isUp: Bool { words.isUp }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(isUp ? "\(words.title) · \(words.detail)" : words.title, systemImage: words.symbol)
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Pickets(isUp: isUp, color: .primary).frame(width: 34, height: 30) }.containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            HStack {
                VStack(alignment: .leading) { Label(words.title, systemImage: words.symbol).font(.headline).widgetAccentable(); Text(words.detail).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
            .containerBackground(.clear, for: .widget)
        default:
            VStack(alignment: .leading, spacing: 3) {
                HStack { Spacer(); if words.isLocked { Image(systemName: "lock.fill").font(.footnote.weight(.bold)) } }
                Spacer(minLength: 0)
                Text(words.title).font(.system(.title3, design: .rounded, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
                Text(words.detail).font(.footnote.weight(.medium)).opacity(0.88).lineLimit(2)
                Pickets(isUp: isUp, color: .white, count: family == .systemMedium ? 11 : 5).frame(height: 40).padding(.top, 8).padding(.horizontal, -6).padding(.bottom, -18)
            }
            .foregroundStyle(.white)
            .containerBackground(for: .widget) {
                LinearGradient(colors: [Color(red: 0.49, green: 0.78, blue: 1), Color(red: 0.16, green: 0.46, blue: 0.86)], startPoint: .top, endPoint: .bottom)
                    .overlay(.black.opacity(isUp ? 0.12 : 0.3))
            }
        }
    }
}

private struct Pickets: View {
    let isUp: Bool
    let color: Color
    var count = 3

    var body: some View {
        GeometryReader { space in
            let width = space.size.width / (CGFloat(count) * 1.387 - 0.387)
            HStack(alignment: .bottom, spacing: width * 0.387) {
                ForEach(0..<count, id: \.self) { index in
                    Picket().fill(color).frame(width: width, height: space.size.height * (isUp ? 1 : 0.45) * (index.isMultiple(of: 2) == (count / 2).isMultiple(of: 2) ? 1 : 0.88))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - "I need it" running

struct AccessActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AccessActivityAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: context.isStale ? context.state.isBlockedAfter ? "lock.fill" : "lock.open.fill" : "hourglass").font(.title2.weight(.semibold)).frame(width: 44, height: 44).background(.white.opacity(0.18), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(context.isStale ? "Time’s up" : "Open for now").font(.system(.headline, design: .rounded, weight: .semibold))
                    Text(context.isStale ? context.state.isBlockedAfter ? "It’s blocked again." : "Nothing is blocking it any more." : context.state.note).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
                }
                Spacer(minLength: 0)
                if !context.isStale { countdown(context).font(.system(.title, design: .rounded, weight: .semibold)).frame(width: 78) }
            }
            .foregroundStyle(.white)
            .padding(18)
            .activityBackgroundTint(Color(red: 0.12, green: 0.2, blue: 0.42))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label(context.isStale ? "Time’s up" : "Open for now", systemImage: "hourglass").font(.headline).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { if !context.isStale { countdown(context).font(.title2.weight(.semibold)).frame(width: 70).padding(.trailing, 6) } }
                DynamicIslandExpandedRegion(.bottom) { Text(context.isStale ? context.state.isBlockedAfter ? "It’s blocked again." : "Nothing is blocking it any more." : context.state.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(2) }
            } compactLeading: {
                Image(systemName: context.isStale ? context.state.isBlockedAfter ? "lock.fill" : "lock.open.fill" : "hourglass").foregroundStyle(.cyan)
            } compactTrailing: {
                if !context.isStale { countdown(context).frame(width: 40) }
            } minimal: {
                Image(systemName: context.isStale ? context.state.isBlockedAfter ? "lock.fill" : "lock.open.fill" : "hourglass").foregroundStyle(.cyan)
            }
        }
    }

    private func countdown(_ context: ActivityViewContext<AccessActivityAttributes>) -> some View {
        Text(timerInterval: context.state.start...context.state.end, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
    }
}
