import SwiftUI

enum PatternRule {
    case strict, relaxed

    func guidance(for dots: [Int]) -> String? {
        let minimum = self == .strict ? 8 : 6
        var last: (x: Int, y: Int)?
        var turns = 0
        for (a, b) in zip(dots, dots.dropFirst()) {
            let dx = b % 5 - a % 5, dy = b / 5 - a / 5
            if self == .strict && max(abs(dx), abs(dy)) > 1 {
                return "Use adjacent dots or switch to relaxed mode."
            }
            if let last, last.x * dy != last.y * dx || last.x * dx + last.y * dy < 0 { turns += 1 }
            last = (dx, dy)
        }
        if dots.count < minimum {
            return dots.isEmpty ? "Tap or draw through at least \(minimum) dots" : "\(dots.count) of \(minimum) dots"
        }
        if turns < (self == .strict ? 2 : 1) {
            return self == .strict ? "Include at least two turns." : "Include at least one turn."
        }
        return nil
    }

    func accepts(_ dots: [Int]) -> Bool {
        dots.count <= 25 && Set(dots).count == dots.count &&
            dots.allSatisfy { (0..<25).contains($0) } && guidance(for: dots) == nil
    }
}

struct PatternDraft {
    private(set) var dots: [Int] = []
    private(set) var deadline: ContinuousClock.Instant?
    var ready: Bool { dots.count >= 6 }

    mutating func select(_ dot: Int, timeout: Duration? = nil, now: ContinuousClock.Instant = .now) {
        guard (0..<25).contains(dot) else { return }
        // A gesture can reach the main actor before the scheduled expiry task.
        if let deadline, now >= deadline { dots.removeAll() }
        if dots.count > 1, dot == dots[dots.count - 2] {
            dots.removeLast()
        } else if !dots.contains(dot) {
            dots.append(dot)
        } else { return }
        deadline = timeout.map { now.advanced(by: $0) }
    }

    mutating func select(at point: CGPoint, side: CGFloat, timeout: Duration? = nil,
                         now: ContinuousClock.Instant = .now) {
        guard point.x >= 0, point.y >= 0, point.x < side, point.y < side else { return }
        let step = side / 5
        select(Int(point.y / step) * 5 + Int(point.x / step), timeout: timeout, now: now)
    }

    mutating func confirm(_ expected: [Int]) -> Bool {
        guard ready, dots == expected else {
            self = PatternDraft()
            return false
        }
        return true
    }
}

struct PatternView: View {
    enum Mode {
        case create, confirm([Int]), unlock

        var title: String {
            switch self {
            case .create: "your pattern."
            case .confirm: "once more."
            case .unlock: "unlock."
            }
        }

        var action: String {
            switch self {
            case .create: "Continue"
            case .confirm: "Confirm pattern"
            case .unlock: "Unlock"
            }
        }
    }

    let mode: Mode
    let hideTrail: Bool
    let back: () -> Void
    let submit: ([Int]) -> Void
    let recover: () -> Void
    var create: (() -> Void)?
    var idleLimit: VaultSession.IdleLimit = .two

    private var unlockTimeout: Duration? {
        guard case .unlock = mode else { return nil }
        return idleLimit.duration
    }

    @Environment(\.scenePhase) private var phase
    @State private var draft = PatternDraft()
    @State private var rule: PatternRule = .strict
    @State private var mismatch = false
    @State private var blinking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var eligible: Bool {
        if case .create = mode { return rule.accepts(draft.dots) }
        return draft.ready
    }

    private var progress: String {
        if case .create = mode { return rule.guidance(for: draft.dots) ?? "Ready to continue" }
        if draft.dots.isEmpty { return "Tap or draw your pattern" }
        return eligible ? "Ready to continue" : "\(draft.dots.count) dots"
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    bar
                    Spacer(minLength: 6)
                    Text(mode.title)
                        .font(.dm(33, .heavy))
                        .tracking(-0.95)
                        .accessibilityAddTraits(.isHeader)
                    Text(progress)
                        .font(.dm(15))
                        .tracking(-0.26)
                        .foregroundStyle(Color.secondaryInk)
                        .frame(minHeight: 22)
                        .padding(.top, 16)
                    if case .create = mode {
                        Button(rule == .strict ? "Strict · Adjacent dots, two turns" : "Relaxed · Jumps allowed, one turn") {
                            rule = rule == .strict ? .relaxed : .strict
                        }
                        .font(.dm(13, .medium)).frame(minHeight: 44)
                        .accessibilityHint("Switch between strict and relaxed creation rules")
                    }
                    pad(side: min(320, max(0, geometry.size.width - 32)))
                        .padding(.top, 24)
                    Button {
                        draft = PatternDraft()
                    } label: {
                        HStack(spacing: 4) {
                            Image("icon-arrow-counter-clockwise")
                                .resizable().frame(width: 17, height: 17)
                                .accessibilityHidden(true)
                            Text("Clear")
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .padding(.top, 8)
                    Spacer(minLength: 6)
                    actions
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, max(6, 40 - geometry.safeAreaInsets.bottom))
                .frame(minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .overlay(alignment: .bottom) {
                if mismatch {
                    mismatchToast
                        .padding(.bottom, max(0, 105 - geometry.safeAreaInsets.bottom))
                }
            }
        }
        .font(.dm(14, .medium))
        .buttonStyle(.plain)
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.ink)
        .background(Color.setupCanvas.ignoresSafeArea())
        // The session is already locked here, so expire the view's outstanding input separately.
        .task(id: draft.deadline) {
            guard let deadline = draft.deadline else { return }
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            if !Task.isCancelled, draft.deadline == deadline { draft = PatternDraft() }
        }
        .onChange(of: phase) { _, next in
            if next != .active {
                draft = PatternDraft()
                mismatch = false
            }
        }
    }

    private var bar: some View {
        HStack {
            Button(action: back) {
                Image("icon-caret-left")
                    .resizable().frame(width: 22, height: 22)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Back")
            Spacer()
            link("Recover", action: recover)
        }
        .foregroundStyle(Color.secondaryInk)
        .frame(minHeight: 50)
        .overlay {
            Image(draft.dots.isEmpty && !blinking ? "face-curious" : "face-eyes-closed")
                .resizable().scaledToFit().frame(width: 44)
                .accessibilityHidden(true)
                .task(id: reduceMotion) {
                    blinking = false
                    guard !reduceMotion else { return }
                    do {
                        while true {
                            try await Task.sleep(for: .seconds(5))
                            blinking = true
                            try await Task.sleep(for: .milliseconds(140))
                            blinking = false
                        }
                    } catch { blinking = false }
                }
        }
        .padding(.bottom, 14)
    }

    private func pad(side: CGFloat) -> some View {
        let step = side / 5
        return Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(0..<5) { row in
                GridRow {
                    ForEach(0..<5) { column in
                        let index = row * 5 + column
                        let selected = !hideTrail && draft.dots.contains(index)
                        Button {
                            draft.select(index, timeout: unlockTimeout)
                        } label: {
                            Circle()
                                .fill(selected ? Color(white: 0.094) : Color(red: 0.651, green: 0.651, blue: 0.682))
                                .frame(width: 12, height: 12)
                                .background(Circle().fill(Color.ink.opacity(selected ? 0.08 : 0)).padding(-7))
                                .scaleEffect(selected ? 1.25 : 1)
                                .frame(width: step, height: step)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Row \(row + 1), column \(column + 1)")
                        .accessibilityIdentifier("pattern.dot.\(index)")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .background {
            if !hideTrail {
                Path { path in
                    path.addLines(draft.dots.map { dot in
                        CGPoint(x: (CGFloat(dot % 5) + 0.5) * step,
                                y: (CGFloat(dot / 5) + 0.5) * step)
                    })
                }
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged {
            draft.select(at: $0.location, side: side, timeout: unlockTimeout)
        })
    }

    @ViewBuilder private var actions: some View {
        Button(mode.action) {
            guard eligible else { return }
            if let deadline = draft.deadline, ContinuousClock.now >= deadline {
                draft = PatternDraft()
                return
            }
            if case let .confirm(expected) = mode, !draft.confirm(expected) {
                mismatch = true
                return
            }
            submit(draft.dots)
        }
        .buttonStyle(VaultActionStyle())
        .disabled(!eligible)

        if case .unlock = mode {
            if let create { link("Create a vault", action: create).font(.dm(15, .medium)) }
        } else {
            Text("Use a unique pattern and keep your originals.")
                .font(.dm(12))
                .foregroundStyle(Color.secondaryInk)
                .frame(minHeight: 18)
        }
    }

    private func link(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private var mismatchToast: some View {
        let message = "Patterns differ. Try the second one again."
        return HStack(spacing: 10) {
            Image("face-unsure")
                .resizable().scaledToFit().frame(width: 28)
                .colorInvert().accessibilityHidden(true)
            Text(message).font(.dm(13)).foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.ink, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 16)
        .allowsHitTesting(false)
        .task {
            AccessibilityNotification.Announcement(message).post()
            try? await Task.sleep(for: .milliseconds(2400))
            mismatch = false
        }
    }
}
