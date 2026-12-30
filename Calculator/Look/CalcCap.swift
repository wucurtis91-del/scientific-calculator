import SwiftUI

struct CalcCap: ButtonStyle {
    let key: CalcKey, u: CGFloat
    func makeBody(configuration c: Configuration) -> some View { Face(key: key, u: u, c: c) }
    private struct Face: View {
        let key: CalcKey, u: CGFloat, c: Configuration
        @State private var over = false
        @Environment(\.colorSchemeContrast) private var contrast
        @Environment(\.accessibilityReduceMotion) private var still
        /// 数字那几颗亮一点，别的都是一抹淡墨，只有等号是蓝的
        private var number: Bool { switch key { case .digit, .dot, .minus: true; default: false } }
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 11 * u, style: .continuous), blue = key == .equals
            c.label.foregroundStyle(blue ? Color.white : Ink.black).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    ZStack {
                        if blue { shape.fill(Ink.tint) } else if number { shape.fill(Ink.chipOn).shadow(color: .black.opacity(0.13), radius: 1.2, y: 0.8) } else { shape.fill(Ink.chip) }
                        shape.fill((blue ? Color.white : Ink.black).opacity(c.isPressed ? 0.16 : over ? 0.05 : 0))
                        if contrast == .increased { shape.strokeBorder(Ink.hair, lineWidth: 1) }
                    }.padding(2.5 * u)
                }
                .scaleEffect(c.isPressed && !still ? 0.94 : 1).animation(c.isPressed ? nil : Moves.fade(0.16), value: c.isPressed)
                .contentShape(.rect).onHover { over = $0 }
        }
    }
}
