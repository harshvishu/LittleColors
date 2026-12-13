import SwiftUI
import UIKit

struct CelebrationView: UIViewRepresentable {
    let burst: Int
    var big = true

    func makeUIView(context: Context) -> CelebrationCanvas {
        CelebrationCanvas()
    }

    func updateUIView(_ uiView: CelebrationCanvas, context: Context) {
        uiView.burst(burst, big: big)
    }
}

struct CelebrationParticle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    let gravity: Double
    let drag: Double
    let size: Double
    let color: Int
    let shape: Int
    var rotation: Double
    let vRot: Double
    let flutterPhase: Double
    let flutterSpeed: Double
    let flutterAmp: Double
    let delayMs: Double
    let lifeMs: Double
}

func birthdayParticles(width: Double, height: Double, finale: Bool) -> [CelebrationParticle] {
    var seed = finale ? 1337 : 421
    func rand() -> Double {
        seed = seed * 16807 % 2147483647
        return Double(seed - 1) / 2147483646
    }
    let centers: [(Double, Double, Double, Int)] = finale
        ? [(0.22, 0.34, 0, 32), (0.78, 0.32, 90, 32), (0.5, 0.28, 180, 38),
           (0.16, 0.62, 260, 22), (0.84, 0.62, 320, 22)]
        : [(0.32, 0.38, 0, 16), (0.68, 0.38, 60, 16)]
    var particles: [CelebrationParticle] = []
    for (x, y, delay, count) in centers {
        for i in 0..<count {
            let angle = Double.pi * 2 * Double(i) / Double(count) + (rand() - 0.5) * 0.32
            let speed = (finale ? 280.0 : 180.0) + rand() * (finale ? 440 : 220)
            particles.append(CelebrationParticle(
                x: x * width + (rand() - 0.5) * 14,
                y: y * height + (rand() - 0.5) * 14,
                vx: cos(angle) * speed, vy: sin(angle) * speed - (finale ? 170 : 100),
                gravity: 460 + rand() * 200, drag: 0.965 + rand() * 0.015,
                size: (finale ? 6 : 5) + rand() * (finale ? 7 : 4.5),
                color: Int(rand() * 8), shape: Int(rand() * 5),
                rotation: rand() * .pi * 2, vRot: (rand() - 0.5) * 11,
                flutterPhase: rand() * .pi * 2, flutterSpeed: 5 + rand() * 5,
                flutterAmp: 24 + rand() * 32, delayMs: delay + rand() * 60,
                lifeMs: (finale ? 2600 : 1050) + rand() * (finale ? 700 : 250)
            ))
        }
    }
    let showerCount = finale ? 95 : 22
    for i in 0..<showerCount {
        let x = (Double(i) / Double(showerCount) + (rand() - 0.5) / Double(showerCount)) * width
        particles.append(CelebrationParticle(
            x: max(8, min(width - 8, x)), y: -14 - rand() * height * 0.25,
            vx: (rand() - 0.5) * 75, vy: 140 + rand() * 240,
            gravity: 190 + rand() * 140, drag: 0.992, size: 6 + rand() * 7,
            color: Int(rand() * 8), shape: Int(rand() * 5),
            rotation: rand() * .pi * 2, vRot: (rand() - 0.5) * 8,
            flutterPhase: rand() * .pi * 2, flutterSpeed: 4 + rand() * 5,
            flutterAmp: 38 + rand() * 44, delayMs: rand() * (finale ? 650 : 180),
            lifeMs: (finale ? 2600 : 1000) + rand() * (finale ? 800 : 300)
        ))
    }
    return particles
}

final class CelebrationCanvas: UIView {
    private static let colors: [UIColor] = [
        UIColor(red: 1, green: 93 / 255, blue: 143 / 255, alpha: 1),
        UIColor(red: 1, green: 190 / 255, blue: 11 / 255, alpha: 1),
        UIColor(red: 56 / 255, green: 176 / 255, blue: 0, alpha: 1),
        UIColor(red: 0, green: 187 / 255, blue: 249 / 255, alpha: 1),
        UIColor(red: 155 / 255, green: 93 / 255, blue: 229 / 255, alpha: 1),
        UIColor(red: 1, green: 133 / 255, blue: 0, alpha: 1),
        UIColor(red: 241 / 255, green: 91 / 255, blue: 181 / 255, alpha: 1),
        UIColor(red: 0, green: 245 / 255, blue: 212 / 255, alpha: 1)
    ]
    private var particles: [CelebrationParticle] = []
    private var lastBurst = 0
    private var finale = true
    private var started = 0.0
    private var lastFrame = 0.0
    private var elapsedMs = 0.0
    private var displayLink: CADisplayLink?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        backgroundColor = .clear
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func burst(_ id: Int, big: Bool) {
        guard id > 0, id != lastBurst else { return }
        lastBurst = id
        finale = big
        particles = birthdayParticles(width: bounds.width, height: bounds.height, finale: finale)
        started = CACurrentMediaTime()
        lastFrame = started
        elapsedMs = 0
        displayLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if started > 0 && elapsedMs == 0 {
            particles = birthdayParticles(width: bounds.width, height: bounds.height, finale: finale)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        elapsedMs = (now - started) * 1000
        if elapsedMs >= (finale ? 3300 : 1300) {
            link.invalidate()
            displayLink = nil
            particles.removeAll()
            setNeedsDisplay()
            return
        }
        let dt = min(0.05, max(0.001, now - lastFrame))
        lastFrame = now
        for index in particles.indices {
            let localMs = elapsedMs - particles[index].delayMs
            guard localMs >= 0, localMs <= particles[index].lifeMs else { continue }
            let drag = pow(particles[index].drag, dt * 60)
            particles[index].vx *= drag
            particles[index].vy = particles[index].vy * drag + particles[index].gravity * dt
            particles[index].x += (particles[index].vx +
                sin(particles[index].flutterPhase + localMs / 1000 * particles[index].flutterSpeed) *
                particles[index].flutterAmp) * dt
            particles[index].y += particles[index].vy * dt
            particles[index].rotation += particles[index].vRot * dt
        }
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        for p in particles {
            let localMs = elapsedMs - p.delayMs
            guard localMs >= 0, localMs <= p.lifeMs else { continue }
            let progress = localMs / p.lifeMs
            let fadeOut = progress > 0.72 ? max(0, 1 - (progress - 0.72) / 0.28) : 1
            let alpha = min(1, localMs / 70) * fadeOut
            guard alpha > 0.01 else { continue }
            let tilt = 0.45 + 0.55 * abs(cos(p.flutterPhase + localMs / 1000 * p.flutterSpeed * 1.3))
            ctx.saveGState()
            ctx.setAlpha(alpha)
            ctx.setFillColor(Self.colors[p.color].cgColor)
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: p.rotation)
            ctx.scaleBy(x: 1, y: tilt)
            let s = p.size
            switch p.shape {
            case 2:
                ctx.beginPath()
                for i in 0..<10 {
                    let r = s * 0.78 * (i.isMultiple(of: 2) ? 1 : 0.46)
                    let a = Double(i) * .pi / 5 - .pi / 2
                    if i == 0 { ctx.move(to: CGPoint(x: cos(a) * r, y: sin(a) * r)) }
                    else { ctx.addLine(to: CGPoint(x: cos(a) * r, y: sin(a) * r)) }
                }
                ctx.closePath()
                ctx.fillPath()
            case 3:
                ctx.fillEllipse(in: CGRect(x: -s * 0.48, y: -s * 0.48, width: s * 0.96, height: s * 0.96))
            case 4:
                let r = s * 0.65
                ctx.beginPath()
                ctx.move(to: CGPoint(x: 0, y: -r))
                ctx.addLine(to: CGPoint(x: r * 0.9, y: r * 0.75))
                ctx.addLine(to: CGPoint(x: -r * 0.9, y: r * 0.75))
                ctx.closePath()
                ctx.fillPath()
            case 1:
                ctx.fill(CGRect(x: -s * 0.25, y: -s * 0.9, width: s * 0.5, height: s * 1.8))
            default:
                ctx.fill(CGRect(x: -s * 0.55, y: -s * 0.35, width: s * 1.1, height: s * 0.7))
            }
            ctx.restoreGState()
        }
    }
}
