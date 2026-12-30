/* 独立检查双语计算器。扫描静态文案，再用真实选项、键盘和算例生成动态标签。 */
'use strict';
const fs = require('fs'), os = require('os'), path = require('path');
const {swift, run} = require('./build.js');
const temp = fs.mkdtempSync(path.join(os.tmpdir(),'calculator-language-'));
const core = swift('Core'), ui = ['Desk','Look','Board','Phone','Pad','App'].flatMap(d => swift(d));
const labels = new Set();
for (const file of [...core,...ui]) {
  if (path.basename(file) === 'CWLanguage.swift') continue;
  for (const row of fs.readFileSync(file,'utf8').split('\n')) {
    for (const match of row.split('//')[0].matchAll(/"([^"\\\n]*)"/g)) {
      if (/[\u4e00-\u9fff]/.test(match[1])) labels.add(match[1]);
    }
  }
}

const checks = String.raw`import Foundation
var failures = [String](), examined = Set<String>()
func verify(_ text: String) {
    let result = CWLanguage.english(text)
    guard text.unicodeScalars.contains(where:{ (0x4e00...0x9fff).contains($0.value) }) else {
        if result != text { failures.append("非中文内容被改写 \(text) → \(result)") }
        return
    }
    guard examined.insert(text).inserted else { return }
    if result.isEmpty || result.unicodeScalars.contains(where:{ (0x4e00...0x9fff).contains($0.value) }) {
        failures.append("未翻译 \(text) → \(result)")
    } else if CWLanguage.english(result) != result { failures.append("重复翻译 \(text)") }
}
func exact(_ s: String,_ expected: String) {
    let result = CWLanguage.english(s)
    if result != expected { failures.append("预期 \(expected)，得到 \(result)") }
}

for label in try JSONDecoder().decode([String].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1]))) {
    verify(label)
}
for second in [true,false] {
    var prefs = CWPreferences(), calc = Calculator()
    prefs.second = second
    calc.cw = true
    calc.setVerification(true)
    calc.manual = true
    let panel = SciPanel(), layout = CWLayout(options:prefs)
    for flat in [true,false] {
        for key in layout.rows(flat:flat).flatMap({ $0 }) {
            for shifted in [true,false] {
                let label = key.label(shifted)
                verify(label.text); verify(label.name)
            }
        }
    }
    var queue: [SciPage] = [.home,.catalog,.settings,.display,.format,.constants,.cw(.list),.cw(.functions)]
    var seen = Set<SciPage>()
    while let page = queue.popLast() {
        guard seen.insert(page).inserted else { continue }
        if case .cw(let menu) = page { verify(menu.title) }
        if case .group(let menu) = page { verify(menu.rawValue) }
        for option in panel.options(page,calc:calc,prefs:prefs) {
            verify(option.name); verify(option.detail)
            if case .page(let next) = option.action { queue.append(next) }
        }
    }
}
func inspect(_ input: SciForm) {
    var form = input
    form.fillExample()
    verify(form.layout.hint)
    for c in form.layout.choices { verify(c.name); c.items.forEach(verify) }
    form.layout.fields.forEach { verify($0.name) }
    if let report = try? form.run(in:.init()) {
        report.header.forEach(verify); verify(report.note)
        for row in report.rows { row.forEach { verify($0.text) } }
    }
}
for tool in SciTool.allCases {
    let form = SciForm(tool)
    verify(tool.rawValue)
    verify(tool.rawValue+"结果")
    verify(tool.rawValue+"设置")
    inspect(form)
    for (i,c) in form.layout.choices.enumerated() {
        for n in c.items.indices {
            var draft = form
            draft.choose(i,n)
            inspect(draft)
        }
    }
}
for s in [
    "GCD 的参数个数不对。","最多列 30 行，请增大步长。","当前列表最多可填 45 行。","Ans 是复数。请切换到复数模式，或先存入实数。","z 是复数。请切换到复数模式，或先存入实数。","剩余 1078 字节","E45  单格最多输入 49 字节。","第 5 行没有可排序的值。",
    "请填写 均值 λ。","最低点  (2, 1)","局部最高点  (−1, 2)\n局部最低点  (1, −2)","请检查「?」前后的写法。",
    "f 只接受一个参数。","atan 需要实数参数。","复数模式不支持 abc。","ln 后面请加括号。",
    "检查 16 进制的数位，最多 32 位。","x 初值","3 维","2 维  ·  3 维","A 行","B 列","A 维",
    "无法识别 MatX。请检查变量名或函数括号。","还没有 VctAns。","请先填完 MatB 的第 2 行第 3 列。",
    "还没填 次数 n。","次数 要填 1 到 250 的整数。","从 1.5 出发找到的一组解。换初值可找其他根。",
    "x = 1/3 处的数值导数","从 0 到 π 的定积分","请先定义 g(x)。","A1 循环引用了自己。","D35 的内容过长。",
    "请检查第 5 行的 f(x)。","不认识「@」。","计算器里没有「@」。","gcd 需要 2 个参数。",
    "f 还有参数没填。","f 的括号里还空着。","请先定义 f(x)，不能循环引用。",
    "「+」和「×」中间少了一个数。","「−」后面少了一个数。","「÷」前面少了一个数。",
    "负数不能开 4 次方。","tan 90° 没有值，图象在这里断开。","asin 里的数要在 −1 和 1 之间。",
    "log 里的数要大于 0。","频数 8","输入栏 核对 f(x) 12","DEG，现在用角度","存入 A","已存入 x",
    "变量 A","等于 2√3","A1  不能除以 0。","x 初值   不认识「?」。","没粘进来，计算器不认得「#」「?」。",
    "分数，分子 1，分母 3，","2 的 3 次方","根号下 8，","27 开 3 次方，","1点25 加 变量 x","2 的平方",
    "科学计算器","校验","下一式","已关机","确定","上一页","下一页"
] { verify(s) }
for text in [""," ","log(2,8)","−3√2/4","x² + 2x + 1","MatA × MatB","0b11","VctAns","=2$A1+B$2",
             "π","1.00×10⁻⁹ m/s","P(X ≤ x)","f(x), g(x)","自己写的表达式","我的变量 A","未知模式","x+2 = 计算","自己的 初值","x = 2\n计算","计算 24"] {
    exact(text,text)
}
exact("计算模式","Calculator modes")
exact("关机","Power off")
exact("已关机","Powered off")
exact("变量 A","Variable A")
exact("存入 z","Store in z")
exact("h   普朗克常数","h   Planck constant")
exact("线性  y = ax + b","Linear  y = ax + b")
exact("x ≤ −3 或 x ≥ 1","x ≤ −3 or x ≥ 1")
exact("从 −π/2 到 5π/6 的定积分","Definite integral from −π/2 to 5π/6")
exact("请先填完 MatC 的第 1 行第 4 列。","Fill in MatC at row 1, column 4.")
exact("请检查第 3 行的 g(x)。","Check g(x) in row 3.")
exact("Tan 需要 1 个参数。","Tan needs one argument.")
exact("x 初值   gcd 需要 2 个参数。","Initial x  gcd needs 2 arguments.")
exact("预测 y，填 x   不能除以 0。","Enter x for ŷ  Cannot divide by zero.")
exact("A1  f 需要 1 个参数。","A1  f needs one argument.")
exact("x = $A$1 处的数值导数","Derivative at x = $A$1")
if !failures.isEmpty { failures.forEach { print($0) }; exit(1) }
print("检查 \(examined.count) 条不同中文文案，未发现漏译。公式、符号和输入保留检查通过。")
print("全过：\(examined.count) 项")
`;
try {
  const main = path.join(temp,'main.swift'), input = path.join(temp,'labels.json');
  fs.writeFileSync(main,checks);
  fs.writeFileSync(input,JSON.stringify([...labels]));
  run([...core,main],{argv:[input]});
} finally { fs.rmSync(temp,{recursive:true,force:true}); }
