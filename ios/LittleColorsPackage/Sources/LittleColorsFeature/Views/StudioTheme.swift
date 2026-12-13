import SwiftUI

struct StudioTheme {
    let dark: Bool
    private func tone(_ light: UInt32, _ dark: UInt32) -> Color {
        ArtworkColor(argb: 0xff000000 | (self.dark ? dark : light)).color
    }
    var background: Color { tone(0xf4eefb, 0x1b1726) }
    var paper: Color { tone(0xfffdf8, 0x252035) }
    var canvas: Color { tone(0xfffdf8, 0x2b253c) }
    var well: Color { tone(0xf7f2fc, 0x1f1a2e) }
    var purple: Color { tone(0x655099, 0x7d66ba) }
    var soft: Color { tone(0xece2fa, 0x332c47) }
    var border: Color { tone(0xdfd4ec, 0x3f3758) }
    var ink: Color { tone(0x302940, 0xf0ebf8) }
    var muted: Color { ink.opacity(0.7) }
    var green: Color { tone(0xe5f5ec, 0x223b33) }

    var backdrop: some View {
        ZStack {
            background
            RadialGradient(colors: [.orange.opacity(dark ? 0.06 : 0.13), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 450)
            RadialGradient(colors: [.blue.opacity(dark ? 0.1 : 0.12), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 500)
            RadialGradient(colors: [.pink.opacity(0.08), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 500)
        }.ignoresSafeArea()
    }
}

struct StudioButtonStyle: ButtonStyle {
    let dark: Bool
    var primary = false
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        let theme = StudioTheme(dark: dark)
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(primary ? .white : theme.ink)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 16).fill(primary ? theme.purple : selected ? theme.green : theme.soft)
                    .shadow(color: theme.ink.opacity(0.16), radius: 0, y: configuration.isPressed ? 1 : 3)
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension View {
    func studioCard(_ theme: StudioTheme) -> some View {
        padding(18).background(theme.paper, in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(theme.border, lineWidth: 2))
    }
}

struct StudioEmblem: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(red: 0.98, green: 0.45, blue: 0.51)).frame(width: 19).offset(x: -9, y: -8)
            Circle().fill(.yellow).frame(width: 18).offset(x: 10, y: -9)
            Circle().fill(.mint).frame(width: 18).offset(x: -8, y: 10)
            Circle().fill(.cyan).frame(width: 19).offset(x: 10, y: 9)
            Circle().fill(.purple).frame(width: 12)
        }.frame(width: 46, height: 46).accessibilityHidden(true)
    }
}
