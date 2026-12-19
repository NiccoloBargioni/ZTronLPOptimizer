let e = 0x1p-1021, a = 0x1.5555555555555p-302
let q = e / a
print(q == 0x1.8p-720, q.isNormal, abs(q * a) < 0x1p-968, e.addingProduct(-q, a) == 0)
print((1.0).addingProduct(-(1.0 / 10), 10) < 0, (1.0 / -3.0) == -(1.0 / 3.0))
// renormalized pair: fl(value + low) == value
let h = 2.0, l = 0x1p-60
let v = h + l; let yp = v - h; let xp = v - yp; let r = (h - xp) + (l - yp)
print(v + r == v, r)
