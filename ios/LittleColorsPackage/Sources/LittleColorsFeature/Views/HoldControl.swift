import SwiftUI
import UIKit

struct HoldFeedback: Equatable {
    let title: String
    let fraction: Double
}

struct HoldControl: View {
    let symbol: String
    let title: String
    let duration: TimeInterval
    let dark: Bool
    let enabled: Bool
    let identifier: String
    let feedback: (HoldFeedback?) -> Void
    let action: () -> Void
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let theme = StudioTheme(dark: dark)
        ZStack {
            RoundedRectangle(cornerRadius: StudioMetrics.controlCorner).fill(theme.soft)
                .shadow(color: theme.ink.opacity(0.14), radius: 2, y: 2)
            Image(systemName: symbol).font(.system(size: 21, weight: .bold))
                .foregroundStyle(theme.ink).accessibilityHidden(true)
            HoldTouchSurface(duration: duration, enabled: enabled && phase == .active,
                             title: title, identifier: identifier,
                             feedback: { feedback($0.map { HoldFeedback(title: title, fraction: $0) }) },
                             action: action)
        }.frame(width: StudioMetrics.controlTarget, height: StudioMetrics.controlTarget).accessibilityIdentifier(identifier)
    }
}

private struct HoldTouchSurface: UIViewRepresentable {
    let duration: TimeInterval
    let enabled: Bool
    let title: String
    let identifier: String
    let feedback: (Double?) -> Void
    let action: () -> Void

    func makeUIView(context: Context) -> HoldTouchView { HoldTouchView() }
    func updateUIView(_ view: HoldTouchView, context: Context) {
        view.duration = duration
        view.feedback = feedback
        view.action = action
        view.accessibilityLabel = title
        view.accessibilityIdentifier = identifier
        view.accessibilityHint = "Double-tap and hold for \(duration.formatted()) seconds. Release to cancel."
        view.isUserInteractionEnabled = enabled
        if !enabled { view.cancelHold() }
    }
}

private final class HoldTouchView: UIView {
    var duration: TimeInterval = 2
    var feedback: ((Double?) -> Void)?
    var action: (() -> Void)?
    private var timing = HoldTiming()
    private var link: CADisplayLink?
    private var pointer: UITouch?
    private var oldSize = CGSize.zero
    private lazy var ticker = HoldTicker(self)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = .button
        isMultipleTouchEnabled = true
    }
    required init?(coder: NSCoder) { nil }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard pointer == nil, touches.count == 1, let touch = touches.first else {
            cancelHold()
            return
        }
        pointer = touch
        timing.begin(at: CACurrentMediaTime())
        feedback?(0)
        let display = CADisplayLink(target: ticker, selector: #selector(HoldTicker.tick))
        display.add(to: .main, forMode: .common)
        link = display
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let pointer, !bounds.contains(pointer.location(in: self)) { cancelHold() }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let pointer, touches.contains(pointer) else { return }
        let complete = timing.complete(at: CACurrentMediaTime(), duration: duration)
        cancelHold()
        if complete { action?() }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { cancelHold() }
    override func didMoveToWindow() { if window == nil { cancelHold() } }
    override func layoutSubviews() {
        super.layoutSubviews()
        if oldSize != .zero, oldSize != bounds.size { cancelHold() }
        oldSize = bounds.size
    }
    func tick() {
        guard pointer != nil, isUserInteractionEnabled, window != nil else { cancelHold(); return }
        let now = CACurrentMediaTime()
        if timing.complete(at: now, duration: duration) {
            cancelHold()
            action?()
        } else {
            feedback?(timing.fraction(at: now, duration: duration))
        }
    }
    func cancelHold() {
        let wasHolding = pointer != nil
        link?.invalidate()
        link = nil
        pointer = nil
        timing.cancel()
        if wasHolding { feedback?(nil) }
    }
}

@MainActor
private final class HoldTicker: NSObject {
    weak var owner: HoldTouchView?
    init(_ owner: HoldTouchView) { self.owner = owner }
    @objc func tick() { owner?.tick() }
}
