import CoreGraphics

/// iPad 的窗口怎么分。把窗口当成一台计算器：屏和键各占一块，换模式时只换屏，键留在原处。
/// 只算数，不碰界面。窗口多大都从这里拿尺寸，转屏、分屏、拖窗口边都走同一套。
struct PadPlan: Equatable, Sendable {
    /// side 左屏右键，stack 上屏下键。phone 窗口窄得跟手机一样，直接用 iPhone 那一屏。
    enum Kind: Sendable { case side, stack, phone }
    let kind: Kind
    /// 都是安全区里的坐标。
    let screen: CGRect, deck: CGRect
    /// key 是键上的字放大几倍，text 是屏上的字放大几倍。
    let key: CGFloat, text: CGFloat

    init(_ size: CGSize) {
        let w = max(0,size.width), h = max(0,size.height)
        func within(_ x: CGFloat,_ low: CGFloat,_ high: CGFloat) -> CGFloat { min(max(x,low),high) }
        let edge = within(min(w,h)*0.022,12,22).rounded()
        if w >= 620, h >= 440, w >= h*0.95 {
            kind = .side
            let tall = h-edge*2
            let wide = within(w*0.44,300,min(tall*1.2,660)).rounded()
            deck = CGRect(x:w-edge-wide,y:edge,width:wide,height:tall)
            screen = CGRect(x:edge,y:edge,width:w-edge*3-wide,height:tall)
        } else if w >= 560, h >= 720 {
            kind = .stack
            let wide = min(w-edge*2,920)
            let tall = within(h*0.52,400,max(400,wide*0.86)).rounded()
            deck = CGRect(x:((w-wide)/2).rounded(),y:h-edge-tall,width:wide,height:tall)
            screen = CGRect(x:edge,y:edge,width:w-edge*2,height:h-edge*3-tall)
        } else {
            kind = .phone
            screen = CGRect(x:0,y:0,width:w,height:h); deck = .zero
            key = 1; text = 1
            return
        }
        key = within(min(deck.width,deck.height)/308,0.95,1.75)
        text = within(min(screen.width/400,screen.height/310),0.95,1.35)
    }
}
