import SwiftUI

/// Apart from the pause, so a keystroke redraws only this card and fast typing isn't lost.
@MainActor @Observable
final class WrittenReason {
    var text = "" {
        didSet {
            let new = ReasonWords(text)
            if new != words { words = new }
        }
    }
    private(set) var words = ReasonWords("")

    var isEnough: Bool { words.left == 0 }
    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct ReasonCard: View {
    @Bindable var reason: WrittenReason
    let writing: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("What it’s for", text: $reason.text, prompt: Text("At least \(UrgeReason.needed.minimumWords) words").foregroundStyle(Color(uiColor: .secondaryLabel)), axis: .vertical)
                .font(.title3)
                .lineLimit(4...6)
                .focused(writing)
                .tint(Palette.accent)
                .accessibilityLabel(UrgeReason.needed.prompt)
                .padding(16)
                .background(Palette.well, in: .rect(cornerRadius: 24, style: .continuous))
                .contentShape(.rect(cornerRadius: 24))
                .onTapGesture { writing.wrappedValue = true }
            WordsLeft(reason: reason)
        }
    }
}

private struct WordsLeft: View {
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType
    let reason: WrittenReason

    var body: some View {
        let words = reason.words, left = words.left, all = UrgeReason.needed.minimumWords
        let line = largeType ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        line {
            ProgressView(value: Double(all - left), total: Double(all)).tint(Palette.accentSolid).accessibilityHidden(true)
            Text(left == 0 ? "Thank you" : words.leftLine)
                .font(.footnote.weight(.medium)).monospacedDigit().foregroundStyle(.secondary).contentTransition(.numericText())
        }
        .animation(.smooth, value: words)
    }
}

struct MinuteButtons: View {
    let reason: WrittenReason
    let choose: (Int) -> Void
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var largeType

    var body: some View {
        let side = largeType ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        side {
            ForEach(AccessPlan.minutes, id: \.self) { minutes in
                Button { choose(minutes) } label: {
                    Text("\(minutes) minutes").font(.rounded(.headline, .semibold))
                        .frame(maxWidth: .infinity, minHeight: 50).background(Palette.well, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Open for \(minutes) minutes")
            }
        }
        .disabled(!reason.isEnough)
        .opacity(reason.isEnough ? 1 : 0.5)
    }
}
