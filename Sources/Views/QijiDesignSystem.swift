import SwiftUI

enum QijiDesign {
    static let canvas = Color(red: 0.93, green: 0.93, blue: 0.93)
    static let surface = Color.white
    static let ink = Color(red: 0.12, green: 0.14, blue: 0.19)
    static let secondaryInk = Color(red: 0.43, green: 0.46, blue: 0.52)
    static let blue = Color(red: 0.16, green: 0.30, blue: 0.73)
    static let sky = Color(red: 0.22, green: 0.71, blue: 0.96)
    static let orange = Color(red: 0.85, green: 0.60, blue: 0.27)
    static let coral = Color(red: 0.95, green: 0.28, blue: 0.19)
    static let violet = Color(red: 0.29, green: 0.27, blue: 0.42)
    static let cardRadius: CGFloat = 22

    static func spring(_ response: Double = 0.34, _ damping: Double = 0.78) -> Animation {
        .spring(response: response, dampingFraction: damping)
    }
}

struct QijiPressStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(QijiDesign.spring(0.26, 0.80), value: configuration.isPressed)
    }
}

struct QijiCardModifier: ViewModifier {
    var radius: CGFloat = QijiDesign.cardRadius

    func body(content: Content) -> some View {
        content
            .background(QijiDesign.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Color.black.opacity(0.035), lineWidth: 1)
            }
            .shadow(color: QijiDesign.ink.opacity(0.055), radius: 18, x: 0, y: 7)
    }
}

extension View {
    func qijiCard(radius: CGFloat = QijiDesign.cardRadius) -> some View {
        modifier(QijiCardModifier(radius: radius))
    }
}
