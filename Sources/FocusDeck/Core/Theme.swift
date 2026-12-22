import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

enum Theme {
    static let bg = Color(hex: "#0B0C10")
    static let surface = Color(hex: "#15171E")
    static let stroke = Color.white.opacity(0.07)
    static let textDim = Color.white.opacity(0.55)
    static let radius: CGFloat = 20
    static let spring = Animation.spring(response: 0.4, dampingFraction: 0.82)
    static let accents = ["#7C9CFF", "#5EEAD4", "#F9A8D4", "#FBBF24", "#A78BFA", "#F87171"]
}

/// Layered, restrained glass card: translucent fill + hairline border + soft shadow.
struct Card: ViewModifier {
    var tint: Color = .clear
    func body(content: Content) -> some View {
        content
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(Theme.surface.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.14), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Theme.stroke))
            )
            .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
    }
}
extension View { func card(tint: Color = .clear) -> some View { modifier(Card(tint: tint)) } }

struct ProgressRing: View {
    var value: Double; var color: Color; var lineWidth: CGFloat = 8
    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle().trim(from: 0, to: value)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Theme.spring, value: value)
        }
    }
}
