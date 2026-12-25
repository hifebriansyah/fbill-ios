import SwiftUI

// The colours of the website (../fbill-web/web/style.css), which has one theme only: light.
extension Color {
    private init(_ hex: UInt32) { self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let paper = Color(0xF4E9D6)
    static let card = Color(0xFAF1E2)
    static let hover = Color(0xF3E7D3)
    static let field = Color(0xFFF9EF)
    static let line = Color(0xCFC5B6)
    static let ink = Color(0x201B11)
    static let muted = Color(0x5F584C)
    static let main = Color(0x3D3831)
    static let accentRed = Color(0x9A4525)
    static let warn = Color(0xFFDDB9)
    static let bad = Color(0xAF2F25)
    static let badSoft = Color(0xFFDAD5)
}

extension Font {
    static func title(_ style: Font.TextStyle) -> Font { .system(style, design: .serif, weight: .bold) }
}

/// A Lucide icon that grows with the text.
struct Icon: View {
    let name: String
    @ScaledMetric var size: CGFloat = 20

    init(_ name: String, size: CGFloat = 20) {
        self.name = name
        _size = ScaledMetric(wrappedValue: size)
    }

    var body: some View { Image(name).resizable().frame(width: size, height: size).accessibilityHidden(true) }
}

struct BoxStyle: ButtonStyle {
    var main = false, danger = false, wide = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).multilineTextAlignment(.center)
            .foregroundStyle(main ? Color.card : danger ? .bad : .ink)
            .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
            .background(main ? Color.main : .card, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(main ? Color.main : .line) }
            .contentShape(.rect(cornerRadius: 10)).opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
    }
}

struct RoundStyle: ButtonStyle {
    var plain = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Color.ink).frame(width: 40, height: 40)
            .background(plain ? .clear : Color.card, in: .circle).overlay { Circle().strokeBorder(plain ? .clear : Color.line) }
            .padding(2).contentShape(.circle).opacity(!enabled ? 0.45 : configuration.isPressed ? 0.6 : 1)
    }
}

extension ButtonStyle where Self == BoxStyle {
    static func box(main: Bool = false, danger: Bool = false, wide: Bool = false) -> BoxStyle { BoxStyle(main: main, danger: danger, wide: wide) }
}

extension View {
    func card(padding: CGFloat = 0) -> some View {
        self.padding(padding).background(Color.card, in: .rect(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.line) }
    }

    func fieldBox(radius: CGFloat = 8) -> some View {
        padding(.horizontal, 12).frame(minHeight: 46).background(Color.field, in: .rect(cornerRadius: radius)).overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.line) }
    }
}

/// A coloured line of text with something to press at the end.
struct Note<End: View>: View {
    let text: String
    var bad = false
    @ViewBuilder var end: End

    var body: some View {
        HStack(spacing: 8) {
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 46)
        .background(bad ? Color.badSoft : .warn, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

extension Note where End == EmptyView {
    init(_ text: String, bad: Bool = false) { self.init(text: text, bad: bad) { EmptyView() } }
}
