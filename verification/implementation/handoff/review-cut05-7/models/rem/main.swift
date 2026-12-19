var out = ""
for i in 0..<400000 {
    // products near 2^-968 (both sides) and deep below
    let ex = Int.random(in: -1074 ... 0)
    let target = i % 2 == 0 ? Int.random(in: -972 ... -966) : Int.random(in: -1080 ... -969)
    let x = Double(sign: Bool.random() ? .minus : .plus, exponent: ex, significand: Double.random(in: 1..<2))
    let y = Double(sign: .plus, exponent: target - ex, significand: Double.random(in: 1..<2))
    if x == 0 || y == 0 || !x.isFinite || !y.isFinite { continue }
    let p = x * y
    let r = (-p).addingProduct(x, y)
    out += "\(String(x.bitPattern, radix: 16)) \(String(y.bitPattern, radix: 16)) \(String(p.bitPattern, radix: 16)) \(String(r.bitPattern, radix: 16))\n"
}
print(out, terminator: "")
// the spurious-overflow input through `dot`'s formula
let g = Double.greatestFiniteMagnitude, a = 0x1.8p971
let v = a + (-g); let M = a + g
print("#dot value", v, "dot error", 2 * Double.ulpOfOne * M + 2 * Double.leastNonzeroMagnitude)
