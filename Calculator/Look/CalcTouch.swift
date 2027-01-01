import SwiftUI

/// 点哪里，光标就去哪里；按住再滑，光标跟着走，手指挡着字，另有一块放大镜；iPad 上笔尖靠近还没碰到屏幕，先有一个浅色的光标跟着。
/// 普通计算的算式、算过的旧式子、填写页的每一格和正在写的那一行，用的都是这一份。

extension CalcInk {
    /// p 是这块地方里的一点，corner 是式子左上角在这块地方的哪里
    func stop(under p: CGPoint, corner: CGPoint) -> Stop? { closest(inside(p, corner)) }
    /// 按住拖着走的时候用这个，手指偏高偏低一点不要紧
    func stop(along p: CGPoint, corner: CGPoint) -> Stop? { along(inside(p, corner)) }
    private func inside(_ p: CGPoint, _ corner: CGPoint) -> CGPoint { CGPoint(x: p.x - corner.x - 1, y: box.up + 1 - (p.y - corner.y)) }
    /// 光标在这块地方里占哪一条
    func caret(_ s: Stop, corner: CGPoint = .zero) -> CGRect { CGRect(x: corner.x + s.at.x + 0.1, y: corner.y + box.up + 1 - s.at.y - s.s * 0.76, width: 1.8, height: s.s * 0.98) }
}
/// 还没定下来的光标
struct InkAim {
    var ghost: CalcInk.Stop?                                             // 笔悬着，还没碰到
    var held: CalcInk.Stop?                                              // 按住拖着，松手才算数
    var push: CGFloat?                                                   // 放不下的长式子，拖着的时候往左挪了多少
}

/// 一行式子，连光标和笔的虚影
struct InkCaret: View {
    let ink: CalcInk, row: CalcRow, spot: CalcSpot?, aim: InkAim, calm: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let here = aim.held?.spot ?? spot, stop = here.flatMap { s in ink.stops.first { $0.spot == s } }
        let shade = aim.ghost.flatMap { g in g.spot == here ? nil : ink.stops.first { $0.spot == g.spot } }       // 就在光标那儿，不用再画一个
        ZStack(alignment: .topLeading) {
            Drawn(box: ink.box, id: row)
            if let shade { caret(shade, faint: true).transition(.opacity) }
            if let stop { caret(stop, faint: false) }
        }
        .animation(still || calm ? nil : Moves.fade(0.12), value: shade == nil)
    }
    /// 换到另一层（分子到分母）直接到，不从半空飞过去
    private func caret(_ s: CalcInk.Stop, faint: Bool) -> some View {
        let r = ink.caret(s)
        return Caret(high: r.height, faint: faint)
            .offset(x: r.minX, y: r.minY)
            .animation(still || calm ? nil : Moves.fade(0.09), value: s.at.x)
            .id(s.spot.path)
    }
}
/// 光标。不闪
struct Caret: View {
    let high: CGFloat
    var faint = false
    var body: some View {
        Capsule().fill(Ink.pen).opacity(faint ? 0.5 : 1).frame(width: 1.8, height: high).allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension InkTouch.Pan {
    /// 算过的旧式子平时从头露起，只有拖着的时候才往左挪，松手就回去
    init(old ink: CalcInk, room: CGFloat, _ aim: InkAim) { let over = max(0, ink.box.width + 2 - room); self.init(room: room, over: over, push: min(over, max(0, aim.push ?? 0))) }
}

/// 这块地方点得着、按住能拖，手指的位置换成式子里的一处交出去。没有式子可定位（长数据列、只显示数值的格子）就交 nil
struct InkTouch: ViewModifier {
    /// 露着多宽、放不下的有多长、现在往左挪了多少
    struct Pan {
        let room: CGFloat, over: CGFloat, push: CGFloat
        /// 手指想挪到 p，真能挪到哪。窗口拉宽了，原来藏着的可能全露出来了
        func held(_ p: CGFloat?) -> CGFloat { min(over, max(0, p ?? push)) }
    }
    let ink: CalcInk?, corner: CGPoint
    /// 是哪一格、写着什么。按着的时候它变了（外接键盘又敲了字、按 Tab 去了别的格子），这一回就不算了：不然光标会落到另一格、另一个式子里去
    var what: AnyHashable = 0
    /// 光标这会儿就在这块地方。算完了的那一行、没选中的格子都没有
    var live = false
    @Binding var aim: InkAim
    /// 往下多接一截：手指常常点在字的下面一点
    var below: CGFloat = 0
    var pan: Pan?
    /// 按住没滑就松手，在光标那儿弹出来的几样
    var menu: () -> [CalcPop.Row] = { [] }
    let place: (CalcSpot?) -> Void
    /// 按住松手，要不要先把光标放下去。正写着的才放。别的有单子就只弹单子，不动它：算完的一行放下去就成了接着改旧式子，粘贴会插到它中间；
    /// 格子放下去就选中了它，正在写的那一格跟着收尾，露着的数也变回公式，存的就不是看见的那个了
    static func lands(_ stop: CalcInk.Stop?, live: Bool, _ rows: [CalcPop.Row]) -> Bool { stop != nil && live || rows.isEmpty }
    #if os(iOS)
    @State private var hold = InkHold()
    #endif
    func body(content: Content) -> some View {
        #if os(iOS)
        let _ = hold.touch = .init(ink: ink, corner: corner, aim: $aim, live: live, pan: pan, menu: menu, place: place)      // 拖到一半式子挪了地方，手里的也要是新的
        #endif
        content.contentShape(Reach(below: below))
            .onTapGesture(coordinateSpace: .local) { p in aim.ghost = nil; place(ink?.stop(under: p, corner: corner)?.spot) }
            .modifier(PencilNear { p in
                let next = p.flatMap { ink?.stop(under: $0, corner: corner) }
                if next?.spot != aim.ghost?.spot { aim.ghost = next }        // 笔一秒报上百次位置，换了一处才重画
            })
            #if os(iOS)
            .gesture(InkHold.Press(hold: hold, long: ink == nil)).gesture(InkHold.Click(hold: hold))
            .onChange(of: what) { hold.forget() }
            .onDisappear { hold.forget() }
            .sensoryFeedback(trigger: aim.held?.spot) { old, new in
                !CalcDesk.now.prefs.haptic || new == nil ? nil : old == nil ? .impact(weight: .light, intensity: 0.7) : .selection
            }
            #endif
    }
    private struct Reach: Shape {
        let below: CGFloat
        func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + below)) }
    }
}

#if os(iOS)
/// 按住再滑。拖着的时候只挪画面上的光标，松手才真的放下去：旧式子松手才拿下来，格子松手才选中。
/// 按住以前就滑的是翻页，归滚动；按住以后滑动就归光标，纸不跟着动
@MainActor final class InkHold: NSObject, UIGestureRecognizerDelegate {
    /// 按着的是什么。不能直接拿着 InkTouch：它也拿着我，两边都不放手就一直占着内存
    fileprivate struct Grip { let ink: CalcInk?, corner: CGPoint; @Binding var aim: InkAim; let live: Bool, pan: InkTouch.Pan?, menu: () -> [CalcPop.Row], place: (CalcSpot?) -> Void }
    fileprivate var touch: Grip?
    private var finger = CGPoint.zero, start = CGPoint.zero, turned = CGPoint.zero      // turned：上一次换地方时手指在哪
    private var shift = CGSize.zero, wide = CGSize.zero                  // 这块地方的左上角在放大镜那一层的哪里、在窗口的哪里
    private var first: CalcSpot?                                         // 刚按住时光标在哪
    private var since = Date.now                                         // 从什么时候起算按住
    private var bare = false, slid = false, done = false                 // bare：是手指，不是笔也不是指针；done：单子已经弹了，或者这一回不算了，后面不管了
    private var glass: UITextLoupeSession?
    private var low = false                                              // 上头放不下系统的放大镜，用自己画的
    private var walk: Task<Void, Never>?

    struct Press: UIGestureRecognizerRepresentable {
        let hold: InkHold, long: Bool                                    // long：没有光标可拖的，按久一点才弹单子
        func makeCoordinator(converter: CoordinateSpaceConverter) -> InkHold { hold }
        func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
            let g = UILongPressGestureRecognizer()
            g.delegate = context.coordinator
            return g
        }
        func updateUIGestureRecognizer(_ g: UILongPressGestureRecognizer, context: Context) {
            g.minimumPressDuration = long ? 0.5 : 0.3
        }
        func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
            context.coordinator.heard(g, at: context.converter.localLocation, global: context.converter.location(in: .global))
        }
    }
    /// 鼠标、触控板的右键：光标到那儿，单子直接弹出来
    struct Click: UIGestureRecognizerRepresentable {
        let hold: InkHold
        func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
            let g = UITapGestureRecognizer()
            g.buttonMaskRequired = .secondary; g.allowedTouchTypes = [UITouch.TouchType.indirectPointer.rawValue as NSNumber]
            return g
        }
        func handleUIGestureRecognizerAction(_ g: UITapGestureRecognizer, context: Context) {
            guard g.state == .ended, hold.touch?.menu().isEmpty == false else { return }      // 没有单子可弹的什么也不做：旧式子不能一右键就把正写着的换掉
            hold.finger = context.converter.localLocation
            hold.settle(offer: true, global: context.converter.location(in: .global))
        }
    }
    /// 拖着的时候又碰上来一根手指，不理它
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive t: UITouch) -> Bool {
        guard g.numberOfTouches == 0 else { return false }
        bare = t.type == .direct
        return true
    }
    /// 按着右键不放的不算按住
    func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { !g.buttonMask.contains(.secondary) }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { other is UIHoverGestureRecognizer }

    private func heard(_ g: UILongPressGestureRecognizer, at p: CGPoint, global: CGPoint) {
        guard let view = g.view else { return }
        let inView = g.location(in: view)
        shift = CGSize(width: inView.x - p.x, height: inView.y - p.y); wide = CGSize(width: global.x - p.x, height: global.y - p.y)
        switch g.state {
        case .began:
            finger = p; start = p; since = .now; slid = false; done = false; low = false; first = nil
            guard let t = touch, let ink = t.ink else {                  // 没有光标可拖：有单子马上弹；没有的跟点一下一样，松手才算，滑开了、给打断了都不算
                if touch?.menu().isEmpty == false { done = true; settle(offer: true, global: global) }
                return
            }
            t.aim = InkAim(ghost: nil, held: aimed(), push: t.pan?.push)
            turned = p; first = t.aim.held?.spot
            if bare, let (_, r) = spot() {
                // 看整条式子最高的那一处，不看光标这会儿在哪：从分母拖到分子，半路上不用换一块
                low = (ink.stops.map { ink.caret($0, corner: corner(t)).minY }.min() ?? r.minY) + wide.height < InkLens.need
                if !low { glass = UITextLoupeSession.begin(at: inView, fromSelectionWidgetView: nil, in: view) }
            }
            look()
        case .changed where !done:
            finger = p; turn(); slide(); look(); if slid { stroll() }
        case .ended where !done:
            finger = p; turn(); slide()                                  // 抬手前最后那一下也可能挪了
            if touch?.ink == nil { if !slid { settle(offer: false, global: global) } } else { settle(offer: !slid && since.timeIntervalSinceNow < -0.2, global: global) }     // 点得慢了一点不算要单子
        case .cancelled, .failed: drop()
        default: break
        }
    }
    /// 光标放下去。offer：没滑过，在光标那儿弹出能做的几样
    private func settle(offer: Bool, global: CGPoint) {
        guard let t = touch else { return }
        let stop = t.aim.held ?? aimed(), rows = offer ? t.menu() : []
        let spot = stop.flatMap { s in t.ink?.caret(s, corner: corner(t)) } ?? CGRect(origin: finger, size: .zero)
        if InkTouch.lands(stop, live: t.live, rows) { t.place(stop?.spot) }
        drop()
        CalcPop.now.grow(from: spot.offsetBy(dx: global.x - finger.x, dy: global.y - finger.y), rows)
    }
    /// 滑动了没有。格子里的字小，挪一个字也就五六点
    private func slide() {
        let far = hypot(finger.x - start.x, finger.y - start.y)
        if far > 8 || far > 4 && touch?.aim.held?.spot != first { slid = true }
    }
    /// 手底下的东西换了、不见了：光标放回原处，再松手也不算
    func forget() { done = true; drop() }
    func drop() {
        walk?.cancel(); walk = nil; glass?.invalidate(); glass = nil
        if low { low = false; InkLens.now.hide() }
        if let t = touch, t.aim.held != nil || t.aim.push != nil { t.aim = InkAim() }
    }
    /// 式子左上角这会儿在哪。刚往旁边挪了一点、画面还没跟上的，也算进去
    private func corner(_ t: Grip) -> CGPoint { CGPoint(x: t.corner.x + (t.pan.map { $0.push - $0.held(t.aim.push) } ?? 0), y: t.corner.y) }
    private func aimed() -> CalcInk.Stop? {
        guard let t = touch else { return nil }
        var p = finger
        if let pan = t.pan, pan.over > 0 {                               // 还藏着字的那一头是淡的，光标不停在淡掉的那一截里
            let left = t.corner.x + pan.push, push = pan.held(t.aim.push), soft = min(22, pan.room * 0.1)
            if push > 1 { p.x = max(p.x, left + soft) }
            if pan.over - push > 1 { p.x = min(p.x, left + pan.room - soft) }
        }
        return t.ink?.stop(along: p, corner: corner(t))
    }
    /// 停在两处正中间的手指会抖，挪开一点点才算换了地方
    private func turn() {
        guard let t = touch, let next = aimed(), next.spot != t.aim.held?.spot else { return }
        if hypot(finger.x - turned.x, finger.y - turned.y) < 2, t.aim.held != nil, walk == nil { return }
        turned = finger; t.aim.held = next
    }
    /// 放大镜对着光标，不对着手指：手指滑到空白处，镜里照样看得见光标落在哪两个字中间
    private func look() {
        guard let ink = touch?.ink, let (stop, r) = spot() else { return }
        glass?.move(to: CGPoint(x: finger.x + shift.width, y: finger.y + shift.height), withCaretRect: r.offsetBy(dx: shift.width, dy: shift.height), trackingCaret: true)
        if low { InkLens.now.show(.init(ink: ink, stop: stop, spot: r.offsetBy(dx: wide.width, dy: wide.height))) }
    }
    /// 拖着的光标，在这块地方的哪里
    private func spot() -> (CalcInk.Stop, CGRect)? {
        guard let t = touch, let ink = t.ink, let held = t.aim.held?.spot, let stop = ink.stops.first(where: { $0.spot == held }) else { return nil }
        return (stop, ink.caret(stop, corner: corner(t)))
    }
    /// 长式子拖到边上，藏着的那一头慢慢挪出来，越靠边越快。手指停着不动也接着挪
    private var pull: CGFloat {
        guard let t = touch, t.ink != nil, let pan = t.pan, pan.over > 0 else { return 0 }
        let x = finger.x - t.corner.x - pan.push, edge = min(pan.room * 0.14, 44), push = pan.held(t.aim.push)
        if x < edge, push > 0 { return max(-1, (x - edge) / edge) }
        if x > pan.room - edge, push < pan.over { return min(1, (x - pan.room + edge) / edge) }
        return 0
    }
    private func stroll() {
        guard walk == nil, pull != 0 else { return }
        walk = Task { [weak self] in
            while let self, !Task.isCancelled, let t = touch, let pan = t.pan, pull != 0 {
                t.aim.push = pan.held(pan.held(t.aim.push) + pull * 5); turn(); look()
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { self?.walk = nil }
        }
    }
}
#endif

/// 笔尖悬在哪儿，离开了是 nil。只认 Apple Pencil：触控板的指针自己就看得见，手指没有悬停。
/// 不支持悬停的 iPad 和笔收不到这个，点一下照样定位
struct PencilNear: ViewModifier {
    let move: (CGPoint?) -> Void
    init(_ move: @escaping (CGPoint?) -> Void) { self.move = move }
    func body(content: Content) -> some View {
        #if os(iOS)
        content.gesture(Near(move: move))
        #else
        content
        #endif
    }
    #if os(iOS)
    private struct Near: UIGestureRecognizerRepresentable {
        let move: (CGPoint?) -> Void
        func makeUIGestureRecognizer(context: Context) -> UIHoverGestureRecognizer {
            let g = UIHoverGestureRecognizer()
            g.cancelsTouchesInView = false
            return g
        }
        func handleUIGestureRecognizerAction(_ g: UIHoverGestureRecognizer, context: Context) {
            switch g.state {
            // 笔悬着的时候报得出倾角和离屏幕多远，鼠标和触控板的这两个数一直是 0
            case .began, .changed: move(g.altitudeAngle > 0 || g.zOffset > 0 ? context.converter.localLocation : nil)
            default: move(nil)
            }
        }
    }
    #endif
}
