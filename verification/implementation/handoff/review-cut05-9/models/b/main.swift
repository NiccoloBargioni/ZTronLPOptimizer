let s = Double(nan: 0x5, signaling: true), q = -Double(nan: 0x7ffff, signaling: false)
let lo: [Double] = [s, -0.0, q], up: [Double] = [q, s, -0.0]
let lp = CompiledLP(n: 3, m: 2, a: SparseCSC(colPtr: [0,2,4,5], rowIndex: [0,1,0,1,1], values: [1,-1,2,3,-0.0]), rl: [.nan, 1], ru: [-.infinity, .nan], xl: lo, xu: up)
for (L, U) in [(Optional(lo), Optional(up)), (nil, nil), (Optional(lo), nil), (nil, Optional(up))] {
  let b = GomoryCuts.bounds(of: lp, lower: L, upper: U)
  print(zip(b.lower, lo).allSatisfy { $0.bitPattern == $1.bitPattern }, zip(b.upper, up).allSatisfy { $0.bitPattern == $1.bitPattern }, b.lower[3...], b.upper[3...])
}
