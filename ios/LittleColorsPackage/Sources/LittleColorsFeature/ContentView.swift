import SwiftUI
import UIKit

@MainActor
public struct ContentView: View {
    @State private var session: PlaySession?
    @State private var loadError: String?
    @Environment(\.scenePhase) private var phase

    public var body: some View {
        Group {
            if let session { StudioRoot(session: session) }
            else {
                VStack(spacing: 20) {
                    StudioEmblem(theme: StudioTheme(dark: false))
                    Text("Little Colors").font(.largeTitle.bold())
                    if let loadError {
                        Text(loadError).multilineTextAlignment(.center)
                        Button("Try again", action: load)
                    } else { ProgressView("Opening your studio") }
                }.padding(30)
            }
        }.task { if session == nil { load() } }
            .onChange(of: phase) { _, value in session?.setActive(value == .active) }
            .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.guidedAccessStatusDidChangeNotification)) { _ in
                session?.guidedAccessChanged()
            }
    }

    public init() {}

    private func load() {
        do {
            session = try PlaySession()
            session?.setActive(phase == .active)
            loadError = nil
        } catch { loadError = error.localizedDescription }
    }
}

private struct StudioRoot: View {
    @Bindable var session: PlaySession

    var body: some View {
        ZStack {
            session.theme.backdrop
            if session.playing { PlayScreen(session: session) }
            else { ParentMenu(session: session) }
            if session.shutter { Color.white.opacity(0.35).ignoresSafeArea().allowsHitTesting(false) }
            if let message = session.toast {
                VStack { Spacer(); Text(message).font(.subheadline.bold()).padding(14)
                    .background(session.theme.paper, in: Capsule()).shadow(radius: 6).padding(.bottom, 30) }
                    .allowsHitTesting(false)
            }
            if let hold = session.holdFeedback {
                Color.black.opacity(0.32).ignoresSafeArea().allowsHitTesting(false)
                VStack(spacing: 16) {
                    ZStack {
                        Circle().stroke(session.theme.soft, lineWidth: 7)
                        Circle().trim(from: 0, to: hold.fraction).stroke(session.theme.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: "hand.point.up.fill").font(.title)
                    }.frame(width: 72, height: 72)
                    Text(hold.title).font(.title3.bold()).multilineTextAlignment(.center)
                    Text("Keep holding to continue.\nRelease to stay and keep playing.")
                        .font(.subheadline).multilineTextAlignment(.center)
                }.studioCard(session.theme).frame(maxWidth: 330).padding(20)
                    .allowsHitTesting(false).accessibilityIdentifier("hold-feedback")
            }
        }.foregroundStyle(session.theme.ink)
            .fontDesign(.rounded).preferredColorScheme(session.preferences.darkMode ? .dark : .light)
            .sheet(isPresented: $session.galleryVisible, onDismiss: { Task { await session.refreshGallery() } }) {
                GalleryView(store: session.galleryStore, dark: session.preferences.darkMode,
                            autoSave: $session.preferences.autoSaveGallery,
                            onExport: { item, share in session.requestExport(item, share: share, fromGallery: true) },
                            onError: { session.errorMessage = $0 })
                    .modifier(ExportPresenter(session: session, fromGallery: true))
                    .preferredColorScheme(session.preferences.darkMode ? .dark : .light)
            }
            .sheet(isPresented: $session.helpVisible) {
                GuidedAccessHelp(active: session.guidedAccess)
            }
            .sheet(isPresented: $session.privacyVisible) { PrivacyAndCredits() }
            .modifier(ExportPresenter(session: session, fromGallery: false))
            .task { await session.refreshGallery() }
    }
}

private struct ExportPresenter: ViewModifier {
    @Bindable var session: PlaySession
    let fromGallery: Bool

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { session.exportFromGallery == fromGallery ? session.exportSheet : nil },
                                 set: { if session.exportFromGallery == fromGallery { session.exportSheet = $0 } }),
                   onDismiss: session.exportDismissed) { item in
                switch item {
                case .guidance:
                    VStack(spacing: 22) {
                        Image(systemName: "lock.shield.fill").font(.system(size: 48))
                        Text("A parent needs to help").font(.title2.bold())
                        Text(session.exportInformation).multilineTextAlignment(.center)
                        Button("Continue", action: session.continueExport).buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("continue-export")
                            .disabled(session.preparingExport != nil)
                        if session.preparingExport != nil { ProgressView("Preparing PNG") }
                        Button("Cancel", action: session.exportFinished).buttonStyle(.bordered)
                    }.padding(30).presentationDetents([.medium, .large])
                        .interactiveDismissDisabled()
                case .share(let url):
                    KeepsakeShareSheet(url: url, onFinish: session.exportFinished,
                                       onError: { session.report($0); session.exportFinished() })
                case .document(let url):
                    KeepsakeDocumentExporter(url: url) { result in
                        if case .failure(let error) = result { session.report(error) }
                        session.exportFinished()
                    }
                }
            }
            .alert("Little Colors", isPresented: Binding(
                get: { session.errorMessage != nil && session.galleryVisible == fromGallery },
                set: { if !$0 { session.errorMessage = nil } })) {
                    Button("OK") { session.errorMessage = nil }
                } message: { Text(session.errorMessage ?? "") }
    }
}

private struct GuidedAccessHelp: View {
    let active: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label(active ? "Guided Access is active" : "Guided Access is not active",
                          systemImage: active ? "lock.shield.fill" : "lock.open.fill").font(.headline)
                    Text("Keep little hands in Little Colors").font(.title2.bold())
                    Text("1. In Settings, open Accessibility, then Guided Access, and turn it on.\n\n2. Choose a Guided Access passcode or supported biometric exit option.\n\n3. Return here, start playing, then triple-click your device's side or Home button and choose Guided Access.\n\n4. To finish or share outside this app, use the same system shortcut, authenticate, and end Guided Access.")
                    Text("The app cannot enable or end Guided Access for you. In-app holds only prevent accidental taps; they are not authentication.")
                        .foregroundStyle(.secondary)
                    Text("Home: hold 2 seconds. End play: hold 5 seconds. Theme: hold 1.2 seconds. Freehand Finish: hold 1.5 seconds.")
                        .font(.subheadline)
                }.padding(24)
            }.navigationTitle("Parent controls").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct PrivacyAndCredits: View {
    @Environment(\.dismiss) private var dismiss
    @State private var credits = ""
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Private, offline play").font(.title2.bold())
                    Text("No accounts, ads, analytics, tracking, app networking or automatic uploads. Settings stay local. Editable drawings live in memory; Gallery PNGs are kept privately and excluded from backup. Deleting the app deletes its Gallery. Export only happens when you choose Share or Save to Files.")
                    Text("The camera button captures your artwork, not a device-camera photo. Sound respects Silent Mode. End play does not quit the app.")
                    Text("Credits & license").font(.title2.bold())
                    Text(failure ?? credits).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                }.padding(24)
            }.navigationTitle("Privacy & credits").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                .task {
                    do {
                        credits = try (["NOTICE", "credits/artwork-CREDITS.txt", "credits/LICENSE-GRAPHICS.txt",
                                        "credits/learning-audio-CREDITS.txt", "credits/coloring-audio-CREDITS.txt",
                                        "credits/music-CREDITS.txt"]).map {
                            try String(contentsOf: ArtworkCatalog.resourceURL($0), encoding: .utf8)
                        }.joined(separator: "\n\n")
                    } catch { failure = "Could not read the bundled credits: \(error.localizedDescription)" }
                }
        }
    }
}
