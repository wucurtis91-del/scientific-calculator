/* 计算器算得对不对。Calculator/Core/CalcEngine.swift 单独编出来（不碰界面），跟 calc/exact.js 另写的一份大整数算法对答案。
     node checks/calc.cjs              手写的一百多条，两万条随机式子（敲一遍、按一遍），再乱按几百轮
     node checks/calc.cjs --break      故意改坏十几处，每处都要有红
     node checks/calc.cjs --seed 9     换一批随机的
     node checks/calc.cjs 'D 1/2+3'    单看一条 */
'use strict';
const fs = require('fs'), os = require('os'), path = require('path'), { execFileSync, spawnSync, execFile } = require('child_process');
const { app, args: base } = require('./build.js'), engine = path.join(app, 'Core/CalcEngine.swift'), half = path.join(__dirname, 'calc/main.swift'), { op, Bad, shape, plain, back, fix, abs, S, xval } = require('./calc/exact.js');
const dir = path.join(os.tmpdir(), 'calculator-calc'), sum = s => require('crypto').createHash('sha256').update(s).digest('hex').slice(0, 16);
const flags = base;
// 不同工作区可能同时检查同一份 Swift 源码。只共享已经编好的程序。
function scratch() {
  fs.mkdirSync(dir, { recursive: true });
  return fs.mkdtempSync(path.join(dir, 'job-'));
}
function built(src) {
  const exe = path.join(dir, sum(src + fs.readFileSync(half) + flags.join(' ') + ' -O'));
  if (fs.existsSync(exe)) return exe;
  const local = scratch(), f = path.join(local, 'CalcEngine.swift'), out = path.join(local, 'check');
  try {
    fs.writeFileSync(f, src);
    execFileSync('xcrun', [...flags, '-O', '-o', out, f, half], { stdio: ['ignore', 'ignore', 'inherit'] });
    // 同目录的硬链接一次就绪。另一个进程先完成时，保留它正在运行的那份。
    try { fs.linkSync(out, exe); } catch (e) { if (e.code !== 'EEXIST') throw e; }
    return exe;
  } finally { fs.rmSync(local, { recursive: true, force: true }); }
}
/* 一批条子送进去，一行一条念回来。软件半路死了，说清楚死在哪一条 */
function ask(exe, lines) {
  const r = spawnSync(exe, { input: lines.join('\n') + '\n', encoding: 'utf8', maxBuffer: 1 << 28, timeout: 600000 }), out = r.stdout.split('\n'); if (out.at(-1) === '') out.pop();
  const slow = out.at(-1)?.startsWith('最慢') ? out.pop().split('\t') : null; if (!slow || out.length !== lines.length) return { dead: `第 ${out.length + 1} 条之后死了 (${r.signal || r.status})：${lines[out.length]}`, out: out.map(l => l.split('\t')), slow };
  return { out: out.map(l => l.split('\t')), slow };
}

// ————— 手写的 —————
/* 「T D 式子 = 精确值 | 小数」；「! 那句话」是该读不通、算不了的。K 的条子后面「@ 这一行」看式子改成了什么样，光标是 |。没有精确值写 - */
const HAND = `
T D √12+√27 = 5√3 | 8.660254038
T D (3+√5)(3−√5) = 4 | 4
T D 1/(2−√3) = 2+√3 | 3.732050808
T D (5+√3)/(2−√3) = 13+7√3 | 25.12435565
T D 8^(2/3) = 4 | 4
T D 16^(-3/4) = 1/8 | 0.125
T D (27/8)^(-1/3) = 2/3 | 0.6666666667
T D √75−√48 = √3 | 1.732050808
T D (2√3)^2 = 12 | 12
T D 6/√3 = 2√3 | 3.464101615
T D 4^1.5 = 8 | 8
T D 0.04^(-1/2) = 5 | 5
T D √(3+2√2) = 1+√2 | 2.414213562
T D √8×√2 = 4 | 4
T D (√7−2)/3 = (−2+√7)/3 | 0.2152504370
T D (-8)^(1/3) = −2 | −2
T D 32^(2/5) = 4 | 4
T D (1/4)^-2 = 16 | 16
T D (−5+√(5²−4×2×(−3)))/(2×2) = 1/2 | 0.5
T D (−5−√(5²−4×2×(−3)))/(2×2) = −3 | −3
T D (4+√(4²−4×1×1))/2 = 2+√3 | 3.732050808
T D (−3−√(3²−4×2×(−4)))/4 = (−3−√41)/4 | −2.350781059
T D (3+√17)/4 = (3+√17)/4 | 1.780776406
T D 3²−4×1×5 = −11 | −11
T D (−4)²−4×2×2 = 0 | 0
T D −4²−4×2×2 = −32 | −32
T D (7−3)/(5−(−1)) = 2/3 | 0.6666666667
T D √((7−1)²+(5−(−3))²) = 10 | 10
T D √(3²+5²) = √34 | 5.830951895
T D √((2−(−4))²+(1−4)²) = 3√5 | 6.708203932
T D −1/(3/4) = −4/3 | −1.333333333
T D (−1+7)/2 = 3 | 3
T D 5−(−2/3)×4 = 23/3 | 7.666666667
T D √(8²+5²−2×8×5×cos(60)) = 7 | 7
T D √(7²+9²−2×7×9×cos(48)) = - | 6.759404086
T D asin(5×sin(40)/8) = - | 23.68714059
T D acos((5²+7²−8²)/(2×5×7)) = - | 81.7867893
T D 1/2×6×9×sin(30) = 27/2 | 13.5
T D 12×sin(50)/sin(70) = - | 9.782489629
T D 180−asin(9×sin(35)/6) = - | 120.642449
T D 1/2×7.5×6.2×sin(110) = - | 21.84785343
T D sin(120) = √3/2 | 0.8660254038
T D cos(135) = −√2/2 | −0.7071067812
T D tan(150) = −√3/3 | −0.5773502692
T D sin(-30) = −1/2 | −0.5
T D cos(180) = −1 | −1
T D sin(360) = 0 | 0
T D cos(270) = 0 | 0
T D tan(225) = 1 | 1
T D sin(1080+45) = √2/2 | 0.7071067812
T D sin(20)²+cos(20)²−1 = - | 0
T D sin(150)+cos(300) = 1 | 1
T D atan(1) = 45 | 45
T D acos(−√3/2) = 150 | 150
T D asin(−1/2) = −30 | −30
T D atan(2/3) = - | 33.69006753
T R 6×(π/3) = 2π | 6.283185307
T R 1/2×6²×π/3 = 6π | 18.84955592
T R 1/2×8²×(1.2−sin(1.2)) = - | 8.574749249
T R sin(π/4) = √2/2 | 0.7071067812
T R cos(5π/6) = −√3/2 | −0.8660254038
T R tan(2π/3) = −√3 | −1.732050808
T R 2π/3×180/π = 120 | 120
T R 75×π/180 = 5π/12 | 1.308996939
T R asin(√3/2) = π/3 | 1.047197551
T R acos(0) = π/2 | 1.570796327
T R atan(-1) = −π/4 | −0.7853981634
T R acos(-1/2) = 2π/3 | 2.094395102
T R sin(1) = - | 0.8414709848
T R tan(2) = - | −2.185039863
T R 8.5×1.35 = 459/40 | 11.475
T R 1/2×8.5²×1.35 = 7803/160 | 48.76875
T R 2×5×sin(0.6)+5×1.2 = - | 11.64642473
T R acos((36+64−49)/96) = - | 1.010721021
T R sin(-11π/6) = 1/2 | 0.5
T R π/3+π/4 = 7π/12 | 1.832595715
T D 4π×3.5² = 49π | 153.93804
T D π×3×5 = 15π | 47.1238898
T D π² = - | 9.869604401
T D √π = - | 1.772453851
T D 3×2²−4×2+5 = 9 | 9
T D 2×(1/2)³−3×(1/2)²+1 = 1/2 | 0.5
T D 4^(3/2)−6×4^(1/2) = −4 | −4
T D 9^(-1/2)+27^(2/3) = 28/3 | 9.333333333
T D (2/3)^3×81 = 24 | 24
T D 3/4×16^(4/3) = - | 30.2381052
T D log(100) = 2 | 2
T D log(0.001) = −3 | −3
T D log(2)+log(5) = - | 1
T D ln(e^3) = - | 3
T D 10^log(7) = - | 7
T D exp(0) = 1 | 1
T D e^-1 = - | 0.3678794412
T D 0.1+0.2 = 3/10 | 0.3
T D 1/3×3 = 1 | 1
T D 1/7 = 1/7 | 0.1428571429
T D 22/7−π = - | 0.001264489267
T D 1.5×10^8×60 = 9000000000 | 9000000000
T D 99999999999+1 = - | 1×10^11
T D 0.000012 = 3/250000 | 1.2×10^−5
T D 6.02E23×1.6E-19 = 96320 | 96320
T D √10/3 = √10/3 | 1.054092553
T D 1/√7 = √7/7 | 0.377964473
T D √2+√3 = - | 3.146264370
T D 5^(1/3) = - | 1.709975947
T D 6÷2π = - | 0.9549296586
T D 1÷2×4 = 2 | 2
T D 2^3^2 = 512 | 512
T D 2^(3)(4) = 32 | 32
T D √2(3) = 3√2 | 4.242640687
T D sin30cos60 = 1/4 | 0.25
T D sqrt(2)sqrt(8) = 4 | 4
T D 3x4 = 12 | 12
T D sin 30° = 1/2 | 0.5
T D ＳＩＮ（３０） = 1/2 | 0.5
T D 1/2+3 = 7/2 | 3.5
T D ee = - | 7.389056099
T D 2esin30 = - | 2.718281828
T D ex2 = - | 5.436563657
T D 1/(2+3)^2 = 1/25 | 0.04
T D 2(3+4) = 14 | 14
T D ((((((1)))))) = 1 | 1
T D 99−70√2 = 99−70√2 | 0.005050633883
T D (1−√2)^70 = - | 1.605839093×10^−27
T D (√2+√3)²−2√6 = 5 | 5
T D 123456789×987654321 = - | 1.219326311×10^17
T D 1/0 ! 不能除以 0
T D 5÷(3−3) ! 不能除以 0
T D 1/(sin(30)−0.5) ! 不能除以 0
T D √(3²−4×1×5) ! 负数不能开平方
T D (-4)^(1/2) ! 负数不能开平方
T D (-16)^(1/4) ! 负数不能开 4 次方
T D (-2)^π ! 负数的这个次方没有值
T D tan(90) ! tan 90° 没有值
T D tan(-270) ! tan −270° 没有值
T R tan(π/2) ! tan π/2 没有值
T D asin(1.2) ! sin⁻¹ 里的数要在 −1 和 1 之间
T D acos(−2) ! cos⁻¹ 里的数要在 −1 和 1 之间
T D ln(0) ! ln 里的数要大于 0
T D log(−5) ! log 里的数要大于 0
T D 0^0 ! 0 的 0 次方没有值
T D 0^-1 ! 0 的负数次方
T D 10^400 ! 太大了
T D 9^9^9 ! 太大了
T D (2+3 ! 少了一个右括号
T D 2+3) ! 多了一个右括号
T D sin(30+ ! 「+」后面少了一个数
T D 3+ ! 「+」后面少了一个数
T D ×3 ! 「×」前面少了一个数
T D 3×÷4 ! 「×」和「÷」中间少了一个数
T D 1.2.3 ! 多了一个小数点
T D . ! 小数点两边都没有数
T D 1/ ! 分母还空着
T D sqrt() ! 根号里还空着
T D cos() ! cos 的括号里还空着
T D () ! 括号里还空着
T D 2^ ! 右上角还空着
T D ^2 ! 前面少了一个底
T D ans+1 ! 还没有上一次的结果
T D 5! = 120 | 120
T D 0! = 1 | 1
T D 3!+4! = 30 | 30
T D 2×3!² = 72 | 72
T D (-1)! ! 阶乘
T D 4.1! ! 阶乘
T D 1000! ! 阶乘
T D 180×15% = 27 | 27
T D 200+10% = 2001/10 | 200.1
T D 10nCr3 = 120 | 120
T D 7nPr4 = 840 | 840
T D 10nCr0 = 1 | 1
T D 2×5nCr3+4 = 24 | 24
T D 2nCr5 ! 不超过
T D abs(-3/4) = 3/4 | 0.75
T D sinh(1) = - | 1.175201194
T D asinh(sinh(2)) = - | 2
T D cosh(0) = - | 1
T D atanh(1) ! 之间
T D tanh(0) = - | 0
T D log(2,8) = 3 | 3
T D log(1,25) ! 底数
T D log(3,1/9) = −2 | −2
T D cbrt(-8) = −2 | −2
T D 6@ ! 计算器里没有「@」
T R sin(30°) ! 现在用的是弧度
P D x = 3.5 = 7/2 | 3.5
P D 3+4=7 = 7 | 7
P D 1,234.5×2 = 2469 | 2469
P D 3.2×10⁻⁴ = 1/3125 | 0.00032
P D 1.6e-19 = - | 1.6×10^−19
P D 2 x sin 30。 = 1 | 1
P D ５²＋１２² = 169 | 169
P D 3x+2 ! 没粘进来，计算器不认得「x」
P D (3, 4) ! 没粘进来，计算器不认得「,」
P D 你好，明天见 ! 没粘进来
P D    ! 没有能算的
K D 1 frac 2 right + root 8 right = = (1+4√2)/2 | 3.328427125 @ {1/2}+√{8}|
K D 2 + 1 2 frac 5 = = 22/5 | 4.4 @ 2+{12/5|}
K D ( 2 + 1 ) frac 5 = = 3/5 | 0.6 @ {(2+1)/5|}
K D frac 3 down 4 right sq = = 9/16 | 0.5625 @ {3/4}^{2}|
K D frac 3 down 4 up 5 @ {35|/4}
K D 3 nroot @ 3√[|]{}
K D nroot 3 right 2 7 = = 3 | 3 @ √[3]{27|}
K D nroot 5 down 3 2 right + 1 = = 3 | 3 @ √[5]{32}+1|
K D sin 3 0 ) + 1 = = 3/2 | 1.5 @ sin{30}+1|
K D sin ( 3 0 ) ) sq = = 1/4 | 0.25 @ sin{(30)}^{2}|
K D 2 pow 3 right + 1 = = 9 | 9 @ 2^{3}+1|
K D neg 3 sq = = −9 | −9 @ ~3^{2}|
K D ( neg 3 ) sq = = 9 | 9 @ (~3)^{2}|
K D 5 back 6 = = 6 | 6 @ 6|
K D 1 2 left left 3 = = 312 | 312 @ 3|12
K D 1 frac 2 back back @ 1|
K D root 9 left left 2 = = 6 | 6 @ 2|√{9}
K D root 9 + 7 left left left back @ |9+7
K D 2 sq back @ 2|
K D sin 3 0 back back back @ |
K D 3 + = ! 「+」后面少了一个数 @ 3+|
K D 5 / 0 = back 2 = = 5/2 | 2.5 @ 5÷2|
K D 1 frac = ! 分母还空着 @ {1/|}
K D 7 = + 3 = = 10 | 10 @ Ans+3|
K D 7 = 3 = = 3 | 3 @ 3|
K D 7 = sq = = 49 | 49 @ Ans^{2}|
K D 6 = frac 4 right 5 = = 4/5 | 0.8 @ {4/5|}
K D 6 = type:/4 = = 3/2 | 1.5 @ {Ans/4|}
K D 2 = * 3 = = = = 54 | 54 @ Ans*3|
K D 5 = = = = 5 | 5 @ 5|
K D 1 / 3 = flip = = 1/3 | ~0.3333333333 @ 1÷3|
K D 1 / 3 = flip flip = 1/3 | 0.3333333333
K D 4 = flip = 4 | 4
K D sin 9 0 = angle = - | 0.8939966636
K D sin 9 0 angle = = - | 0.8939966636
K R tan pi / 4 ) = angle = - | 0.01370864253
K D 1 / 3 = 5 = recall:0 + 1 = = 4/3 | 1.333333333 @ 1÷3+1|
K D 1 / 3 = 2 * take:0 = = 2/3 | 0.6666666667 @ 2*<1/3>|
K D 1 / 3 = clear 2 take:0 = = 2/3 | 0.6666666667 @ 2*<1/3>|
K D 1 + root 5 = now sq = = 6+2√5 | 10.47213595 @ <1+√5>^{2}|
K D 8 = clear clear ans = = 8 | 8 @ Ans|
K D type:sin3 type:0+1 = = 3/2 | 1.5 @ sin{30}+1|
K D type:2e = = - | 5.436563657
K D 5 type:s back = = 5 | 5 @ 5|
K D 3 = paste:4x+1 ! 没粘进来
K D 2 paste:3+1 = = 24 | 24 @ 23+1|
K D type:1e5 = = 100000 | 100000 @ 1*ten{5|}
K D type:2.5e3+1 = = 2501 | 2501
K D paste:1e5 = = 100000 | 100000
K D paste:1.6e-3 = = 1/625 | 0.0016
K D type:2e+3 = = - | 8.436563657
`.trim().split('\n');
function hand(line) {
  const how = line[0], rad = line[2]; let rest = line.slice(4), row = null; const at = rest.lastIndexOf(' @ '); if (at >= 0) { row = rest.slice(at + 3); rest = rest.slice(0, at); }
  const say = rest.match(/^(.*?) ! (.*)$/s), ok = !say && rest.match(/^(.*) = (\S+) \| (\S+)$/s), text = say ? say[1] : ok ? ok[1] : rest;
  return { send: `${how}\t${rad}\t${text}`, exact: ok && ok[2], dec: ok && ok[3], say: say && say[2], row };
}

// ————— 随机的 —————
/* 照计算器读式子的规矩造一棵树：sum 加减，term 乘除，chain 省掉乘号的一串和负号，power 次方，one 一样东西。同一棵树写成两份：敲键盘的字、一颗一颗按的键 */
function dice(seed) { let s = (BigInt(seed) * 0xD1342543DE82EF95n ^ 0x5851F42D4C957F2Dn) & (1n << 64n) - 1n; return () => { s = s + 0x9E3779B97F4A7C15n & (1n << 64n) - 1n; let z = s; z = (z ^ z >> 30n) * 0xBF58476D1CE4E5B9n & (1n << 64n) - 1n; z = (z ^ z >> 27n) * 0x94D049BB133111EBn & (1n << 64n) - 1n; return Number((z ^ z >> 31n) >> 11n) / 2 ** 53; }; }
function grow(r) {
  const pick = a => a[Math.floor(r() * a.length)], int = (a, b) => a + Math.floor(r() * (b - a + 1));
  const N = (t, k, v) => ({ t, k, v }), num = s => N(s, [...s].join(' '), () => op.num(s)), wrap = a => N(`(${a.t})`, `( ${a.k} )`, a.v);
  const small = () => num(r() < 0.8 ? String(int(1, 12)) : r() < 0.5 ? String(int(13, 180)) : pick(['0.5', '1.5', '2.25', '0.04', '3.7', '.6', '12.5', '0.125']));
  const deg = () => (r() < 0.75 ? num(String(15 * int(0, 30))) : small()), pi = () => N(pick(['π', 'pi']), 'pi', op.pi);
  const angle = rad => rad ? (r() < 0.75 ? (() => { const a = num(String(int(1, 13))), b = num(String(pick([1, 2, 3, 4, 6, 6, 5, 12]))); return N(`${a.t}π/${b.t}`, `${a.k} pi frac ${b.k} right`, rad => op.div(op.mul(a.v(rad), op.pi()), b.v(rad))); })() : small()) : deg();
  function sum(d) { let a = term(d); for (let n = pick([0, 0, 1, 1, 2]); n; n--) { const b = term(d - 1), plus = r() < 0.5, u = a; a = N(u.t + (plus ? '+' : pick(['-', '−'])) + b.t, `${u.k} ${plus ? '+' : '-'} ${b.k}`, rad => op[plus ? 'add' : 'sub'](u.v(rad), b.v(rad))); } return a; }
  function term(d) { let a = chain(d); for (let n = pick([0, 0, 0, 1, 1, 2]); n; n--) { const b = chain(d - 1), by = r() < 0.35, u = a; a = N(u.t + (by ? '÷' : pick(['*', '×'])) + b.t, `${u.k} ${by ? '/' : '*'} ${b.k}`, rad => op[by ? 'div' : 'mul'](u.v(rad), b.v(rad))); } return a; }
  function chain(d) {
    let a = power(d); if (r() < 0.22) { const b = power(d - 1, true), u = a; a = N(u.t + b.t, `${u.k} ${b.k}`, rad => op.mul(u.v(rad), b.v(rad))); }
    if (r() < 0.12) { const u = a; a = N('-' + u.t, 'neg ' + u.k, rad => op.neg(u.v(rad))); } return a;
  }
  function power(d, late) {
    const a = one(d, late), x = r(); if (x < 0.1) return N(a.t + pick(['²', '^2']), a.k + ' sq', rad => op.pow(a.v(rad), op.num('2')));
    if (x < 0.2) { const e = r() < 0.6 ? pick(['3', '-1', '-2', '4', '0', '5']) : pick(['1/2', '1/3', '-1/2', '3/2', '2/3', '0.5', '-3/4']), [m, n] = e.replace('-', '').split('/'), neg = e[0] === '-', b = N(`(${e})`, (neg ? 'neg ' : '') + (n ? `${m} frac ${n} right` : [...m].join(' ')), () => { const q = n ? op.div(op.num(m), op.num(n)) : op.num(m); return neg ? op.neg(q) : q; }); return N(`${a.t}^${b.t}`, `${a.k} pow ${b.k} right`, rad => op.pow(a.v(rad), b.v(rad))); }
    return a;
  }
  /* late：前面还有一样东西，省着乘号。那就不能是一个数，不然跟前面的数连成一个 */
  function one(d, late) {
    const x = d <= 0 ? r() * 0.32 : r(); if (x < 0.26 && !late) return small(); if (x < 0.3) return pi(); if (x < 0.32) return N('e ', 'type:e␣', op.e);
    if (x < 0.46) { const a = r() < 0.6 ? small() : sum(d - 1); return N(`${pick(['√', 'sqrt'])}(${a.t})`, `root ${a.k} right`, rad => op.root(a.v(rad))); }
    if (x < 0.62) { const a = sum(d - 1), b = sum(d - 1); return N(`((${a.t})/(${b.t}))`, `( frac ${a.k} right ${b.k} right )`, rad => op.div(a.v(rad), b.v(rad))); }
    if (x < 0.78) { const f = pick(['sin', 'cos', 'tan']), rad0 = one.rad, a = r() < 0.9 ? angle(rad0) : sum(d - 1); return N(`${f}(${a.t})`, `${f} ${a.k} ${pick(['right', ')'])}`, rad => op.call(f, a.v(rad), rad)); }
    if (x < 0.83) { const f = pick(['asin', 'acos', 'atan']), a = r() < 0.7 ? pick([['1/2', '1 frac 2 right', () => op.div(op.num('1'), op.num('2'))], ['√(3)/2', 'root 3 right frac 2 right', () => op.div(op.root(op.num('3')), op.num('2'))], ['-1/√(2)', 'neg 1 frac root 2 right right', () => op.neg(op.div(op.num('1'), op.root(op.num('2'))))], ['√(3)', 'root 3 right', () => op.root(op.num('3'))], ['0.3', '0 . 3', () => op.num('0.3')], ['1', '1', () => op.num('1')], ['0', '0', () => op.num('0')]]) : null, b = a ? N(...a) : sum(d - 1); return N(`${f}(${b.t})`, `${f} ${b.k} right`, rad => op.call(f, b.v(rad), rad)); }
    if (x < 0.88) { const f = pick(['log', 'ln']), a = r() < 0.7 ? num(pick(['2', '10', '100', '0.01', '1', '7', '1000', '50'])) : sum(d - 1); return N(`${f}(${a.t})`, `${f} ${a.k} )`, rad => op.call(f, a.v(rad), rad)); }
    if (x < 0.91) { const a = pick(['2', '-1', '0', '3', '0.5']), b = N(a, a[0] === '-' ? 'neg 1' : [...a].join(' '), () => (a[0] === '-' ? op.neg(op.num('1')) : op.num(a))), f = pick(['ten', 'exp']); return N(f === 'ten' ? `(10^(${b.t}))` : `exp(${b.t})`, `${f} ${b.k} right`, rad => op.call(f, b.v(rad), rad)); }
    if (x < 0.94) { const k = pick(['3', '4', '5', '2']), a = r() < 0.6 ? num(String(pick([8, 27, 64, 16, 81, 32, 243, 2, 7, 1]))) : sum(d - 1); return N(`((${a.t})^(1/${k}))`, `nroot ${k} right ${a.k} right`, rad => op.nroot(op.num(k), a.v(rad))); }
    return wrap(sum(d - 1));
  }
  return rad => { one.rad = rad; return sum(pick([1, 2, 2, 3])); };
}
const SAY = { div0: /不能除以 0/, '00': /0 的 0 次方/, '0neg': /0 的负数次方/, negpow: /负数的这个次方没有值/, root: /负数不能开/, root0: /不能开 0 次方/, tan: /tan .*没有值，图象在这里断开/, arc: /要在 −1 和 1 之间/, log: /要大于 0/, big: /太大了/ };
/* 对一条随机的。回来空字就是对的 */
function judge(tree, rad, got) {
  let want; try { want = tree.v(rad); } catch (e) { if (!(e instanceof Bad)) throw e; return got[0] === '-' && got[1] === '-' && SAY[e.kind].test(got[2]) ? '' : `该说「${e.kind}」`; }
  if (want.vague) return ''; if (got[2] !== '-') return `该算得出 ${plain(want.v)}`;
  const e = want.x && !want.heavy ? shape(want.x) : null; if (e && got[0] !== e) return `精确值该是 ${e}`;
  if (!e && got[0] !== '-' && !(want.x && want.heavy)) return `没有这样短的精确值，却给了 ${got[0]}`;
  const b = back(got[1]), room = want.x && !want.heavy ? abs(want.v) / 10n ** 40n + 1n : fix(want.err * 16) + 1n; if (abs(b.v - want.v) > b.half + room) return `小数该是 ${plain(want.v)}`;
  return plain(b.v) === got[1] ? '' : `小数的写法不对，该写 ${plain(b.v)}`;
}
function random(seed, n) { const r = dice(seed), g = grow(r); return Array.from({ length: n }, () => { for (;;) { const rad = r() < 0.45, tree = g(rad); if (tree.t.length < 165 && tree.k.split(' ').length < 150) return { rad, tree }; } }); }      // 再长的一行写不下

// ————— 一整轮 —————
let good = 0, fail = 0; const t = (name, ok, more) => { console.log((ok ? '过　' : '不过 ') + name + (ok || !more ? '' : '\n     ' + [].concat(more).slice(0, 12).join('\n     '))); if (ok) good++; else fail++; };
/* 手写的一条一条算，随机的一批算；回来哪些不对 */
function wrong(exe, n, seed) {
  const H = HAND.map(hand), a = ask(exe, H.map(h => h.send)), bad = [];
  H.forEach((h, i) => { const g = a.out[i]; if (!g) return bad.push([i, `${HAND[i]}　没有回话`]); const ok = (h.say === null || h.say === undefined ? h.dec === null || g[0] === h.exact && dec(g[1]) === dec(h.dec) && g[2] === '-' : g[2].includes(h.say)) && (h.row === null || g[3] === h.row); if (!ok) bad.push([i, `${HAND[i]}\n        得到 ${g.slice(0, 4).join('　')}`]); });
  const R = random(seed, n), send = R.flatMap(({ rad, tree }) => [`T\t${rad ? 'R' : 'D'}\t${tree.t}`, `K\t${rad ? 'R' : 'D'}\t${tree.k} =`]), b = ask(exe, send), off = [], twice = [], seen = { exact: 0, dec: 0, say: 0 };
  R.forEach(({ rad, tree }, i) => { const g = b.out[i * 2], k = b.out[i * 2 + 1]; if (!g || !k) return; const w = judge(tree, rad, g); if (w) off.push(`${rad ? 'R' : 'D'} ${tree.t}\n        ${w}，得到 ${g.slice(0, 3).join('　')}`); if (g.slice(0, 3).join() !== k.slice(0, 3).join()) twice.push(`${rad ? 'R' : 'D'} ${tree.t}\n        敲的 ${g.slice(0, 3).join('　')}\n        按的 ${k.slice(0, 3).join('　')}　${tree.k}`); seen[g[0] !== '-' ? 'exact' : g[1] !== '-' ? 'dec' : 'say']++; });
  return { bad, off, twice, seen, dead: [a.dead, b.dead].filter(Boolean), slow: [a.slow, b.slow].filter(Boolean).sort((x, y) => y[1] - x[1])[0], hands: H.length };
}
const dec = s => { const [a, p] = s.split('×'), z = a.includes('.') ? a.replace(/0+$/, '').replace(/\.$/, '') : a; return p ? z + '×' + p : z; };      // 上面手写的小数，末尾多写的 0 不算

const BREAK = [                                                            // 改哪一句，改成什么，坏的是什么
  ['guard !o.zero else { throw CalcWoe(say: "不能除以 0。") }', '', '除以 0 不拦'],
  ['var minus = false; while i < row.count', 'var minus = i < 0; while i < row.count, row[i].is(.add)', '负号读不进'],
  ['if negative { v = v.negated }', 'if negative { _ = v }', '负号丢了'],
  ['case .cos: try Self(c, cos(x))', 'case .cos: try Self(s, cos(x))', 'cos 的精确值拿成 sin 的'],
  ['x = rad ? d : d.remainder(dividingBy: 360) * .pi / 180', 'x = d', '角度当弧度算'],
  ['return try to(Self(.one).over(k))', 'return try to(k)', '几次根当几次方'],
  ['while s % (q * q) == 0 { s /= q * q; out *= Int128(q) }', 'if s % (q * q) == 0 { s /= q * q; out *= Int128(q) }', '根号里没搬干净'],
  ['guard k >= 0 else { return flipped?.to(-k) }\n', 'guard k >= 0 else { return to(-k) }\n', '负的次方当正的'],
  ['s.count > n ? s.prefix(n) + "." + s.dropFirst(n)', 's.count > n + 1 ? s.prefix(n) + "." + s.dropFirst(n)', '小数点丢了'],
  ['return all > 10 ? nil : s', 'return all > 6 ? nil : s', '长一点的精确值不给'],
  ['if deep == 0 { break }; deep -= 1', 'break', '分数键把括号拆散了'],
  ['else if a.op, deep == 0 { break }', 'else if a.op { break }', '分数键只拿括号里最后一个数'],
  ['if let w = t[k] { guard let s = w.plus(v)', 'if let w = t[k], k == .plain { guard let s = w.plus(v)', '同样的根号没合起来'],
  ['(-4...9).contains(e)', '(-4...10).contains(e)', '大数没换成乘十的几次方'],
  ['guard abs(d) <= 1 + 1e-14 else', 'guard abs(d) <= 2 else', '反三角里大于 1 的不拦'],
  ['k.map { f == .asin ? $0 : 6 - $0 }', 'k', '反余弦给成反正弦'],
];
module.exports = { HAND, random, judge };
if (require.main === module) (async () => {
  const args = process.argv.slice(2), src = [engine, path.join(app,'Core/CalcRoom.swift'), ...['SciNumbers.swift','CWNumbers.swift','CWProgram.swift','SciAnalysis.swift','CWQuadrature.swift','SciCatalog.swift'].map(file => path.join(app,'Core/Science',file))].map(f=>fs.readFileSync(f,'utf8')).join('\n'), seed = args.includes('--seed') ? +args[args.indexOf('--seed') + 1] : 1;
  if (args[0] && !args[0].startsWith('--')) { const m = args[0].match(/^([TPK] )?([DR]) (.*)$/s); console.log(ask(built(src), [`${(m[1] || 'T')[0]}\t${m[2]}\t${m[3]}`]).out[0].join('　')); return; }
  if (args.includes('--break')) {
    const list = BREAK, missing = list.filter(b => !src.includes(b[0])); t('要改坏的几句都还在', !missing.length, missing.map(b => b[2] + '：' + b[0]));
    const jobs = list.filter(b => src.includes(b[0])), compile = require('node:util').promisify(execFile);
    // 故意改错的程序只跑一次，不能被另一个工作区重写或在它开跑前清掉。
    const check = async ([from, to, label]) => {
      const local = scratch(), f = path.join(local, 'CalcEngine.swift'), exe = path.join(local, 'check');
      try {
        fs.writeFileSync(f, src.replace(from, () => to));
        try { await compile('xcrun', [...flags, '-Onone', '-o', exe, f, half]); }
        catch (e) {
          const detail = e.stderr?.split('\n').find(l => l.includes('error')) || e.signal || String(e);
          t('改坏「' + label + '」', false, '编不过：' + detail);
          return;
        }
        const w = wrong(exe, 1500, seed), n = w.bad.length + w.off.length;
        t(`改坏「${label}」抓得住：手写的红 ${w.bad.length} 条，随机的红 ${w.off.length} 条${w.dead.length ? '，还死了' : ''}`, n > 0 || w.dead.length > 0);
      } finally { fs.rmSync(local, { recursive: true, force: true }); }
    };
    let i = 0;
    await Promise.all([0, 1, 2].map(async () => { while (i < jobs.length) await check(jobs[i++]); }));
    console.log(`\n${good} 条过，${fail} 条不过`); process.exit(fail ? 1 : 0);
  }
  const exe = built(src), n = +(process.env.CALC_ROUNDS || 20000), w = wrong(exe, n, seed);
  t('没有半路死掉', !w.dead.length, w.dead); t(`手写的 ${w.hands} 条，一条一条对`, !w.bad.length, w.bad.map(b => b[1]));
  t(`随机 ${n} 条，精确值和小数都跟另一份算法一样：精确的 ${w.seen.exact}，只有小数的 ${w.seen.dec}，说人话的 ${w.seen.say}`, !w.off.length, [`${w.off.length} 条不对`, ...w.off]); t('敲键盘和一颗一颗按，结果一样', !w.twice.length, [`${w.twice.length} 条不一样`, ...w.twice]);
  t('三种结果都够多', w.seen.exact > n * 0.2 && w.seen.dec > n * 0.2 && w.seen.say > n * 0.03, JSON.stringify(w.seen));
  const f = ask(exe, Array.from({ length: 8 }, (_, i) => `F\t${seed * 100 + i}\t120`)); t('乱按、乱敲、乱粘九百六十轮：光标不丢，不死，撤得空', !f.dead && f.out.every(o => o[0] === '好'), [f.dead, ...f.out.map(o => o[0]).filter(o => o !== '好')].filter(Boolean));
  const long = [...['√(', 'sin(', '1/(', '(', '9^', '-', '2^(-'].map(s => `T\tD\t${s.repeat(200)}`), `K\tD\t${'9 '.repeat(100)}=`, `K\tD\t${'9 '.repeat(100)}sq sq sq =`, `K\tD\t${'1 frac '.repeat(100)}`, `K\tD\t${'root '.repeat(100)}2 =`, `K\tD\t1 + root 2 = ${'sq = '.repeat(100)}`, `K\tD\t7 = ${'root ans = '.repeat(40)}`, `P\tD\t${'(1+√2)'.repeat(26)}`, `P\tD\t${'9'.repeat(5000)}`, `P\tD\t${'x'.repeat(100000)}`, `T\tR\tsin(${'9'.repeat(80)})`, `T\tD\t${'1/7+'.repeat(39)}1`, `T\tD\t999983×999979`, `T\tD\t√(999983×999979×999961)`], s = ask(exe, long);
  t('大数、连点一百下、粘几万个字，不死也不卡', !s.dead && +s.slow[1] < 60, s.dead || `最慢 ${(+s.slow[1]).toFixed(1)} 毫秒：${s.slow[2]}`);
  t('平常的一条不到五毫秒', +w.slow[1] < 5, `${(+w.slow[1]).toFixed(1)} 毫秒：${w.slow[2]} ${w.slow[3]}`);
  console.log(`\n${good + w.hands + n - 2} 条过，${fail} 条不过`); process.exit(fail ? 1 : 0);
})();
