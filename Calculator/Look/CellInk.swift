import SwiftUI

/// 格子里的字摆成式子：分数上下叠，次方在右上角。读过、排过的先留着：写一格的时候，别的格子不用重来
@MainActor enum CellInk {
    nonisolated static let space = "cell"
    private struct Key: Hashable { let text: String, tongue: CalcTongue }
    private struct Size: Hashable { let row: CalcRow, size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat, linear: Bool, small: Bool }
    private static var kept = [Key:CalcRow](), inks = [Size:CalcInk]()
    static func row(_ raw: String,_ tongue: CalcTongue,_ angle: CalcAngle) -> CalcRow {
        let key = Key(text:raw,tongue:tongue)
        if let old = kept[key] { return old }
        if kept.count > 300 { kept = [:] }
        let row = CalcRow.reading(raw,tongue,angle:angle)
        kept[key] = row
        return row
    }
    static func fits(_ r: CalcRow,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat) -> Bool { ink(r,size,room:room,most:most,least:least,keep:true).box.width+2 <= room+1 }
    /// 算出来的数。放不下就少写几位、改写成几乘十的几次方，不把后半截切掉：切了次方，大小就看错了。
    /// 前三位和次方总要看得见：写不下 ×10ⁿ 的写成一行 E，还放不下就把字再缩小一点。least：最小缩到几成
    static func value(_ v: CalcValue,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat) -> (row: CalcRow,text: String,least: CGFloat) {
        let full = row(v.plain,.plain,.radian)
        if !v.d.isFinite || fits(full,size,room:room,most:most,least:least) { return (full,v.plain,least) }
        for n in stride(from:9,through:3,by:-1) { let t = v.brief(n), r = row(t,.plain,.radian); if fits(r,size,room:room,most:most,least:least) { return (r,t,least) } }
        for (n,least) in [(3,least),(3,0.45),(2,0.4)] { let t = v.brief(n), r = flat(t); if fits(r,size,room:room,most:most,least:least) { return (r,t,least) } }
        return (flat(v.brief(1)),v.brief(1),0.4)
    }
    /// 1.23E−5：次方不缩小、不抬高，窄格子里比 ×10⁻⁵ 省地方
    private static func flat(_ text: String) -> CalcRow {
        let parts = text.split(separator:"E"); guard parts.count == 2 else { return row(text,.plain,.radian) }
        return row(String(parts[0]),.plain,.radian)+[.sign(.word(parts[1].hasPrefix("-") ? "E−" : "E"))]+row(String(parts[1].drop { $0 == "-" }),.plain,.radian)
    }
    static func ink(_ row: CalcRow,_ size: CGFloat, room: CGFloat, most: CGFloat, least: CGFloat, keep: Bool) -> CalcInk {
        let io = CalcDesk.now.prefs, key = Size(row:row,size:size,room:room,most:most,least:least,linear:io.io.linear,small:io.small)
        if keep, let old = inks[key] { return old }
        if inks.count > 300 { inks = [:] }
        let ink = InkFit.ink(row,size,room:room,most:most,least:least)
        if keep { inks[key] = ink }
        return ink
    }
}

extension CalcValue {
    /// 只写 n 位。舍过的把末尾的 0 留着，1.00 看得出是约的；本来就这么长的不添 0。太大太小的写成几乘十的几次方
    func brief(_ n: Int) -> String {
        let (digits,e) = significant(n), whole = significant(10).0, exact = whole.hasPrefix(digits) && whole.dropFirst(n).allSatisfy { $0 == "0" }
        func tidy(_ s: String) -> String { exact && s.contains(".") ? String(s.reversed().drop { $0 == "0" }.drop { $0 == "." }.reversed()) : s }
        let head = String(digits.prefix(1)), rest = String(digits.dropFirst()), body: String
        if e >= n || e < -3 { body = tidy(rest.isEmpty ? head : head+"."+rest)+"E"+String(e) }
        else if e < 0 { body = tidy("0."+String(repeating:"0",count:-e-1)+digits) }
        else { body = tidy(e+1 == n ? digits : digits.prefix(e+1)+"."+digits.dropFirst(e+1)) }
        return (d < 0 ? "-" : "")+body
    }
}
