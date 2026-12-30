/* 计算器的另一份算法，只给 calc.cjs 对答案用。跟 CalcEngine.swift 一个字不共用：那边是一百二十八位整数加双精度小数，这边全是大整数 (BigInt)：
     小数算到六十位；能精确的，存成几项「分数 × √n × π 的几次方」
   一个数是 { v, x, err }：v 六十位的定点数；x 精确值，没有就是 null；err 那边用双精度一路算下来，最多差多少 */
'use strict';
const DIGITS = 60, S = 10n ** 60n, U = 1.2e-16, abs = a => (a < 0n ? -a : a), mul = (a, b) => a * b / S, div = (a, b) => a * S / b;
const num = v => Number(v) / 1e60;                                         // 定点换成平常的小数，看个大概
const fix = d => { if (!d) return 0n; const [m, e] = d.toExponential(17).split('e'), p = 60 - 17 + +e, n = BigInt(m.replace('.', '')); return p >= 0 ? n * 10n ** BigInt(p) : n / 10n ** BigInt(-p); };
function isqrt(n) { if (n < 2n) return n; let x = 1n << BigInt((n.toString(2).length + 1) >> 1); for (;;) { const y = (x + n / x) >> 1n; if (y >= x) return x; x = y; } }
const sqrtF = v => isqrt(v * S);
const PI = (() => { const T = S * 10n ** 10n, at = k => { let t = T / k, s = t, n = 1n; const q = k * k; while (t) { t = -t / q; n += 2n; s += t / n; } return s; }; return (16n * at(5n) - 4n * at(239n)) / 10n ** 10n; })();
function sinF(x) { let r = x % (2n * PI); if (r > PI) r -= 2n * PI; if (r < -PI) r += 2n * PI; let t = r, s = r; const q = mul(r, r); for (let n = 2n; t; n += 2n) { t = -mul(t, q) / (n * (n + 1n)); s += t; } return s; }
const cosF = x => sinF(x + PI / 2n);
function atanF(x) { if (x < 0n) return -atanF(-x); if (x > S) return PI / 2n - atanF(div(S, x)); for (let i = 0; i < 4; i++) x = div(x, S + sqrtF(S + mul(x, x))); let t = x, s = x; const q = mul(x, x); for (let n = 3n; t; n += 2n) { t = -mul(t, q); s += t / n; } return 16n * s; }
const asinF = x => (abs(x) >= S ? (x < 0n ? -PI / 2n : PI / 2n) : atanF(div(x, sqrtF(S - mul(x, x)))));
function lnS(x) { const y = div(x - S, x + S), q = mul(y, y); let t = y, s = y; for (let n = 3n; t; n += 2n) { t = mul(t, q); s += t / n; } return 2n * s; }
const LN2 = lnS(2n * S);
function lnF(x) { let k = 0n; while (x > S * 3n / 2n) { x = x / 2n; k++; } while (x < S * 3n / 4n) { x *= 2n; k--; } return lnS(x) + k * LN2; }
function expF(x) { let k = x / LN2; const r = x - k * LN2; let t = S, s = S; for (let n = 1n; t; n++) { t = mul(t, r) / n; s += t; } return k >= 0n ? s << k : s >> -k; }
const powF = (a, b) => expF(mul(b, lnF(a)));

/* 精确的那一半 */
const gcd = (a, b) => { a = abs(a); b = abs(b); while (b) [a, b] = [b, a % b]; return a; };
const Q = (n, d = 1n) => { const g = gcd(n, d) || 1n; return d < 0n ? [-n / g, -d / g] : [n / g, d / g]; };
const X = (q, n = 1n, p = 0) => { const m = new Map(); if (q[0]) m.set(n + ',' + p, q); return m; };
const terms = x => [...x].map(([k, q]) => { const [n, p] = k.split(','); return { n: BigInt(n), p: +p, q }; });
const rat = x => (x && x.size === 0 ? [0n, 1n] : x && x.size === 1 && x.has('1,0') ? x.get('1,0') : null);
function split(n) {                                                        // n = 外² × 里
  let out = 1n; if (n > 10n ** 12n) { const r = isqrt(n); return r * r === n ? [r, 1n] : null; }
  let m = Number(n); for (let p = 2; p * p <= m; p++) while (m % (p * p) === 0) { m /= p * p; out *= BigInt(p); } return [out, BigInt(m)];
}
function xadd(a, b) { const m = new Map(a); for (const [k, q] of b) { const o = m.get(k), s = o ? Q(o[0] * q[1] + q[0] * o[1], o[1] * q[1]) : q; if (s[0]) m.set(k, s); else m.delete(k); } return m.size > 8 ? null : m; }
const xneg = a => new Map([...a].map(([k, q]) => [k, [-q[0], q[1]]]));
function xmul(a, b) { let out = new Map(); for (const s of terms(a)) for (const t of terms(b)) { const g = gcd(s.n, t.n); out = out && xadd(out, X(Q(s.q[0] * t.q[0] * g, s.q[1] * t.q[1]), (s.n / g) * (t.n / g), s.p + t.p)); } return out; }
function xinv(a) {
  const t = terms(a); if (t.length === 1) return X(Q(t[0].q[1], t[0].q[0] * t[0].n), t[0].n, -t[0].p);
  if (t.length !== 2 || t[0].p !== t[1].p) return null; const mate = xadd(X(t[0].q, t[0].n, t[0].p), X([-t[1].q[0], t[1].q[1]], t[1].n, t[1].p)), low = xmul(a, mate); return low.size === 1 ? xmul(mate, xinv(low)) : null;
}
function xpow(a, k) { if (k < 0) { a = xinv(a); k = -k; } if (!a || k > (rat(a) ? 2000 : 200)) return null; let out = X([1n, 1n]); for (let i = 0; i < k && out; i++) out = xmul(out, a); return out; }
function rootQ(q) { const a = q[0] < 0n ? null : split(q[0]), b = split(q[1]); return a && b ? X(Q(a[0], b[0] * b[1]), a[1] * b[1]) : null; }      // 分母里不留根号
const whole = (n, k) => { if (n < 0n) { const r = k % 2 ? whole(-n, k) : null; return r === null ? null : -r; } if (n < 2n || k === 1) return n; let r = BigInt(Math.round(Number(n) ** (1 / k))); for (const c of [r - 1n, r, r + 1n]) if (c > 0n && c ** BigInt(k) === n) return c; if (k === 2) { r = isqrt(n); return r * r === n ? r : null; } return null; };
const rootK = (q, k) => { const a = whole(q[0], k), b = whole(q[1], k); return a === null || b === null ? null : [a, b]; };
function xroot(a) {
  const t = terms(a); if (!t.length) return a; if (t.length === 1) { if (t[0].n !== 1n || t[0].p % 2) return null; const r = rootQ(t[0].q); return r && xmul(r, X([1n, 1n], 1n, t[0].p / 2)); }
  const u = t.find(z => z.n === 1n && z.p === 0), w = t.find(z => z !== u); if (t.length !== 2 || !u || w.p || u.q[0] <= 0n) return null;      // √(a + b√n) = √x ± √y
  const aa = Q(u.q[0] ** 2n * w.q[1] ** 2n - w.q[0] ** 2n * w.n * u.q[1] ** 2n, u.q[1] ** 2n * w.q[1] ** 2n), s = aa[0] < 0n ? null : rootK(aa, 2); if (!s) return null;
  const half = z => rootQ(Q(u.q[0] * z[1] + z[0] * u.q[1], 2n * u.q[1] * z[1])), x = half(s), y = half([-s[0], s[1]]); return x && y && xadd(x, w.q[0] < 0n ? xneg(y) : y);
}
const xval = x => terms(x).reduce((s, t) => { let v = t.q[0] * S / t.q[1]; if (t.n > 1n) v = mul(v, sqrtF(t.n * S)); for (let i = 0; i < Math.abs(t.p); i++) v = t.p > 0 ? mul(v, PI) : div(v, PI); return s + v; }, 0n);
const long = x => !!x && [...x.values()].some(q => abs(q[0]) > 1n << 90n || q[1] > 1n << 90n);      // 那边一百二十位装不下的，不要求它精确

/* 一个数，和能对它做的事 */
class Bad extends Error { constructor(k) { super(k); this.kind = k; } }
/* 有精确值的，小数一律照精确值换；顺手看两条路算得一不一样，不一样就是这份答案自己错了 */
const make = (v, err, x, heavy = false) => { heavy = heavy || long(x); if (x) { const w = xval(x); if (abs(w) < S * 10n ** 20n && abs(w - v) > (abs(w) + S) / 10n ** 25n) throw Error('参考答案自己对不上：' + plain(w) + ' ' + plain(v)); v = w; } if (abs(v) > S * 10n ** 308n * 179n / 100n) throw new Bad('big'); const d = Math.abs(num(v)); return { v, x, heavy, err: x && !heavy ? d * U : err + d * U }; };
const of = x => make(xval(x), 0, x), any = (...a) => a.some(z => z.heavy), zero = a => (a.x ? a.x.size === 0 : abs(a.v) < 10n ** 12n), d = a => num(a.v);
const ZERO = () => of(new Map()), both = (a, b, f) => (a.x && b.x ? f(a.x, b.x) : null);
const op = {
  num: s => { const [a, b = ''] = s.split('.'); return of(X(Q(BigInt((a || '0') + b), 10n ** BigInt(b.length)))); },
  pi: () => of(X([1n, 1n], 1n, 1)), e: () => make(expF(S), 0, null), neg: a => ({ ...a, v: -a.v, x: a.x && xneg(a.x) }),
  add: (a, b) => { const v = a.v + b.v, x = both(a, b, xadd), r = make(v, a.err + b.err, x, any(a, b)); if (!x && v && Math.abs(num(v)) < 1e-14 * Math.max(Math.abs(d(a)), Math.abs(d(b))) && abs(v) > 10n ** 12n) r.vague = true; return r; },
  sub: (a, b) => op.add(a, op.neg(b)),
  mul: (a, b) => (zero(a) || zero(b) ? ZERO() : make(mul(a.v, b.v), Math.abs(d(a)) * b.err + Math.abs(d(b)) * a.err, both(a, b, xmul), any(a, b))),
  div: (a, b) => { if (zero(b)) throw new Bad('div0'); if (zero(a)) return ZERO(); const v = div(a.v, b.v), i = b.x && xinv(b.x); return make(v, (a.err + Math.abs(num(v)) * b.err) / Math.abs(d(b)), a.x && i ? xmul(a.x, i) : null, any(a, b)); },
  root: a => { if (zero(a)) return ZERO(); if (a.v < 0n) throw new Bad('root'); const v = sqrtF(a.v); return make(v, a.err / (2 * num(v)), a.x && xroot(a.x), a.heavy); },
  pow: (a, e) => {
    if (zero(a)) { if (zero(e)) throw new Bad('00'); if (e.v < 0n) throw new Bad('0neg'); return ZERO(); }
    const r = rat(e.x), neg = a.v < 0n; if (neg && (!r || r[1] > 1000n)) throw new Bad('negpow'); if (neg && r[1] % 2n === 0n) throw new Bad('root');
    const l = mul(e.v, lnF(abs(a.v))), n = num(l); if (n > 709.79) throw new Bad('big'); const v = expF(l) * (neg && r[0] % 2n ? -1n : 1n), err = Math.abs(num(v)) * (Math.abs(d(e)) * a.err / Math.abs(d(a)) + Math.abs(num(lnF(abs(a.v)))) * e.err + 4 * U);
    let x = null; if (r && r[1] <= 1000n && abs(r[0]) < 1000000000n) {
      const p = Number(r[0]), q = Number(r[1]), b = rat(a.x);
      if (q === 1) x = a.x && xpow(a.x, p); else if (b) { const k = rootK(b, q), h = !k && q % 2 === 0 && rootK(b, q / 2); x = k ? xpow(X(k), p) : h ? (y => y && xpow(y, p))(rootQ(h)) : null; } else if (q === 2 && a.x) x = (y => y && xpow(y, p))(xroot(a.x));
    }
    return make(v, err, x, any(a, e));
  },
  nroot: (k, a) => { if (zero(k)) throw new Bad('root0'); const r = rat(k.x); if (r && r[0] === 2n && r[1] === 1n) return op.root(a); if (a.v < 0n && r && r[0] % 2n === 0n) throw new Bad('root'); return op.pow(a, op.div(of(X([1n, 1n])), k)); },
  call: (f, a, rad) => {
    const turn = () => { if (!a.x) return null; if (!a.x.size) return 0; const q = rad ? (a.x.size === 1 && a.x.get('1,1')) || null : (r => r && Q(r[0], r[1] * 180n))(rat(a.x)); if (!q || 12n % q[1] || q[1] === 12n) return null; return Number(((q[0] * (12n / q[1])) % 24n + 24n) % 24n); };      // 几个 15°
    const sine = k => { const a = k % 12, b = Math.min(a, 12 - a), v = { 0: new Map(), 2: X([1n, 2n]), 3: X([1n, 2n], 2n), 4: X([1n, 2n], 3n), 6: X([1n, 1n]) }[b]; return v && (k % 24 >= 12 ? xneg(v) : v); };
    if (f === 'sin' || f === 'cos' || f === 'tan') {
      const k = turn(), s = k === null ? null : sine(k), c = k === null ? null : sine(k + 6), w = rad ? a.v : a.v * PI / (180n * S), e = rad ? a.err : (a.err + U * 360) * Math.PI / 180 + 4 * U; if (f === 'tan' && c && !c.size) throw new Bad('tan');
      if (f === 'sin') return make(s ? xval(s) : sinF(w), e, s || null, a.heavy); if (f === 'cos') return make(c ? xval(c) : cosF(w), e, c || null, a.heavy);
      const t = div(sinF(w), cosF(w)), x = s && c ? xmul(s, xinv(c)) : null; return make(x ? xval(x) : t, e * (1 + num(t) ** 2), x, a.heavy);
    }
    const arc = (v, k, err) => { const x = k === null ? null : rad ? X(Q(BigInt(k), 12n), 1n, 1) : X([BigInt(k) * 15n, 1n]); return make(x ? xval(x) : rad ? v : v * 180n * S / PI, rad ? err : err * 58, x, a.heavy); }, same = (x, y) => x && y && x.size === y.size && [...x].every(([k, q]) => { const o = y.get(k); return o && o[0] === q[0] && o[1] === q[1]; });
    if (f === 'asin' || f === 'acos') {
      if (abs(a.v) > S) { if (abs(a.v) - S < S / 10n ** 13n) return { ...ZERO(), vague: true }; throw new Bad('arc'); }
      const k = [-6, -4, -3, -2, 0, 2, 3, 4, 6].find(k => same(a.x, k < 0 ? xneg(sine(-k)) : sine(k))) ?? null, s = asinF(a.v), g = 1 - d(a) ** 2; return arc(f === 'asin' ? s : PI / 2n - s, k === null ? null : f === 'asin' ? k : 6 - k, g > 1e-12 ? a.err / Math.sqrt(g) + U * 2 : 1);
    }
    if (f === 'atan') { const T = { 0: new Map(), 2: X([1n, 3n], 3n), 3: X([1n, 1n]), 4: X([1n, 1n], 3n) }, k = [-4, -3, -2, 0, 2, 3, 4].find(k => same(a.x, k < 0 ? xneg(T[-k]) : T[k])) ?? null; return arc(atanF(a.v), k, a.err + U); }
    if (f === 'log' || f === 'ln') {
      if (a.v <= 0n || zero(a)) throw new Bad('log'); const r = rat(a.x); if (r && r[0] === 1n && r[1] === 1n) return ZERO();
      if (f === 'log' && r && (r[0] === 1n || r[1] === 1n)) { const m = r[0] === 1n ? r[1] : r[0], z = String(m); if (/^10+$/.test(z)) return of(X([BigInt(r[0] === 1n ? 1 - z.length : z.length - 1), 1n])); }
      const l = lnF(a.v); return make(f === 'ln' ? l : div(l, lnF(10n * S)), a.err / d(a) + U, null, a.heavy);
    }
    if (f === 'ten') return op.pow(of(X([10n, 1n])), a);
    if (zero(a)) return of(X([1n, 1n])); if (d(a) > 709.79) throw new Bad('big'); const v = expF(a.v); return make(v, num(v) * (a.err + 4 * U), null, a.heavy);
  },
};

/* 该摆成什么样。(a ± b√n)/d、bπ/d；数字加起来不过十个，再长没人看，给小数 */
function shape(x) {
  if (!x || x.size > 2) return null; const t = terms(x), u = t.find(z => z.n === 1n && z.p === 0), w = t.find(z => z !== u), M = n => (n < 0n ? '−' : '') + abs(n);
  if (w && (w.p !== 0 && w.p !== 1 || w.p === 1 && (w.n !== 1n || u) || t.length === 2 && !u)) return null;
  const low = (u ? u.q[1] : 1n) * (w ? w.q[1] : 1n) / gcd(u ? u.q[1] : 1n, w ? w.q[1] : 1n), a = u ? u.q[0] * (low / u.q[1]) : 0n, b = w ? w.q[0] * (low / w.q[1]) : 0n, n = w ? w.n : 1n, size = z => String(abs(z)).length;
  if ((a ? size(a) : 0) + (b && abs(b) !== 1n ? size(b) : 0) + (n > 1n ? size(n) : 0) + (low > 1n ? size(low) : 0) > 10) return null;
  const tail = !w ? '' : w.p ? 'π' : '√' + n, B = !b ? '' : (abs(b) === 1n ? (b < 0n ? '−' : '') : M(b)) + tail, top = !a ? B || '0' : M(a) + (b > 0n ? '+' : '') + B; return low === 1n ? top : (a && b ? `(${top})` : top) + '/' + low;
}
/* 十位有效数字，四舍五入，末尾的 0 不写 */
function plain(v) {
  if (abs(v) < 10n ** 12n) return '0'; const s = String(abs(v)); let e = s.length - 1 - DIGITS, m = s.length > 10 ? String((abs(v) / 10n ** BigInt(s.length - 11) + 5n) / 10n) : s.padEnd(10, '0'); if (m.length > 10) { e++; m = m.slice(0, 10); }
  m = m.replace(/0+$/, ''); const at = (m, n) => (m.length > n ? m.slice(0, n) + '.' + m.slice(n) : m.padEnd(n, '0')), sign = v < 0n ? '−' : '';
  return sign + (e < -4 || e > 9 ? at(m, 1) + '×10^' + (e < 0 ? '−' : '') + Math.abs(e) : e < 0 ? '0.' + '0'.repeat(-e - 1) + m : at(m, e + 1));
}
/* 一行小数读回定点数，和它最后一位的一半 */
function back(s) { const [a, p] = s.replace(/−/g, '-').split('×10^'), neg = a[0] === '-', [i, f = ''] = a.replace('-', '').split('.'), k = 60 + +(p || 0) - f.length, n = BigInt(i + f), v = k >= 0 ? n * 10n ** BigInt(k) : n / 10n ** BigInt(-k), e = String(v).length - 1; return { v: neg ? -v : v, half: v ? 10n ** BigInt(Math.max(0, e - 9)) / 2n : 0n }; }
module.exports = { op, Bad, shape, plain, back, fix, abs, S, xval };
