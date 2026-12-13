import SwiftUI

struct LearningRevealArtwork: View {
    let lesson: LearningLesson
    let dark: Bool
    var tapped: ((Int) -> Void)?
    var replay: (() -> Void)?
    var counts: [Int] = []
    var bounceSlot: Int?
    var bounceAll = false

    var body: some View {
        GeometryReader { geometry in
            let columns = min(lesson.count, geometry.size.width >= geometry.size.height ? 5 : 3)
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                let rows = (lesson.count + columns - 1) / columns
                let edge = min(geometry.size.width / CGFloat(columns), max(1, (geometry.size.height - 70) / CGFloat(rows)))
                VStack(spacing: 0) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(row * columns..<min((row + 1) * columns, lesson.count), id: \.self) { slot in
                                Button {
                                    if lesson.book == .numbers { tapped?(slot) } else { replay?() }
                                } label: {
                                    VectorPictureView(picture: lesson.illustration, dark: dark)
                                        .frame(width: edge, height: edge * 0.94)
                                        .scaleEffect(bounceAll || bounceSlot == slot ? 1.13 : 1)
                                        .animation(.easeInOut(duration: 0.16), value: bounceSlot)
                                        .animation(.easeInOut(duration: 0.16), value: bounceAll)
                                }.buttonStyle(.plain)
                                    .accessibilityLabel(lesson.book == .numbers ? "Count object \(slot + 1)" : lesson.caption)
                                    .accessibilityValue(lesson.book == .numbers && counts.indices.contains(slot) && counts[slot] > 0
                                                        ? "Count \(counts[slot])" : "")
                                    .accessibilityIdentifier("count-object-\(slot)")
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                Button(action: { replay?() }) {
                    Text(lesson.revealCaption).font(.system(size: 28, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.plain).foregroundStyle(StudioTheme(dark: dark).ink)
                    .accessibilityIdentifier("reveal-caption")
            }.padding(12)
                .background {
                    Color.clear.contentShape(Rectangle()).onTapGesture { replay?() }
                }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("learning-reveal")
    }
}
