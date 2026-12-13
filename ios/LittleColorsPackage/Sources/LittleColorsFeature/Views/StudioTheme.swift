import SwiftUI

enum StudioMetrics {
    static let controlTarget: CGFloat = 48
    static let controlCorner: CGFloat = 16
    static let surfaceCorner: CGFloat = 24
    static let relatedSpacing: CGFloat = 12
    static let sectionSpacing: CGFloat = 16
}

struct StudioTheme {
    let dark: Bool
    private func tone(_ light: UInt32, _ dark: UInt32) -> Color {
        ArtworkColor(argb: 0xff000000 | (self.dark ? dark : light)).color
    }
    var background: Color { tone(0xf6f5ef, 0x121b2b) }
    var paper: Color { tone(0xfffefa, 0x1d2a3d) }
    var canvas: Color { tone(0xfffefa, 0x263348) }
    var well: Color { tone(0xeef1f4, 0x202c3e) }
    var accent: Color { tone(0x3457e8, 0x8da2ff) }
    var primaryInk: Color { tone(0xffffff, 0x121b2b) }
    var soft: Color { tone(0xe7ecff, 0x2b3a56) }
    var border: Color { tone(0xd9e0e8, 0x3b4a60) }
    var ink: Color { tone(0x18243a, 0xf3f5f7) }
    var muted: Color { tone(0x536176, 0xc0c9d5) }
    var green: Color { tone(0xe4f3e9, 0x203d35) }

    var backdrop: some View {
        background.ignoresSafeArea()
    }
}

struct StudioButtonStyle: ButtonStyle {
    let dark: Bool
    var primary = false
    var selected = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let theme = StudioTheme(dark: dark)
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .frame(maxWidth: .infinity, minHeight: StudioMetrics.controlTarget)
            .foregroundStyle(primary ? theme.primaryInk : theme.ink)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: StudioMetrics.controlCorner).fill(primary ? theme.accent : selected ? theme.green : theme.soft)
                    .shadow(color: theme.ink.opacity(0.14), radius: 2, y: configuration.isPressed ? 1 : 3)
            }
            .offset(y: configuration.isPressed ? 1 : 0)
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
    }
}

extension View {
    func studioCard(_ theme: StudioTheme) -> some View {
        padding(20).background(theme.paper, in: RoundedRectangle(cornerRadius: StudioMetrics.surfaceCorner))
            .overlay(RoundedRectangle(cornerRadius: StudioMetrics.surfaceCorner).stroke(theme.border, lineWidth: 1))
            .shadow(color: theme.ink.opacity(theme.dark ? 0.12 : 0.055), radius: 12, y: 4)
    }
}

struct StudioEmblem: View {
    let theme: StudioTheme

    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.95, green: 0.45, blue: 0.39)).frame(width: 19).offset(x: -9, y: -8)
            Circle().fill(Color(red: 1, green: 0.78, blue: 0.34)).frame(width: 18).offset(x: 10, y: -9)
            Circle().fill(.mint).frame(width: 18).offset(x: -8, y: 10)
            Circle().fill(Color(red: 0.18, green: 0.68, blue: 0.76)).frame(width: 19).offset(x: 10, y: 9)
            Circle().fill(theme.accent).frame(width: 12)
        }.frame(width: 46, height: 46).accessibilityHidden(true)
    }
}
