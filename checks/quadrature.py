"""Derive and verify the quadrature constants independently using exact polynomial moments."""
from decimal import Decimal as D, getcontext
from pathlib import Path
getcontext().prec = 70

def linear(rows):
    for k, row in enumerate(rows):
        pivot = max(range(k, len(rows)), key=lambda i: abs(rows[i][k]))
        rows[k], rows[pivot] = rows[pivot], rows[k]
        norm = rows[k][k]
        rows[k] = [x / norm for x in rows[k]]
        for i, other in enumerate(rows):
            if i != k:
                rows[i] = [x - other[k] * y for x, y in zip(other, rows[k])]
    return [r[-1] for r in rows]

def value(p, x):
    a = D(0)
    for c in reversed(p):
        a = a * x + c
    return a

def positive(p):
    hits = []
    for i in range(100):
        a, b = D(i) / 100, D(i+1) / 100
        if value(p, a) * value(p, b) >= 0:
            continue
        for _ in range(205):
            c = (a+b)/2
            if value(p, a) * value(p, c) <= 0:
                b = c
            else:
                a = c
        hits.append((a+b)/2)
    return hits

# Work with the even moments of a symmetric rule, using half the weight at zero.
def moment(i):
    return D(1)/(i+1) if i % 2 == 0 else D(0)

def weights(xs, degree):
    def power(x, i):
        return x**i if i else D(1)
    w = linear([[power(x, i) for x in xs]+[moment(i)] for i in range(0, 2*len(xs), 2)])
    for i in range(0, degree+1, 2):
        assert abs(sum(power(x, i)*y for x, y in zip(xs,w))-moment(i)) < D('1e-48')
    w[0] *= 2
    return w

p = [0, -35, 0, 315, 0, -693, 0, 429]
def against(i):
    return sum(c*moment(i+j) for j, c in enumerate(p))
q = linear([[against(i+j) for j in range(0,8,2)]+[-against(i+8)] for i in range(1,8,2)])
extras = positive([c for x in q for c in (x,0)]+[D(1)])
g = [D(0)] + positive(p)
k = sorted(g + extras)
assert len(k) == 8 and len(g) == 4
gw = dict(zip(g, weights(g, 13)))
kw = weights(k, 23)
lines = ['('+', '.join(format(a,'.17f') if a else '0' for a in (x, w, gw.get(x, 0)))+')' for x,w in zip(k,kw)]
if __name__ == '__main__':
    source = Path(__file__).resolve().parents[1]/'Calculator/Core/Science/CWQuadrature.swift'
    if source.exists():
        content = source.read_text()
        assert all(l in content for l in lines)
        print('Gauss 7 and Kronrod 15 verified through degrees 13 and 23.')
    else:
        print(',\n'.join(lines))
