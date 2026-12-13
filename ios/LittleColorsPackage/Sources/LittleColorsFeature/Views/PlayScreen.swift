import SwiftUI

struct PlayScreen: View {
    @Bindable var session: PlaySession
    private var theme: StudioTheme { session.theme }

    var body: some View {
        VStack(spacing: 8) {
            toolbar
            ZStack {
                theme.canvas
                if session.revealed {
                    LearningRevealArtwork(lesson: session.lesson, dark: theme.dark,
                                          tapped: session.count, replay: session.replay,
                                          counts: session.countState.assigned,
                                          bounceSlot: session.bounceSlot, bounceAll: session.bounceAll)
                } else {
                    DrawingCanvas(engine: session.engine, dark: theme.dark,
                                  active: session.acceptingInput && session.holdFeedback == nil)
                    if session.introVisible {
                        theme.canvas
                        Text(session.lesson.symbol).font(.system(size: 160, weight: .heavy, design: .rounded))
                            .foregroundStyle(theme.accent).accessibilityIdentifier("lesson-intro")
                    }
                }
                if session.engine.status.choosing && !session.resumeRequired { picker }
            }.clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(theme.border, lineWidth: 2))
                .rotation3DEffect(.degrees(session.flipAngle), axis: (x: 0, y: 1, z: 0))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }.padding(.horizontal, 12).padding(.vertical, 8)
            .overlay {
                if session.resumeRequired {
                    theme.background.opacity(0.92)
                    VStack(spacing: 20) {
                        Image(systemName: "pause.circle.fill").font(.system(size: 42)).foregroundStyle(theme.accent)
                        Text("Play paused").font(.title2.bold())
                        Text(session.guidedAccess ? "Guided Access is active." : "Guided Access is not active. You can enable it with your device's shortcut.")
                            .multilineTextAlignment(.center)
                        Button(session.guidedAccess ? "Resume protected play" : "Resume without Guided Access", action: session.resume)
                            .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: true))
                            .accessibilityIdentifier("resume-play")
                        Button("Guided Access instructions") { session.helpVisible = true }
                            .buttonStyle(StudioButtonStyle(dark: theme.dark))
                        Button("Parent menu") { session.home() }.buttonStyle(StudioButtonStyle(dark: theme.dark))
                    }.frame(maxWidth: 400).padding(24)
                }
            }
            .overlay { CelebrationView(burst: session.celebration) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("play-screen")
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            HoldControl(symbol: "house.fill", title: "Hold two seconds for Home", duration: 2,
                        dark: theme.dark, enabled: session.active, identifier: "home-hold",
                        feedback: session.setFeedback, action: { session.home() })
            VStack(spacing: 2) {
                Text(session.engine.status.choosing ? "Pick a color" :
                        session.preferences.learningSelected ? session.lesson.symbol : session.picture.name)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                Text(session.revealed ? "Tap to hear again" : session.engine.status.hint)
                    .font(.system(size: 11, weight: .semibold))
                    .multilineTextAlignment(.center).lineLimit(2)
                    .foregroundStyle(theme.muted)
            }.frame(maxWidth: .infinity)
            if session.preferences.learningSelected {
                Button(action: session.replay) { Image(systemName: "speaker.wave.2.fill") }
                    .buttonStyle(StudioButtonStyle(dark: theme.dark)).frame(width: 48)
                    .accessibilityLabel("Replay narration").accessibilityIdentifier("replay-narration")
            }
            Button(action: session.manualCapture) { Image(systemName: "camera.fill") }
                .buttonStyle(StudioButtonStyle(dark: theme.dark)).frame(width: 48)
                .accessibilityLabel("Save snapshot to Gallery").accessibilityIdentifier("camera")
            HoldControl(symbol: theme.dark ? "sun.max.fill" : "moon.fill", title: "Hold to change theme",
                        duration: 1.2, dark: theme.dark, enabled: session.active, identifier: "theme-hold",
                        feedback: session.setFeedback, action: session.toggleTheme)
            HoldControl(symbol: "xmark", title: "Hold five seconds to end play", duration: 5,
                        dark: theme.dark, enabled: session.active, identifier: "end-hold",
                        feedback: session.setFeedback, action: { session.home(endPlay: true) })
        }
    }

    @ViewBuilder private var footer: some View {
        let status = session.engine.status
        if status.done || session.revealed {
            if !session.preferences.learningSelected || session.revealed {
                HStack(spacing: 10) {
                    Button(session.preferences.learningSelected ? "Trace again" : "Again", action: session.start)
                        .buttonStyle(StudioButtonStyle(dark: theme.dark)).accessibilityIdentifier("again")
                    Button("Share", systemImage: "square.and.arrow.up", action: session.shareCurrent)
                        .buttonStyle(StudioButtonStyle(dark: theme.dark)).accessibilityIdentifier("share-completed")
                    Button("Next", systemImage: "arrow.right", action: session.next)
                        .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: true)).accessibilityIdentifier("next")
                }
            }
        } else if status.freehand {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(session.picture.swatches, id: \.name) { swatch in swatchButton(swatch) }
                }
                HStack(spacing: 10) {
                    Button("Eraser", systemImage: "eraser.fill", action: session.engine.erase)
                        .buttonStyle(StudioButtonStyle(dark: theme.dark, selected: status.erasing))
                        .accessibilityIdentifier("eraser")
                    Button("Clear", action: session.clear).buttonStyle(StudioButtonStyle(dark: theme.dark))
                        .accessibilityIdentifier("clear")
                    HStack(spacing: 5) {
                        HoldControl(symbol: "checkmark", title: "Hold to finish", duration: 1.5,
                                    dark: theme.dark, enabled: session.acceptingInput, identifier: "finish-hold",
                                    feedback: session.setFeedback, action: session.engine.finish)
                        Text("Finish").font(.system(size: 13, weight: .bold))
                    }.frame(maxWidth: .infinity)
                }
            }
        } else {
            Text(session.preferences.learningSelected ? "Trace, discover, and tap to hear again" : "One little touch at a time")
                .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(theme.muted)
                .frame(minHeight: 24)
        }
    }

    private var picker: some View {
        GeometryReader { geometry in
            let columns = geometry.size.width > 600 || geometry.size.width > geometry.size.height ? 3 : 2
            let rows = 6 / columns
            let height = max(48, (geometry.size.height - 32 - CGFloat(rows - 1) * 12) / CGFloat(rows) - 6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
                ForEach(session.picture.swatches, id: \.name) { swatch in
                    paintCard(swatch, height: height)
                }
            }.padding(16).background(theme.paper)
        }.accessibilityElement(children: .contain).accessibilityIdentifier("color-picker")
    }

    private func paintCard(_ swatch: PaletteSwatch, height: CGFloat) -> some View {
        let suggested = session.engine.status.suggested == swatch.color
        return Button { session.pick(swatch) } label: {
            VStack(spacing: 4) {
                HStack { Spacer(); Text(suggested ? "Try me!" : " ").font(.caption.bold()) }
                Spacer(minLength: 0)
                Image(systemName: suggested ? "hand.point.up.left.fill" : "paintpalette.fill")
                    .font(.system(size: min(45, height / 3), weight: .bold))
                    .foregroundStyle(suggested ? theme.accent : theme.ink.opacity(0.3))
                    .padding(8).background(theme.paper.opacity(suggested ? 0.9 : 0.3), in: Circle())
                Spacer(minLength: 0)
                Text(swatch.name).font(.system(size: 18, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center).lineLimit(2)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(theme.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 10))
            }.foregroundStyle(theme.ink).padding(10).frame(maxWidth: .infinity).frame(height: height)
                .background(swatch.color.color, in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(theme.ink.opacity(0.7), lineWidth: 2))
                .padding(3).overlay(RoundedRectangle(cornerRadius: 24).stroke(suggested ? .yellow : .clear, lineWidth: 4))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(suggested ? "\(swatch.name), suggested color" : swatch.name)
            .accessibilityIdentifier("swatch-\(PlaySession.slug(swatch.name))")
    }

    private func swatchButton(_ swatch: PaletteSwatch) -> some View {
        Button { session.pick(swatch) } label: {
            RoundedRectangle(cornerRadius: 12).fill(swatch.color.color)
                    .frame(height: 36)
                    .overlay(RoundedRectangle(cornerRadius: 12)
                        .stroke(theme.ink.opacity(0.18), lineWidth: 1))
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 17)
                        .stroke(session.engine.status.selected == swatch.color
                                && !session.engine.status.erasing ? theme.accent : .clear, lineWidth: 3))
                    .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(swatch.name)
            .accessibilityIdentifier("swatch-\(PlaySession.slug(swatch.name))")
    }
}
