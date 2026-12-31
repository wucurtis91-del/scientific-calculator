import CoreText
import SwiftUI

/// 排版树，一共 9 种节点。界面只画，不读式子。
indirect enum MathTree: Hashable {
    case row([MathTree]), frac(MathTree, MathTree), sup(MathTree, MathTree), sub(MathTree, MathTree)
    case root(Int, MathTree), paren(MathTree, String, String), txt(String, String), hole, newline
    /// 顶层遇到换行就分成几行
    var lines: [MathTree] {
        guard case .row(let xs) = self else { return [self] }
        return xs.split(omittingEmptySubsequences: true) { if case .newline = $0 { true } else { false } }.map { .row(Array($0)) }
    }
}

/// 一块排好的式子：宽、基线以上、基线以下、画法。单位是点，原点在基线左端，y 向上。
struct MathBox {
    var width: CGFloat = 0, up: CGFloat = 0, down: CGFloat = 0
    var draw: (CGContext, CGPoint) -> Void = { _, _ in }
    var height: CGFloat { up + down }
    static func gap(_ w: CGFloat) -> MathBox { MathBox(width: w) }
    static func row(_ xs: [MathBox]) -> MathBox {
        var x: CGFloat = 0, at: [CGFloat] = []
        for b in xs { at.append(x); x += b.width }
        return MathBox(width: x, up: xs.map(\.up).max() ?? 0, down: xs.map(\.down).max() ?? 0) { c, o in
            for (b, dx) in zip(xs, at) { b.draw(c, CGPoint(x: o.x + dx, y: o.y)) }
        }
    }
}

/// 分数线高 0.258 em、线粗 0.055 em，照数学字体的排版表定，再按印刷的 12 点式子调过。
struct MathTypesetter {
    static let face = Ink.math
    static let axis: CGFloat = 0.258, rule: CGFloat = 0.055
    /// 上下标缩到 0.72，再小也不小于 9 点
    static func small(_ s: CGFloat) -> CGFloat { max(s * 0.72, min(s, 9)) }
    static func rule(_ s: CGFloat) -> CGFloat { max(0.7, s * rule) }
    /// 分数线：上下两边落在整像素上，不然会糊成粗细不匀的一道。先换成屏幕的格子取整，再换回来
    static func line(_ c: CGContext, _ r: CGRect) {
        let d = c.convertToDeviceSpace(r), high = max(1, d.height.rounded(.down)); c.fill(c.convertToUserSpace(CGRect(x: d.minX, y: (d.midY - high / 2).rounded(), width: d.width, height: high)))
    }

    /// inline：夹在字里的式子，分数缩到 0.8，不把行距撑开；单独一行的不缩
    func box(_ n: MathTree, _ s: CGFloat, inline: Bool) -> MathBox {
        switch n {
        case .row(let xs): return .row(xs.map { box($0, s, inline: inline) })
        case .txt("∫", _): return integral(s, inline ? 1.2 : 1.6)
        case .txt(let t, let style): return text(t, style, s)
        case .paren(let a, let l, let r): return fence(box(a, s, inline: inline), l, r, s, stretch: Self.tall(a))
        case .frac(let a, let b):
            let k = inline ? max(s * 0.8, min(s, 9)) : s
            return fraction(box(a, k, inline: true), box(b, k, inline: true), s)
        case .sup(let a, let b): return raise(box(a, s, inline: inline), box(b, Self.small(s), inline: true), s)
        case .sub(let a, let b): return lower(box(a, s, inline: inline), box(b, Self.small(s), inline: true), s)
        case .root(let k, let a): return root(box(a, s, inline: inline), k, s)
        case .hole: return hole(s)
        case .newline: return MathBox()
        }
    }

    func text(_ t: String, _ style: String, _ s: CGFloat) -> MathBox {
        let bare = t.trimmingCharacters(in: .whitespaces)
        if bare.isEmpty { return .gap(s * 0.17) }
        switch style {
        case "v": return .row([.gap(t.hasPrefix(" ") ? s * 0.17 : 0), glyphs(bare.map(Self.letter).joined(), s)])
        case "o":
            if bare == "," { return .row([glyphs(",", s), .gap(s * 0.25)]) }
            if bare.contains(where: \.isLetter) { return .row([glyphs(bare, s, words: true), .gap(s * 0.12)]) }       // sin、ln 这些函数名
            guard t.hasPrefix(" ") else { return .row([glyphs(bare, s), .gap(s * 0.03)]) }       // 负号贴着后面的数
            let side = "=<>≤≥≠≈⇒~∈".contains(bare) ? 0.27 : bare == "×" ? 0.16 : 0.21
            let shown = ["≤": "⩽", "≥": "⩾", "~": "≈"][bare] ?? bare                              // 印刷体里斜的那种
            return .row([.gap(s * side), glyphs(shown, s), .gap(s * side)])
        default:                                                         // 一个词、一个单位。空格写在哪边就空哪边；两边都空的（or）空得宽，只空一边的（单位、逗号）空得窄
            let left = t.hasPrefix(" "), right = t.hasSuffix(" "), side = s * (left && right ? 0.5 : 0.25)
            return .row([.gap(left ? side : 0), glyphs(bare, s, words: true), .gap(right ? side : 0)])
        }
    }
    /// 字母用斜体，f、g、d 用正体；括号、数字、撇号不动
    static func letter(_ c: Character) -> String {
        guard let u = c.unicodeScalars.first?.value, c.unicodeScalars.count == 1, !"fgd".contains(c) else { return String(c) }
        switch u {
        case 0x68: return "\u{210E}"
        case 0x41...0x5A: return String(UnicodeScalar(0x1D434 + u - 0x41)!)
        case 0x61...0x7A: return String(UnicodeScalar(0x1D44E + u - 0x61)!)
        case 0x3B1...0x3C9: return String(UnicodeScalar(0x1D6FC + u - 0x3B1)!)
        default: return String(c)
        }
    }
    private static var fonts: [String: CTFont] = [:]
    private static func font(_ name: String, _ s: CGFloat) -> CTFont { _ = Ink.ready; let k = "\(name)\(s)"; if let f = fonts[k] { return f }; let f = CTFontCreateWithName(name as CFString, s, nil); fonts[k] = f; return f }
    /// words：一个词（or、cm、ln）用正体。式子字体里 x y h k l p q A C O 天生是斜的，拿来写词会一半斜一半正
    func glyphs(_ t: String, _ s: CGFloat, words: Bool = false) -> MathBox {
        let font = Self.font(words ? Ink.exam : Self.face, s)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [
            .init(kCTFontAttributeName as String): font, .init(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)), ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        return MathBox(width: w, up: max(0, ink.maxY), down: max(0, -ink.minY)) { c, o in c.setShouldSmoothFonts(false); c.textPosition = o; CTLineDraw(line, c) }
    }
    /// 积分号比字高，以分数线为中心
    func integral(_ s: CGFloat, _ k: CGFloat) -> MathBox {
        let g = glyphs("∫", s * k), d = (g.up - g.down) / 2 - s * Self.axis
        return .row([MathBox(width: g.width, up: g.up - d, down: g.down + d) { c, o in g.draw(c, CGPoint(x: o.x, y: o.y - d)) }, .gap(s * 0.06)])
    }
    /// 括号里有竖着的分数才拉高；只有指数的不拉
    static func tall(_ n: MathTree) -> Bool {
        switch n {
        case .frac: true
        case .row(let xs): xs.contains(where: tall)
        case .sup(let a, _), .sub(let a, _), .root(_, let a), .paren(let a, _, _): tall(a)
        default: false
        }
    }
    func fence(_ inner: MathBox, _ left: String, _ right: String, _ s: CGFloat, stretch: Bool) -> MathBox {
        let l = glyphs(left, s), r = glyphs(right, s), axis = s * Self.axis
        let need = max(inner.up - axis, inner.down + axis) + s * 0.06, have = max(l.up - axis, l.down + axis), k = stretch && need > have * 1.12 ? need / have : 1
        func tall(_ b: MathBox) -> MathBox {
            if k == 1 { return b }
            let wide = min(1.25, 1 + (k - 1) * 0.35)
            return MathBox(width: b.width * wide, up: axis + (b.up - axis) * k, down: (b.down + axis) * k - axis) { c, o in
                c.saveGState(); c.translateBy(x: o.x, y: o.y + axis); c.scaleBy(x: wide, y: k); c.translateBy(x: 0, y: -axis); b.draw(c, .zero); c.restoreGState()
            }
        }
        return .row([tall(l), inner, tall(r)])
    }
    func fraction(_ a: MathBox, _ b: MathBox, _ s: CGFloat) -> MathBox {
        let axis = s * Self.axis, rule = Self.rule(s), gap = s * 0.14, w = max(a.width, b.width) + s * 0.18
        let up = axis + rule / 2 + gap + a.down, low = axis - rule / 2 - gap - b.up
        return .row([.gap(s * 0.06), MathBox(width: w, up: up + a.up, down: b.down - low) { c, o in
            a.draw(c, CGPoint(x: o.x + (w - a.width) / 2, y: o.y + up)); b.draw(c, CGPoint(x: o.x + (w - b.width) / 2, y: o.y + low))
            Self.line(c, CGRect(x: o.x, y: o.y + axis - rule / 2, width: w, height: rule))
        }, .gap(s * 0.06)])
    }
    func raise(_ a: MathBox, _ b: MathBox, _ s: CGFloat) -> MathBox {
        let shift = max(s * 0.36, a.up - s * 0.3)
        return MathBox(width: a.width + b.width + s * 0.05, up: max(a.up, shift + b.up), down: max(a.down, b.down - shift)) { c, o in
            a.draw(c, o); b.draw(c, CGPoint(x: o.x + a.width + s * 0.03, y: o.y + shift))
        }
    }
    func lower(_ a: MathBox, _ b: MathBox, _ s: CGFloat) -> MathBox {
        let shift = s * 0.19
        return MathBox(width: a.width + b.width + s * 0.04, up: max(a.up, b.up - shift), down: max(a.down, b.down + shift)) { c, o in
            a.draw(c, o); b.draw(c, CGPoint(x: o.x + a.width + s * 0.01, y: o.y - shift))
        }
    }
    func root(_ a: MathBox, _ k: Int, _ s: CGFloat) -> MathBox {
        let rule = Self.rule(s), top = max(a.up, s * 0.62) + s * 0.13 + rule, low = max(a.down, s * 0.03) + s * 0.05, lead = s * 0.56
        let mark = k == 2 ? MathBox() : glyphs(String(k), s * 0.55)
        let hook: (CGContext, CGPoint) -> Void = { c, o in
            let h = top + low, x = o.x, y = o.y - low, p = CGMutablePath()
            p.move(to: CGPoint(x: x + s * 0.03, y: y + h * 0.42)); p.addLine(to: CGPoint(x: x + s * 0.15, y: y + h * 0.5)); p.addLine(to: CGPoint(x: x + s * 0.31, y: y + s * 0.02))
            p.addLine(to: CGPoint(x: x + lead - s * 0.04, y: y + h - rule / 2)); p.addLine(to: CGPoint(x: x + lead + a.width + s * 0.05, y: y + h - rule / 2))
            c.saveGState(); c.setLineWidth(rule); c.setLineJoin(.miter); c.addPath(p); c.strokePath()
            c.setLineWidth(rule * 2); c.move(to: CGPoint(x: x + s * 0.155, y: y + h * 0.48)); c.addLine(to: CGPoint(x: x + s * 0.3, y: y + s * 0.07)); c.strokePath(); c.restoreGState()
        }
        let set = CGPoint(x: s * 0.02, y: (top + low) * 0.62 - low), wide = lead + a.width + s * 0.08
        return MathBox(width: wide, up: top, down: low) { c, o in
            hook(c, o); a.draw(c, CGPoint(x: o.x + lead, y: o.y)); mark.draw(c, CGPoint(x: o.x + set.x, y: o.y + set.y))
        }
    }
    /// 还没打的那一格，画个小虚线框
    func hole(_ s: CGFloat) -> MathBox {
        let w = s * 0.46, h = s * 0.6
        return .row([.gap(s * 0.06), MathBox(width: w, up: h, down: 0) { c, o in
            c.saveGState(); c.setLineWidth(max(0.6, s * 0.04)); c.setLineDash(phase: 0, lengths: [s * 0.1, s * 0.08])
            c.stroke(CGRect(x: o.x + 0.5, y: o.y + 0.5, width: w - 1, height: h - 1)); c.restoreGState()
        }, .gap(s * 0.06)])
    }
}

/// 单独成行的式子，颜色跟外面走。旁白念什么由外面写 .accessibilityLabel
struct MathLine: View {
    let tree: MathTree
    var size: CGFloat = 20
    var body: some View {
        let rows = tree.lines.map { MathTypesetter().box($0, size, inline: false) }
        VStack(alignment: .leading, spacing: size * 0.45) { ForEach(rows.indices, id: \.self) { Drawn(box: rows[$0], id: tree) } }
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isStaticText)
    }
}
/// 一块排好的式子画出来，颜色跟着外面的字走。id 换了就重画一张
struct Drawn: View {
    let box: MathBox, id: AnyHashable
    var zoom: CGFloat = 1
    var body: some View {
        Rectangle().fill(.foreground).mask {
            Canvas { ctx, area in ctx.withCGContext { c in c.translateBy(x: 0, y: area.height); c.scaleBy(x: zoom, y: -zoom); c.textMatrix = .identity; box.draw(c, CGPoint(x: 1, y: box.down + 1)) } }.id(id).transition(.identity)
        }
        .frame(width: (box.width + 2) * zoom, height: (box.height + 2) * zoom)
    }
}
