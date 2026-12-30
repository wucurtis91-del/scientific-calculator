import Foundation

/// 每对单位独立使用同一条线性关系，两种方向共用，避免来回换算时分别舍入。
struct SciConversion: Sendable {
    let from: String, to: String, factor: Double, shift: Double
    init(_ from: String,_ to: String,_ factor: Double,_ shift: Double = 0) {
        self.from = from; self.to = to; self.factor = factor; self.shift = shift
    }
    var name: String { from+" ⇄ "+to }
    func apply(_ x: Double,_ reverse: Bool) -> Double { reverse ? x/factor+shift : (x-shift)*factor }
    static let groups: [(String,Range<Int>)] = [
        ("长度",0..<6), ("面积",6..<7), ("体积",7..<9), ("质量",9..<11),
        ("速度",11..<12), ("压强",12..<16), ("能量",16..<18), ("功率",18..<19), ("温度",19..<20)
    ]
    func label(_ reverse: Bool) -> String { reverse ? to+" → "+from : from+" → "+to }
    static let all: [Self] = [
        .init("in","cm",2.54),.init("ft","m",0.3048),.init("yd","m",0.9144),.init("mile","km",1.609344),
        .init("n mile","m",1852),.init("pc","km",3.085677581491367e13),.init("acre","m²",4046.8564224),
        .init("gal (US)","L",3.785411784),.init("gal (UK)","L",4.54609),.init("oz","g",28.349523125),
        .init("lb","kg",0.45359237),.init("km/h","m/s",1/3.6),.init("atm","Pa",101325),
        .init("mmHg","Pa",133.322387415),.init("kgf/cm²","Pa",98066.5),.init("lbf/in²","kPa",6.894757293168),
        .init("kgf·m","J",9.80665),.init("cal₁₅","J",4.1858),.init("hp","kW",0.745699871582),
        .init("°F","°C",5/9,32),.init("K","°C",1,273.15),.init("eV","J",1.602176634e-19)
    ]
}

/// 第一代和第二代分别采用 CODATA 2018、2022 推荐值。
/// https://physics.nist.gov/cuu/Constants/ArchiveASCII/allascii_2018.txt
/// https://physics.nist.gov/cuu/Constants/Table/allascii.txt
struct SciConstant: Sendable {
    let symbol: String, name: String, value: Double, unit: String
    let updated: Double?
    init(_ s: String,_ name: String,_ x: Double,_ u: String,_ changed: Double? = nil) {
        symbol=s; self.name=name; value=x; unit=u; updated=changed
    }
    func value(second: Bool) -> Double { second ? updated ?? value : value }
    static let groups: [(String,[Self])] = [
        ("通用",[
            .init("h","普朗克常数",6.62607015e-34,"J·s"),.init("ℏ","约化普朗克常数",6.62607015e-34/(2 * .pi),"J·s"),
            .init("c","真空光速",299792458,"m/s"),
            .init("ε₀","真空介电常数",8.8541878128e-12,"F/m",8.8541878188e-12),.init("μ₀","真空磁导率",1.25663706212e-6,"H/m",1.25663706127e-6),
            .init("Z₀","真空阻抗",376.730313668,"Ω",376.730313412),.init("G","万有引力常数",6.67430e-11,"m³/(kg·s²)"),
            .init("lₚ","普朗克长度",1.616255e-35,"m"),.init("tₚ","普朗克时间",5.391247e-44,"s")
        ]),
        ("电磁学",[
            .init("μɴ","核磁子",5.0507837461e-27,"J/T",5.0507837393e-27),.init("μʙ","玻尔磁子",9.2740100783e-24,"J/T",9.2740100657e-24),
            .init("e","元电荷",1.602176634e-19,"C"),.init("Φ₀","磁通量子",2.06783384846193e-15,"Wb"),
            .init("G₀","电导量子",7.74809172986365e-5,"S"),.init("Kⱼ","约瑟夫森常数",4.83597848416984e14,"Hz/V"),
            .init("Rᴋ","冯·克利青常数",25812.8074593045,"Ω")
        ]),
        ("原子与核物理",[
            .init("mₚ","质子质量",1.67262192369e-27,"kg",1.67262192595e-27),.init("mₙ","中子质量",1.67492749804e-27,"kg",1.67492750056e-27),
            .init("mₑ","电子质量",9.1093837015e-31,"kg",9.1093837139e-31),.init("mμ","μ 子质量",1.883531627e-28,"kg"),
            .init("a₀","玻尔半径",5.29177210903e-11,"m",5.29177210544e-11),.init("α","精细结构常数",7.2973525693e-3,"",7.2973525643e-3),
            .init("rₑ","经典电子半径",2.8179403262e-15,"m",2.8179403205e-15),.init("λᴄ","电子康普顿波长",2.42631023867e-12,"m",2.42631023538e-12),
            .init("γₚ","质子旋磁比",2.6752218744e8,"rad/(s·T)",2.6752218708e8),.init("λᴄₚ","质子康普顿波长",1.32140985539e-15,"m",1.32140985360e-15),
            .init("λᴄₙ","中子康普顿波长",1.31959090581e-15,"m",1.31959090382e-15),.init("R∞","里德伯常数",10973731.568160,"m⁻¹",10973731.568157),
            .init("μₚ","质子磁矩",1.41060679736e-26,"J/T",1.41060679545e-26),.init("μₑ","电子磁矩",-9.2847647043e-24,"J/T",-9.2847646917e-24),
            .init("μₙ","中子磁矩",-9.6623651e-27,"J/T",-9.6623653e-27),.init("μμ","μ 子磁矩",-4.49044830e-26,"J/T"),
            .init("mτ","τ 子质量",3.16754e-27,"kg")
        ]),
        ("物理化学",[
            .init("mᵤ","原子质量常数",1.66053906660e-27,"kg",1.66053906892e-27),.init("F","法拉第常数",96485.33212331,"C/mol"),
            .init("Nᴀ","阿伏伽德罗常数",6.02214076e23,"mol⁻¹"),.init("k","玻尔兹曼常数",1.380649e-23,"J/K"),
            .init("Vₘ","0 °C、1 atm 摩尔体积",0.022413969545,"m³/mol"),.init("R","摩尔气体常数",8.31446261815324,"J/(mol·K)"),
            .init("c₁","第一辐射常数",3.74177185219275e-16,"W·m²"),.init("c₂","第二辐射常数",0.01438776877504,"m·K"),
            .init("σ","斯特藩–玻尔兹曼常数",5.67037441918443e-8,"W/(m²·K⁴)")
        ]),
        ("约定值",[
            .init("gₙ","标准重力加速度",9.80665,"m/s²"),.init("atm","标准大气压",101325,"Pa"),
            .init("Rᴋ₋₉₀","约定冯·克利青常数",25812.807,"Ω"),.init("Kⱼ₋₉₀","约定约瑟夫森常数",483597.9e9,"Hz/V")
        ]),
        ("其他",[
            .init("t","摄氏零点",273.15,"K")
        ])
    ]
    static var all: [Self] { groups.flatMap(\.1) }
}
