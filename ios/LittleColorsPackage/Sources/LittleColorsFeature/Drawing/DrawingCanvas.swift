import SwiftUI
import UIKit

struct DrawingCanvas: UIViewRepresentable {
    let engine: DrawingEngine
    let dark: Bool
    let active: Bool

    init(engine: DrawingEngine, dark: Bool, active: Bool) {
        self.engine = engine
        self.dark = dark
        self.active = active
    }

    func makeUIView(context: Context) -> DrawingCanvasView {
        DrawingCanvasView(engine: engine, dark: dark, active: active)
    }

    func updateUIView(_ uiView: DrawingCanvasView, context: Context) {
        uiView.configure(engine: engine, dark: dark, active: active)
    }

    static func dismantleUIView(_ uiView: DrawingCanvasView, coordinator: ()) { uiView.detach() }
}

@MainActor
final class DrawingCanvasView: UIView {
    private var engine: DrawingEngine
    private var dark: Bool
    private var active: Bool
    private var activeTouch: UITouch?
    private var displayLink: CADisplayLink?
    private var displayTarget: DrawingDisplayTarget?
    private var lastTimestamp: CFTimeInterval?
    private var previousSize = CGSize.zero
    private var foreground = true

    init(engine: DrawingEngine, dark: Bool, active: Bool) {
        self.engine = engine
        self.dark = dark
        self.active = active
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isOpaque = true
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = "Drawing board"
        accessibilityHint = "Draw directly with your finger. Use the controls outside the board to choose colors."
        accessibilityTraits = [.allowsDirectInteraction]
        attach()
        NotificationCenter.default.addObserver(self, selector: #selector(willResignActive),
            name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(didBecomeActive),
            name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    func configure(engine: DrawingEngine, dark: Bool, active: Bool) {
        if self.engine !== engine {
            cancelInput()
            self.engine.onFrame = nil
            self.engine = engine
            attach()
        }
        if self.dark != dark || self.active != active {
            cancelInput()
            self.dark = dark
            self.active = active
            lastTimestamp = nil
            setNeedsDisplay()
        }
        updateClock()
    }

    func detach() {
        cancelInput()
        stopClock()
        engine.onFrame = nil
        NotificationCenter.default.removeObserver(self)
    }

    private func attach() {
        engine.onFrame = { [weak self] in
            self?.setNeedsDisplay()
            self?.updateClock()
        }
        setNeedsDisplay()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { cancelInput(); stopClock() }
        else { updateClock() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if previousSize != bounds.size {
            cancelInput()
            previousSize = bounds.size
            lastTimestamp = nil
            setNeedsDisplay()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        DrawingRenderer.draw(engine: engine, context: context, size: bounds.size, dark: dark)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active, foreground, activeTouch == nil,
              let touch = touches.min(by: { $0.timestamp < $1.timestamp }) else { return }
        activeTouch = touch
        engine.beginTouch(at: boardPoint(touch))
        updateClock()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active, let activeTouch, touches.contains(activeTouch) else { return }
        for touch in event?.coalescedTouches(for: activeTouch) ?? [activeTouch] {
            engine.moveTouch(to: boardPoint(touch))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let activeTouch, touches.contains(activeTouch) else { return }
        for touch in event?.coalescedTouches(for: activeTouch) ?? [activeTouch] {
            engine.moveTouch(to: boardPoint(touch))
        }
        self.activeTouch = nil
        engine.endTouch()
        updateClock()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let activeTouch, touches.contains(activeTouch) { cancelInput() }
    }

    private func boardPoint(_ touch: UITouch) -> PaintPoint {
        DrawingTransform(size: bounds.size).boardPoint(touch.location(in: self))
    }

    private func cancelInput() {
        activeTouch = nil
        engine.cancelTouch()
        lastTimestamp = nil
    }

    @objc private func willResignActive() {
        foreground = false
        cancelInput()
        stopClock()
    }

    @objc private func didBecomeActive() {
        foreground = true
        lastTimestamp = nil
        updateClock()
    }

    private func updateClock() {
        guard active, foreground, window != nil, engine.needsFrames else { stopClock(); return }
        guard displayLink == nil else { return }
        let target = DrawingDisplayTarget(view: self)
        let link = CADisplayLink(target: target, selector: #selector(DrawingDisplayTarget.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        displayTarget = target
        displayLink = link
        lastTimestamp = nil
        link.add(to: .main, forMode: .common)
    }

    private func stopClock() {
        displayLink?.invalidate()
        displayLink = nil
        displayTarget = nil
        lastTimestamp = nil
    }

    fileprivate func tick(_ link: CADisplayLink) {
        let previous = lastTimestamp
        lastTimestamp = link.timestamp
        if let previous {
            // A stalled run loop must not consume time spent away from the board.
            engine.advance(milliseconds: min(80, max(0, link.timestamp - previous) * 1000))
        }
        setNeedsDisplay()
        updateClock()
    }
}

@MainActor
private final class DrawingDisplayTarget: NSObject {
    weak var view: DrawingCanvasView?
    init(view: DrawingCanvasView) { self.view = view }
    @objc func tick(_ link: CADisplayLink) { view?.tick(link) }
}

struct VectorPictureView: UIViewRepresentable {
    let picture: ColoringPicture
    let dark: Bool

    init(picture: ColoringPicture, dark: Bool) {
        self.picture = picture
        self.dark = dark
    }

    func makeUIView(context: Context) -> VectorThumbnailView { VectorThumbnailView() }
    func updateUIView(_ uiView: VectorThumbnailView, context: Context) { uiView.configure(picture: picture, dark: dark) }
}

@MainActor
final class VectorThumbnailView: UIView {
    private var picture: ColoringPicture?
    private var artwork: DrawingArtwork?
    private var dark = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityTraits = .image
    }
    required init?(coder: NSCoder) { nil }

    func configure(picture: ColoringPicture, dark: Bool) {
        if self.picture?.name != picture.name {
            do { artwork = try DrawingArtwork(picture) }
            catch { accessibilityValue = error.localizedDescription; artwork = nil }
        }
        self.picture = picture
        self.dark = dark
        accessibilityLabel = picture.name
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let picture, let artwork, let context = UIGraphicsGetCurrentContext() else { return }
        DrawingRenderer.thumbnail(artwork, picture: picture, context: context, size: bounds.size, dark: dark)
    }
}
