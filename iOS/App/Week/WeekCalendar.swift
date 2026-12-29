import SwiftUI

/// The week drawn on seven columns, midnight at the top. Only draws.
struct WeekGrid: View {
    let windows: [ScheduleWindow]
    var selected: ScheduleWindow.ID?
    /// The day the selected one shows its handles on.
    var column: Int?
    var isSmall = false

    static let gap: CGFloat = 5

    var body: some View {
        GeometryReader { space in
            let width = space.size.width / 7, minute = space.size.height / CGFloat(WeekPlan.day)
            ZStack(alignment: .topLeading) {
                lanes(width, minute, space.size.height)
                ForEach(windows) { window in
                    let isSelected = window.id == selected
                    ForEach(WeekPlan.bars(of: window), id: \.self) { bar in
                        self.bar(bar, isSelected: isSelected, height: CGFloat(bar.end - bar.start) * minute)
                            .frame(width: width - Self.gap, height: max(2, CGFloat(bar.end - bar.start) * minute))
                            .offset(x: CGFloat(bar.column) * width + Self.gap / 2, y: CGFloat(bar.start) * minute)
                    }
                    .zIndex(isSelected ? 1 : 0)
                }
            }
        }
    }

    private func lanes(_ width: CGFloat, _ minute: CGFloat, _ height: CGFloat) -> some View {
        ForEach(0..<7, id: \.self) { index in
            RoundedRectangle(cornerRadius: isSmall ? 5 : 9, style: .continuous).fill(Palette.well)
                .overlay(alignment: .top) {
                    ZStack(alignment: .top) {
                        ForEach([6, 12, 18], id: \.self) { hour in
                            Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1).offset(y: CGFloat(hour * 60) * minute)
                        }
                    }
                }
                .frame(width: width - Self.gap, height: height)
                .offset(x: CGFloat(index) * width + Self.gap / 2)
        }
    }

    private func bar(_ bar: WeekPlan.Bar, isSelected: Bool, height: CGFloat) -> some View {
        let radius: CGFloat = min(isSmall ? 4 : 8, height / 2)
        let shape = UnevenRoundedRectangle(topLeadingRadius: bar.hasStart ? radius : 0, bottomLeadingRadius: bar.hasEnd ? radius : 0,
                                           bottomTrailingRadius: bar.hasEnd ? radius : 0, topTrailingRadius: bar.hasStart ? radius : 0, style: .continuous)
        return shape.fill(Palette.accentSolid.gradient)
            .overlay { if !isSmall { times(bar, height: height) } }
            .overlay { if isSelected { shape.strokeBorder(Color.primary.opacity(0.85), lineWidth: 2.5) } }
            .overlay(alignment: .top) { if isSelected, bar.hasStart, bar.column == column { knob.offset(y: -9) } }
            .overlay(alignment: .bottom) { if isSelected, bar.hasEnd, bar.column == (bar.hasStart ? column : column.map { ($0 + 1) % 7 }) { knob.offset(y: 9) } }
    }

    private var knob: some View {
        Circle().fill(.white).frame(width: 18, height: 18).overlay { Circle().strokeBorder(Palette.accentSolid, lineWidth: 4) }.shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }

    @ViewBuilder private func times(_ bar: WeekPlan.Bar, height: CGFloat) -> some View {
        VStack(spacing: 0) {
            if bar.hasStart, height >= 22 { Text(TimeOfDay(minutes: bar.start).formatted) }
            Spacer(minLength: 0)
            if bar.hasEnd, height >= (bar.hasStart ? 48 : 22) { Text(TimeOfDay(minutes: bar.end).formatted) }
        }
        .font(.system(size: 11, weight: .bold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 2).padding(.vertical, 5)
    }
}

/// Drag on empty hours to add, drag a bar to move it, tap one to change it.
struct WeekCalendar: View {
    @Binding var windows: [ScheduleWindow]
    @Binding var selected: ScheduleWindow.ID?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var size = CGSize.zero
    @State private var column: Int?
    @State private var drag: Drag?
    @State private var finger = CGPoint.zero
    @GestureState private var isTouching = false

    private struct Drag: Equatable {
        enum Kind: Equatable { case paint, move, resize(WeekPlan.Edge) }
        var kind: Kind
        /// As it was when the finger went down.
        var before: ScheduleWindow
        var now: ScheduleWindow
    }

    private static let hours: CGFloat = 42
    /// Less than this is a tap.
    private static let slack: CGFloat = 8
    private static let reach: CGFloat = 24

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 0) {
                Color.clear.frame(width: Self.hours, height: 1)
                ForEach(Weekday.ordered) { day in
                    Text(day.shortTitle).font(.rounded(.footnote, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(chosen?.days.contains(day) == true ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
                        .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 0) {
                labels
                WeekGrid(windows: shown, selected: drag?.now.id ?? selected, column: column)
                    .overlay(alignment: .topLeading) { bubble }
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).updating($isTouching) { _, touching, _ in touching = true }.onChanged(changed).onEnded(ended))
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            }
        }
        // A call or a swipe Home ends a drag without saying so.
        .onChange(of: isTouching) { _, touching in if !touching { Task { drag = nil } } }
        .onChange(of: drag?.now) { before, now in if now != nil, before != nil { Haptics.shared.tick() } }
        .onChange(of: selected) { _, id in if let window = windows.first(where: { $0.id == id }), column.map({ !window.days.contains(Weekday.ordered[$0]) }) ?? true { column = firstColumn(of: window) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Week")
        .accessibilityValue(windows.map { "\($0.daysSummary), \($0.timesSummary)" }.joined(separator: ". "))
    }

    private var chosen: ScheduleWindow? { drag?.now ?? windows.first { $0.id == selected } }

    private var shown: [ScheduleWindow] {
        guard let drag else { return windows }
        return windows.filter { $0.id != drag.now.id } + [drag.now]
    }

    private var labels: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Array(stride(from: 0, through: 24, by: 3)), id: \.self) { hour in
                Text(TimeOfDay(hour: hour).date(on: .now).formatted(.dateTime.hour()))
                    .font(.system(size: 11, weight: .medium, design: .rounded)).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                    .offset(y: CGFloat(hour) / 24 * size.height - 7)
            }
        }
        .frame(width: Self.hours - 8, alignment: .trailing)
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.trailing, 8)
    }

    /// Above the finger, or below it at the top.
    @ViewBuilder private var bubble: some View {
        if let drag, size.width > 0 {
            VStack(spacing: 0) {
                Text(drag.now.timesSummary).font(.rounded(.headline, .bold)).monospacedDigit()
                Text(drag.now.daysSummary).font(.rounded(.footnote, .medium)).opacity(0.85)
            }
            .fixedSize()
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(Color(uiColor: .systemBackground))
            .background(Color.primary, in: .rect(cornerRadius: 14, style: .continuous))
            .frame(width: size.width, height: 56)
            .offset(x: max(-size.width / 2 + 78, min(size.width / 2 - 78, finger.x - size.width / 2)), y: finger.y > 110 ? finger.y - 110 : finger.y + 54)
            .allowsHitTesting(false)
            .transition(.opacity)
        }
    }

    // MARK: Touch

    private func spot(_ point: CGPoint) -> (column: Int, minute: Int) {
        (max(0, min(6, Int(point.x / max(1, size.width / 7)))), max(0, min(WeekPlan.day - 1, Int(point.y / max(1, size.height) * CGFloat(WeekPlan.day)))))
    }

    private func y(_ minute: Int) -> CGFloat { CGFloat(minute) / CGFloat(WeekPlan.day) * size.height }

    /// Only the selected one has handles, and they reach further than they look.
    private func handle(at point: CGPoint) -> WeekPlan.Edge? {
        guard let window = windows.first(where: { $0.id == selected }) else { return nil }
        let column = spot(point).column
        for bar in WeekPlan.bars(of: window) where bar.column == column {
            let top = y(bar.start), bottom = y(bar.end), inside = min(16, (bottom - top) / 3)
            if bar.hasStart, point.y > top - Self.reach, point.y < top + inside { return .start }
            if bar.hasEnd, point.y > bottom - inside, point.y < bottom + Self.reach { return .end }
        }
        return nil
    }

    private func begin(at point: CGPoint) -> Drag {
        let start = spot(point)
        if let edge = handle(at: point), let window = windows.first(where: { $0.id == selected }) {
            column = day(of: window, at: start.column)
            return Drag(kind: .resize(edge), before: window, now: window)
        }
        if let window = WeekPlan.window(in: windows, column: start.column, minute: start.minute) { return Drag(kind: .move, before: window, now: window) }
        let new = WeekPlan.painted(from: start, to: start)
        return Drag(kind: .paint, before: new, now: new)
    }

    private func changed(_ value: DragGesture.Value) {
        finger = value.location
        guard drag != nil || hypot(value.translation.width, value.translation.height) >= Self.slack else { return }
        var next = drag ?? begin(at: value.startLocation)
        switch next.kind {
        case .paint:
            var painted = WeekPlan.painted(from: spot(value.startLocation), to: spot(value.location))
            painted.id = next.now.id
            next.now = painted
        case .move:
            let columns = Int((value.translation.width / max(1, size.width / 7)).rounded())
            let steps = Int((value.translation.height / max(1, y(WeekPlan.step))).rounded())
            next.now = WeekPlan.moved(next.before, columns: columns, minutes: steps * WeekPlan.step)
        case .resize(let edge):
            // From where the edge was, not from the finger, which may have missed it a little.
            let from = edge == .start ? next.before.start.minutes : next.before.end.minutes
            next.now = WeekPlan.resized(next.before, edge, to: from + Int(value.translation.height / max(1, size.height) * CGFloat(WeekPlan.day)))
        }
        if next != drag { withAnimation(reduceMotion ? nil : .snappy(duration: 0.12)) { drag = next } }
    }

    private func ended(_ value: DragGesture.Value) {
        guard let drag else {
            if hypot(value.translation.width, value.translation.height) < Self.slack { tapped(value.startLocation) }
            return
        }
        let all = shown
        self.drag = nil
        settle(all, on: drag.now)
    }

    private func tapped(_ point: CGPoint) {
        let at = spot(point)
        Haptics.shared.tap()
        if let window = WeekPlan.window(in: windows, column: at.column, minute: at.minute) {
            column = day(of: window, at: at.column)
            select(window.id)
        } else if selected != nil {
            select(nil)
        } else {
            var hour = WeekPlan.painted(from: at, to: at)
            hour = WeekPlan.resized(hour, .end, to: hour.end.minutes + WeekPlan.step)
            settle(windows + [hour], on: hour)
        }
    }

    private func select(_ id: ScheduleWindow.ID?) {
        let next = id.flatMap { id in windows.first { $0.id == id } }
        windows = WeekPlan.tidied(windows)
        withAnimation(.smooth(duration: 0.25)) { selected = next.flatMap(match) }
    }

    private func settle(_ next: [ScheduleWindow], on changed: ScheduleWindow) {
        windows = WeekPlan.tidied(next)
        column = firstColumn(of: changed)
        withAnimation(.smooth(duration: 0.25)) { selected = match(changed) }
    }

    /// Tidying can fold a window into another, so it's found again by where it starts.
    private func match(_ window: ScheduleWindow) -> ScheduleWindow.ID? {
        firstColumn(of: window).flatMap { WeekPlan.window(in: windows, column: $0, minute: window.start.minutes)?.id }
    }

    /// A morning belongs to the evening before.
    private func day(of window: ScheduleWindow, at column: Int) -> Int { window.days.contains(Weekday.ordered[column]) ? column : (column + 6) % 7 }

    private func firstColumn(of window: ScheduleWindow) -> Int? { Weekday.ordered.firstIndex(where: window.days.contains) }
}
