import SwiftUI

/// The web game's colours and fonts (`:root` variables and the retro skin).
enum Theme {
    static let ink = Color(hex: 0x1a2a78)
    static let chalk = Color.white
    static let dim = Color(hex: 0xd2ddf8)
    static let blue = Color(hex: 0x4d94ff)
    static let red = Color(hex: 0xff5a4f)
    static let gold = Color(hex: 0xffc23d)
    static let panel = Color(hex: 0x1d328e)
    static let navy = Color(hex: 0x14205e)
    static let line = Color.white.opacity(0.34)
    static let good = Color(hex: 0x7fe3a8)
    static let bad = Color(hex: 0xff8a7a)
    static let buttonText = Color(hex: 0x1a1405)

    static func display(_ size: CGFloat) -> Font { .custom("PressStart2P-Regular", fixedSize: size) }
    static func body(_ size: CGFloat) -> Font { .custom("VT323-Regular", fixedSize: size) }
}
extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
    }
}

/// `.btn`: gold block with a black border and hard shadow. `.ghost`: translucent dark with a chalk border.
struct RetroButtonStyle: ButtonStyle {
    var ghost = false
    var small = false
    var fill = false
    var danger = false

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = ghost ? Color.black.opacity(0.28) : danger ? Theme.red : Theme.gold
        let fg: Color = ghost ? (danger ? Theme.bad : Theme.chalk) : (danger ? .white : Theme.buttonText)
        let stroke: Color = ghost ? (danger ? Theme.bad : Theme.chalk) : Color.black

        configuration.label
            .font(Theme.display(small ? 8.5 : 10.5))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .foregroundStyle(fg)
            .padding(.vertical, small ? 9 : 12)
            .padding(.horizontal, small ? 11 : 14)
            .frame(maxWidth: fill ? .infinity : nil, minHeight: small ? 36 : 44)
            .background(bg)
            .overlay(Rectangle().stroke(stroke, lineWidth: 2))
            .background(Color.black.offset(x: configuration.isPressed ? 1 : 3, y: configuration.isPressed ? 1 : 3))
            .offset(x: configuration.isPressed ? 2 : 0, y: configuration.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}

/// Selectable chip with a proper tap target (>= 34pt tall) and crisp retro border.
struct RetroChip: View {
    let title: String
    let selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.display(8))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(selected ? Theme.buttonText : Theme.chalk)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(minHeight: 34)
                .background(selected ? Theme.gold : Color.black.opacity(0.22))
                .overlay(Rectangle().stroke(selected ? Color.black : Theme.line, lineWidth: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Subtle horizontal divider inside retro cards.
struct RetroDivider: View {
    var body: some View {
        Rectangle().fill(Theme.line.opacity(0.6)).frame(height: 1)
    }
}

/// Callout banner for status notes and alerts.
struct RetroCallout: View {
    let text: String
    var border: Color = Theme.gold
    var body: some View {
        Text(text)
            .font(Theme.body(19))
            .foregroundStyle(Theme.chalk)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.black.opacity(0.32))
            .overlay(Rectangle().stroke(border, lineWidth: 1.5))
    }
}

/// Segmented retro progress bar (e.g. training camp levels, facilities).
struct RetroPips: View {
    let filled: Int
    let total: Int
    var color: Color = Theme.gold
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<total, id: \.self) { i in
                Rectangle()
                    .fill(i < filled ? color : Color.black.opacity(0.38))
                    .frame(height: 6)
                    .overlay(Rectangle().stroke(Theme.line.opacity(0.5), lineWidth: 0.5))
            }
        }
    }
}

/// `.card`: panel with a gold border and a hard black shadow.
struct RetroCard<Content: View>: View {
    var width: CGFloat = 520
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(18)
            .frame(maxWidth: width, alignment: .leading)
            .background(Theme.panel)
            .overlay(Rectangle().stroke(Theme.gold, lineWidth: 3))
            .background(Color.black.offset(x: 6, y: 6))
    }
}

#if os(iOS)
/// A name field in the retro skin. Return, the Done button beside it, or scrolling the screen puts the keyboard away.
struct RetroTextField: View {
    let placeholder: String
    @Binding var text: String
    var limit = 22
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Theme.dim.opacity(0.55)))
                .font(Theme.body(22)).foregroundStyle(Theme.chalk).tint(Theme.gold)
                .focused($focused)
                .submitLabel(.done)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .onSubmit { focused = false }
                .onChange(of: text) { _, v in if v.count > limit { text = String(v.prefix(limit)) } }
            if focused {
                Button("Done") { focused = false }.buttonStyle(RetroButtonStyle(small: true))
            }
        }
        .padding(10)
        .background(Color.black.opacity(0.38))
        .overlay(Rectangle().stroke(focused ? Theme.gold : Theme.line, lineWidth: focused ? 2 : 1))
    }
}
#endif

/// Lays chips or buttons out left to right and wraps onto new lines cleanly without clipping.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: rows.width, height: rows.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(bounds.width, subviews)
        for (i, p) in r.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: min(bounds.width, r.sizes[i].width), height: r.sizes[i].height))
        }
    }
    private func arrange(_ maxW: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], sizes: [CGSize], width: CGFloat, height: CGFloat) {
        var pts: [CGPoint] = [], sizes: [CGSize] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, w: CGFloat = 0
        for v in subviews {
            var s = v.sizeThatFits(ProposedViewSize(width: maxW, height: nil))
            if s.width > maxW { s.width = maxW }
            if x > 0 && x + s.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y))
            sizes.append(s)
            x += s.width + spacing; rowH = max(rowH, s.height); w = max(w, x - spacing)
        }
        return (pts, sizes, w, y + rowH)
    }
}
