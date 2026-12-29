import SwiftUI

/// A block that's about to lock, and what does it.
struct LockRequest: Identifiable {
    let id = UUID()
    let block: Block
    /// How long a timed run would be.
    var minutes: Int?
    /// Whether it worked.
    let lock: () -> Bool
    var done: () -> Void = {}

    func terms(at now: Date) -> LockTerms {
        let run = block.schedule.isManual ? minutes.map { now.addingTimeInterval(TimeInterval($0) * 60) } ?? block.manualRunEndsAt : nil
        return LockTerms(block: block, runEnds: run, now: now)
    }
}

/// What a block's lock would hold, before it does.
struct LockTerms {
    let block: Block
    let runEnds: Date?
    let now: Date

    private var needsRestart: Bool { block.lock.method == .restart }
    /// When it lets go by itself. A typing code only asks for as long as a timed run lasts.
    private var end: Date? { block.lock.method == .randomString ? runEnds : block.lock.engagementDeadline(from: now) }

    var face: Padlock.Face? {
        needsRestart ? Padlock.Face(label: "Until", words: "restart") : end.map { Padlock.Face(label: "Until", words: Self.clock($0)) }
    }

    var question: String {
        "Lock “\(block.name)” " + (needsRestart ? "until this Mac restarts?" : end.map { "until \(day($0))\(Self.clock($0))?" } ?? "with a code?")
    }

    var line: String {
        if block.lock.method == .randomString {
            return end == nil ? "To switch it off, you’ll type a long code." : "Until then, switching it off takes a long code."
        }
        let run = runEnds.map { "It’s on until \(Self.clock($0)).\n" } ?? ""
        guard let end else { return run + "Until this Mac restarts, no way to switch it off." }
        return run + (day(end).isEmpty ? "" : "That’s \(day(end, inLine: true)).\n") + "Until then, no way to switch it off."
    }

    /// The same, with the time in it, for a padlock too small to carry it.
    var shortLine: String {
        guard let end else { return line }
        let until = "Until \(day(end))\(Self.clock(end)), "
        if block.lock.method == .randomString { return until + "switching it off takes a long code." }
        return (runEnds.map { "It’s on until \(Self.clock($0)).\n" } ?? "") + until + "no way to switch it off."
    }

    var words: LockWords {
        LockWords(needsRestart ? "Locked until restart" : end.map { "Locked until \(day($0))\(Self.clock($0))" } ?? "Locked until you type the code")
    }

    private static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

    /// Nothing for today, since a lock lasts a day at most.
    private func day(_ date: Date, inLine: Bool = false) -> String {
        Calendar.current.isDate(date, inSameDayAs: now) ? "" : inLine ? "tomorrow" : "tomorrow "
    }
}

extension AppModel {
    /// Switches a block on, or starts a timed one. It asks first if that locks it.
    @discardableResult
    func switchOn(_ block: Block, minutes: Int? = nil, ask: (LockRequest) -> Void) -> Bool {
        let start = { [self] in
            guard minutes.map({ store.startManualRun(id: block.id, minutes: $0) }) ?? (store.setEnabled(true, for: block.id) == .changed) else { return false }
            log(minutes.map { "Started \(block.name) for \($0) minutes" } ?? "\(block.name) on", symbol: minutes == nil ? "shield.fill" : "timer")
            return true
        }
        guard block.lock.method != .none else { return start() }
        ask(LockRequest(block: block, minutes: minutes, lock: start))
        return true
    }
}

/// What switching a block on would lock, over the window that asked.
struct LockSheet: View {
    @Environment(\.dismiss) private var dismiss
    let request: LockRequest

    var body: some View {
        LockPane(request: request, margin: 24) { dismiss() }
            .frame(width: 344)
            .background(AppSheetBackground())
    }
}

/// What it would lock and a slider, which locks once it's all the way across.
struct LockPane: View {
    let request: LockRequest
    let margin: CGFloat
    /// The room there is, or nothing if it can be as tall as it likes.
    var height: CGFloat?
    let close: () -> Void

    @State private var pull: CGFloat = 0
    @State private var shutAt: Date?
    @State private var failed = false

    private static let failure = "That didn’t lock. Close this and try again."

    /// The padlock's size above the words, or nothing if it only fits beside them.
    private var scaleAbove: CGFloat? {
        guard let height else { return 0.72 }
        let scale = (height - margin * 2 - 142) / 288
        return scale < 0.42 ? nil : min(scale, 0.72)
    }

    private var scaleBeside: CGFloat {
        min(max(0.24, ((height ?? 0) - margin * 2 - 62) / 288), 0.34)
    }

    var body: some View {
        TimelineView(.everyMinute) { timeline in
            let terms = request.terms(at: shutAt ?? timeline.date)
            VStack(spacing: 0) {
                Group {
                    if let scaleAbove { above(terms, scale: scaleAbove) } else { beside(terms) }
                }
                .accessibilityElement()
                .accessibilityLabel("\(terms.question) \(failed ? Self.failure : terms.line)")
                .accessibilityAddTraits([.isHeader, .isStaticText])

                SlideToLock(title: "Lock", pull: $pull, lock: shut) {
                    close()
                    request.done()
                }
                .padding(.top, height == nil ? 22 : 16)
            }
            .frame(maxHeight: height == nil ? nil : .infinity)
        }
        .padding(margin)
        .overlay(alignment: .topTrailing) { closeButton }
        .interactiveDismissDisabled(shutAt != nil)
    }

    private func above(_ terms: LockTerms, scale: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(request.block.name)
                .font(PlayType.rounded(14, .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 30)
            Padlock(face: terms.face, pull: $pull, isShut: shutAt != nil, scale: scale)
                .padding(.top, 8)
            words(terms.line, size: 13)
                .padding(.top, height == nil ? 22 : 14)
        }
        .multilineTextAlignment(.center)
    }

    private func beside(_ terms: LockTerms) -> some View {
        HStack(spacing: 14) {
            Padlock(face: nil, pull: $pull, isShut: shutAt != nil, scale: scaleBeside)
            VStack(alignment: .leading, spacing: 3) {
                Text(request.block.name)
                    .font(PlayType.rounded(14, .semibold))
                    .lineLimit(1)
                    .padding(.trailing, 26)
                words(terms.shortLine, size: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func words(_ line: String, size: CGFloat) -> some View {
        Text(failed ? Self.failure : line)
            .font(PlayType.rounded(size))
            .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.ink.opacity(0.7))
                .frame(width: 28, height: 28)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .help("Close")
        .accessibilityLabel("Close")
        .padding(max(8, margin - 10))
        .disabled(shutAt != nil)
    }

    private func shut() -> LockWords? {
        guard request.lock() else {
            failed = true
            return nil
        }
        let now = Date()
        shutAt = now
        return request.terms(at: now).words
    }
}
