import SwiftUI

/// The calendar on a screen of its own, so no sheet or list takes the drag.
struct WeekPage: View {
    let title: String
    let done: ([ScheduleWindow]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @State private var windows: [ScheduleWindow]
    @State private var selected: ScheduleWindow.ID?

    private let start: [ScheduleWindow]

    init(_ title: String, windows: [ScheduleWindow], done: @escaping ([ScheduleWindow]) -> Void) {
        self.title = title
        self.done = done
        start = windows
        _windows = State(initialValue: windows.isEmpty ? [ScheduleWindow()] : windows)
    }

    private var isValid: Bool { !windows.isEmpty && windows.allSatisfy(\.isValid) }
    /// Dragging isn't possible for everyone.
    private var asList: Bool { largeType || voiceOver || switchControl }

    var body: some View {
        NavigationStack {
            Group {
                if asList { WindowList(windows: $windows) } else { calendar }
            }
            .background(Palette.page)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", role: .confirm) {
                        done(windows == start ? start : WeekPlan.tidied(windows))
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private var calendar: some View {
        VStack(spacing: 14) {
            WeekCalendar(windows: $windows, selected: $selected)
            panel.frame(maxWidth: .infinity, minHeight: 124, alignment: .top)
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 10)
        .column()
    }

    @ViewBuilder private var panel: some View {
        if let window = windows.first(where: { $0.id == selected }) {
            VStack(spacing: 4) {
                WindowEditor(window: Binding(get: { window }, set: { new in if let index = windows.firstIndex(where: { $0.id == new.id }) { withAnimation(.smooth(duration: 0.2)) { windows[index] = new } } })) {
                    withAnimation(.smooth(duration: 0.25)) { windows.removeAll { $0.id == window.id }; selected = nil }
                }
                if !window.isValid { Text(WindowEditor.problem).font(.footnote).foregroundStyle(.red) }
            }
            .transition(.opacity)
        } else {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    pick("Weekdays", Weekday.weekdays)
                    pick("Weekends", Weekday.weekend)
                    pick("All week", Set(Weekday.allCases))
                    Button("Clear") { withAnimation(.smooth(duration: 0.25)) { windows = [] } }.buttonStyle(QuickPick(isQuiet: true)).disabled(windows.isEmpty)
                }
                Text(windows.isEmpty ? "Drag over the hours you want." : lines)
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(3).contentTransition(.opacity)
            }
            .transition(.opacity)
        }
    }

    private var lines: String {
        windows.prefix(windows.count > 3 ? 2 : 3).map { "\($0.daysSummary), \($0.timesSummary)" }.joined(separator: "\n") + (windows.count > 3 ? "\nand \(windows.count - 2) more" : "")
    }

    /// Whole days. The panel that follows sets the hours.
    private func pick(_ title: String, _ days: Set<Weekday>) -> some View {
        Button(title) {
            Haptics.shared.tap()
            withAnimation(.smooth(duration: 0.25)) {
                windows = WeekPlan.tidied(windows + [ScheduleWindow(days: days, start: TimeOfDay(hour: 0), end: TimeOfDay(hour: 24))])
                selected = windows.first { $0.lengthInMinutes == WeekPlan.day }?.id
            }
        }
        .buttonStyle(QuickPick())
    }
}

private struct QuickPick: ButtonStyle {
    var isQuiet = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.rounded(.subheadline, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(isQuiet ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.accent))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Palette.well, in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? configuration.isPressed ? 0.7 : 1 : 0.4)
    }
}

// MARK: - By hand

struct WindowEditor: View {
    static let problem = "Pick at least one day and 15 minutes."

    @Binding var window: ScheduleWindow
    var delete: (() -> Void)?
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Weekday.ordered) { day in
                    let on = window.days.contains(day)
                    Button { if on { window.days.remove(day) } else { window.days.insert(day) } } label: {
                        Text(day.symbol).font(.rounded(.subheadline, .semibold))
                            .foregroundStyle(on ? .white : .primary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(on ? AnyShapeStyle(Palette.accentSolid) : AnyShapeStyle(Palette.well), in: .circle)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(day.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            let row = largeType ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            row {
                time("From", $window.start)
                if !largeType { Spacer() }
                // Midnight as an end is the one that closes the day.
                time(window.isOvernight ? "Next day" : "To", Binding(get: { window.end }, set: { window.end = $0.minutes == 0 ? TimeOfDay(hour: 24) : $0 }))
                if let delete {
                    Spacer()
                    Button(role: .destructive, action: delete) { Image(systemName: "trash").font(.body.weight(.semibold)).foregroundStyle(.red).frame(width: 44, height: 44).background(Palette.well, in: .circle) }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Delete")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, delete == nil ? 6 : 0)
    }

    private func time(_ label: String, _ value: Binding<TimeOfDay>) -> some View {
        let line = largeType ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 8))
        return line {
            Text(label).foregroundStyle(.secondary).contentTransition(.opacity)
            DatePicker(label, selection: Binding(get: { value.wrappedValue.date(on: .now) }, set: { value.wrappedValue = TimeOfDay(date: $0) }), displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
    }
}

private struct WindowList: View {
    @Binding var windows: [ScheduleWindow]

    var body: some View {
        Form {
            Section {
                ForEach($windows) { WindowEditor(window: $0) }
                    .onDelete { windows.remove(atOffsets: $0) }
                Button("Add another time", systemImage: "plus.circle.fill") { withAnimation { windows.append(ScheduleWindow(start: .init(hour: 21), end: .init(hour: 23))) } }
            } footer: {
                if !windows.allSatisfy(\.isValid) || windows.isEmpty { Text(WindowEditor.problem).foregroundStyle(.red) }
            }
        }
    }
}

/// The week in small, and a way in to change it.
struct WeekSection: View {
    let windows: [ScheduleWindow]
    let change: () -> Void

    var body: some View {
        Section {
            Button(action: change) { WeekPreview(windows: windows) }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
                .listRowSeparator(.hidden)
            Button(action: change) {
                HStack {
                    Text(windows.summary ?? "").foregroundStyle(Color.primary)
                    Spacer()
                    Text("Change").foregroundStyle(Palette.accent)
                }
            }
        }
    }
}

struct WeekPreview: View {
    let windows: [ScheduleWindow]
    var height: CGFloat = 116

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 0) {
                ForEach(Weekday.ordered) { day in Text(day.symbol).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary).frame(maxWidth: .infinity) }
            }
            WeekGrid(windows: windows, isSmall: true).frame(height: height)
        }
        .contentShape(.rect)
    }
}
