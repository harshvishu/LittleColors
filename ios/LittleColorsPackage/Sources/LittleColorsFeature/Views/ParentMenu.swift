import SwiftUI

struct ParentMenu: View {
    @Bindable var session: PlaySession
    private var theme: StudioTheme { session.theme }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 780
            let catalogWidth = (wide
                ? min(1060, geometry.size.width - 32) - 336 - StudioMetrics.sectionSpacing
                : geometry.size.width - 32) - 40
            let columns = catalogWidth >= 560 ? 5 : catalogWidth >= 440 ? 4 : 3
            ScrollView {
                VStack(spacing: StudioMetrics.sectionSpacing) {
                    header
                    if wide {
                        HStack(alignment: .top, spacing: StudioMetrics.sectionSpacing) {
                            catalog(columns: columns).frame(maxWidth: .infinity)
                            controls(includeStart: true).frame(width: 336)
                        }
                    } else {
                        catalog(columns: columns)
                        controls(includeStart: false)
                    }
                }.frame(maxWidth: 1060).padding(16).frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("parent-menu")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !wide {
                    Button("Start playing", systemImage: "play.fill", action: session.start)
                        .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: true))
                        .accessibilityIdentifier("start-play")
                        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
                        .background(theme.paper)
                        .overlay(alignment: .top) { Rectangle().fill(theme.border).frame(height: 1) }
                }
            }
        }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: StudioMetrics.sectionSpacing) { heading; Spacer(minLength: 0); sections }
            VStack(spacing: StudioMetrics.relatedSpacing) { heading; sections }
        }.studioCard(theme)
    }

    private var heading: some View {
        HStack(spacing: 10) {
            StudioEmblem(theme: theme).background(theme.soft, in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 3) {
                Text("Little Colors").font(.system(size: 28, weight: .heavy, design: .rounded))
                Text("100 pages · ABC & 123 studio")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted)
            }.fixedSize(horizontal: true, vertical: false)
        }
    }

    private var sections: some View {
        HStack(spacing: 8) {
            Button("Coloring", systemImage: "pencil") { session.preferences.learningSelected = false }
                .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: !session.preferences.learningSelected))
                .accessibilityIdentifier("section-coloring")
            Button("Learning", systemImage: "star.fill") { session.preferences.learningSelected = true }
                .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: session.preferences.learningSelected))
                .accessibilityIdentifier("section-learning")
            Button(action: session.toggleTheme) {
                Image(systemName: theme.dark ? "sun.max.fill" : "moon.fill").frame(width: 32)
            }.buttonStyle(StudioButtonStyle(dark: theme.dark))
                .accessibilityLabel(theme.dark ? "Switch to light mode" : "Switch to dark mode")
                .accessibilityIdentifier("menu-theme")
                .fixedSize(horizontal: true, vertical: false)
        }.frame(maxWidth: 360)
    }

    private func catalog(columns: Int) -> some View {
        VStack(spacing: StudioMetrics.relatedSpacing) {
            HStack {
                if session.preferences.learningSelected {
                    Text("Choose a lesson").font(.headline)
                    Spacer()
                    ForEach(LearningBook.allCases, id: \.self) { book in
                        Button(book.label) { session.preferences.learningBook = book }
                            .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: session.preferences.learningBook == book))
                            .frame(width: 60).accessibilityIdentifier("book-\(book.rawValue)")
                    }
                } else {
                    Button { turnShelf(-1) } label: { Image(systemName: "chevron.left") }
                        .buttonStyle(StudioButtonStyle(dark: theme.dark)).frame(width: 48)
                        .accessibilityLabel("Previous shelf").accessibilityIdentifier("previous-shelf")
                    Spacer()
                    Text("Pictures \(shelf * 10 + 1)-\(shelf * 10 + 10)").font(.headline)
                    Spacer()
                    Button { turnShelf(1) } label: { Image(systemName: "chevron.right") }
                        .buttonStyle(StudioButtonStyle(dark: theme.dark)).frame(width: 48)
                        .accessibilityLabel("Next shelf").accessibilityIdentifier("next-shelf")
                }
            }
            Rectangle().fill(theme.border).frame(height: 1)
            if session.preferences.learningSelected {
                let lessons = session.catalog.lessons(session.preferences.learningBook)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8),
                                         count: session.preferences.learningBook == .abc ? 6 : 5), spacing: 12) {
                    ForEach(Array(lessons.enumerated()), id: \.element.id) { index, lesson in
                        Button { session.preferences.lessonIndex = index } label: {
                            Text(lesson.symbol).font(.system(size: 25, weight: .heavy, design: .rounded))
                                .frame(height: session.preferences.learningBook == .abc ? 44 : 88)
                        }.buttonStyle(StudioButtonStyle(dark: theme.dark, primary: session.preferences.lessonIndex == index))
                            .accessibilityLabel("Lesson \(lesson.symbol)")
                            .accessibilityIdentifier("lesson-\(lesson.symbol)")
                    }
                }.frame(maxHeight: .infinity, alignment: .center)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 12) {
                    ForEach(shelf * 10..<shelf * 10 + 10, id: \.self) { index in
                        let picture = session.catalog.pictures[index]
                        Button { session.preferences.page = index } label: {
                            VStack(spacing: 4) {
                                VectorPictureView(picture: picture, dark: theme.dark)
                                    .frame(height: 72).allowsHitTesting(false)
                                Text(picture.name).font(.system(size: 12, weight: .bold, design: .rounded))
                                    .multilineTextAlignment(.center).lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: 32)
                            }.padding(5).frame(maxWidth: .infinity)
                                .background(index == session.preferences.page ? theme.soft : theme.well,
                                            in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16)
                                    .stroke(index == session.preferences.page ? theme.accent : theme.border, lineWidth: 2))
                        }.buttonStyle(.plain).accessibilityLabel(picture.name)
                            .accessibilityAddTraits(index == session.preferences.page ? .isSelected : [])
                            .accessibilityIdentifier("picture-\(index)")
                    }
                }
                HStack(spacing: 6) {
                    ForEach(0..<10, id: \.self) { index in
                        Circle().fill(index == shelf ? theme.accent : theme.border).frame(width: 7, height: 7)
                    }
                }.accessibilityHidden(true)
            }
        }.frame(minHeight: 380).studioCard(theme)
    }

    private func controls(includeStart: Bool) -> some View {
        VStack(spacing: StudioMetrics.relatedSpacing) {
            HStack(spacing: 12) {
                VectorPictureView(picture: session.preferences.learningSelected ? session.lesson.illustration : session.picture,
                                  dark: theme.dark)
                    .frame(width: 88, height: 88).background(theme.canvas, in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 5) {
                    Text(session.preferences.learningSelected ? "Letter and number studio" : "Picture \(session.preferences.page + 1) of 100")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(theme.accent)
                    Text(session.currentTitle).font(.system(size: 21, weight: .heavy, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text(session.preferences.learningSelected ? "\(session.lesson.strokes.count) trace strokes" : "\(session.picture.regions.count) color regions")
                        .font(.caption).foregroundStyle(theme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(10).background(theme.well, in: RoundedRectangle(cornerRadius: 20))
            label("PLAY MODE")
            HStack(spacing: 7) {
                ForEach(DrawingMode.allCases, id: \.self) { mode in
                    let unavailable = session.preferences.learningSelected && mode == .freehand
                    Button {
                        if session.preferences.learningSelected { session.preferences.learningFollow = mode == .follow }
                        else { session.preferences.mode = mode }
                    } label: {
                        Text(mode.label).font(.system(size: 12, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center).lineLimit(2)
                    }.buttonStyle(StudioButtonStyle(dark: theme.dark, primary: selected(mode)))
                        .disabled(unavailable).opacity(unavailable ? 0.35 : 1)
                        .accessibilityAddTraits(selected(mode) ? .isSelected : [])
                        .accessibilityIdentifier("mode-\(mode.rawValue)")
                }
            }
            label("AUDIO & KEEPSAKES")
            HStack(spacing: 8) {
                Button(session.preferences.sounds ? "Sound on" : "Sound off",
                       systemImage: session.preferences.sounds ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                    session.preferences.sounds.toggle()
                }.buttonStyle(StudioButtonStyle(dark: theme.dark, selected: session.preferences.sounds))
                    .accessibilityIdentifier("toggle-sound")
                Button(session.preferences.music ? "Music on" : "Music off", systemImage: "music.note") {
                    session.preferences.music.toggle()
                }.buttonStyle(StudioButtonStyle(dark: theme.dark, selected: session.preferences.music))
                    .accessibilityIdentifier("toggle-music")
            }
            HStack(spacing: 8) {
                Button("Gallery (\(session.galleryCount))", systemImage: "photo.on.rectangle") { session.galleryVisible = true }
                    .buttonStyle(StudioButtonStyle(dark: theme.dark)).accessibilityIdentifier("open-gallery")
                Button(session.preferences.autoSaveGallery ? "Auto-save" : "Manual save", systemImage: "camera.fill") {
                    session.preferences.autoSaveGallery.toggle()
                }.buttonStyle(StudioButtonStyle(dark: theme.dark, selected: session.preferences.autoSaveGallery))
                    .accessibilityIdentifier("toggle-autosave")
            }
            if includeStart {
                Button("Start playing", systemImage: "play.fill", action: session.start)
                    .buttonStyle(StudioButtonStyle(dark: theme.dark, primary: true))
                    .accessibilityIdentifier("start-play")
            }
            HStack {
                Button { session.helpVisible = true } label: {
                    Text("Guided Access").frame(minHeight: 48).contentShape(Rectangle())
                }.accessibilityIdentifier("guided-access-help")
                Spacer()
                Button { session.privacyVisible = true } label: {
                    Text("Privacy & credits").frame(minHeight: 48).contentShape(Rectangle())
                }
            }.font(.system(size: 12, weight: .semibold)).tint(theme.accent)
            Text("Sound respects Silent Mode. Saved drawings stay on this device.")
                .font(.system(size: 11)).foregroundStyle(theme.muted).frame(maxWidth: .infinity, alignment: .leading)
        }.studioCard(theme)
    }

    private var shelf: Int { session.preferences.page / 10 }
    private func turnShelf(_ direction: Int) { session.preferences.page = ((shelf + direction + 10) % 10) * 10 }
    private func selected(_ mode: DrawingMode) -> Bool {
        session.preferences.learningSelected
            ? mode == (session.preferences.learningFollow ? .follow : .assisted)
            : mode == session.preferences.mode
    }
    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .heavy)).foregroundStyle(theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
