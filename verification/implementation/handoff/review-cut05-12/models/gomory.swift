// Stand-alone copy of the CUT-05.12 arithmetic (new/GomoryCuts.swift, new/Tableau.swift),
// verbatim except for the mutant switches `M == k`. M = 0 is the code as reviewed.
// Input lines (stdin): "c|i <a hex bits> <f0 hex bits> <e hex bits>"  — one term of gomoryRow
//                      "q <x bits> <y bits>"  — quotientUpward;  "s <x bits> <y bits>" — sumUpward
//                      "d <f0 bits>" — divisors
// Output: one line per input.
import Darwin

let M = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1])! : 0
let smallestCertifiedProduct = 0x1p-968

@inline(never) func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
    let yPart = s - x
    let xPart = s - yPart
    return (x - xPart) + (y - yPart)
}
@inline(never) func sumUpward(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
}
@inline(never) func quotientUpward(_ x: Double, _ y: Double) -> Double {
    let q = x / y
    if x == 0 { return q }
    let uncertain = q * y < smallestCertifiedProduct || q.isSubnormal
    return (x.addingProduct(-q, y) > 0 || uncertain) ? q.nextUp : q
}
func divisors(of f0: Double) -> (complement: Double, room: Double) {
    let difference = 1 - f0
    var complement = sumRemainder(1, -f0, sum: difference) < 0 ? difference.nextDown : difference
    if M == 8 { complement = 1 - f0 }                         // D to nearest
    if M == 9 { return (complement, min(f0, 1 - f0)) }        // room to nearest
    return (complement, min(f0, complement))
}
func gammaUpwardContinuous(_ a: Double, f0: Double) -> Double? {
    guard f0 > 0, f0 < 1 else { return nil }
    let divisor = M == 16 ? (a >= 0 ? divisors(of: f0).complement : f0) : (a >= 0 ? f0 : divisors(of: f0).complement)
    let num = M == 15 ? a : abs(a)
    let gamma = M == 1 ? num / divisor : quotientUpward(num, divisor)
    return gamma.isFinite ? gamma : nil
}
var lastF = 0.0, lastU = Double.nan
func gammaUpwardInteger(_ a: Double, f0: Double) -> Double? {
    guard a.isFinite, f0 > 0, f0 < 1 else { return nil }
    let fraction = M == 4 ? a + -a.rounded(.down) : sumUpward(a, -a.rounded(.down))
    lastF = fraction; lastU = .nan
    if M == 10 ? fraction < f0 : fraction <= f0 {
        return M == 2 ? fraction / f0 : quotientUpward(fraction, f0)
    }
    let toTheNextInteger = M == 5 ? a.rounded(.up) + -a : sumUpward(a.rounded(.up), -a)
    lastU = toTheNextInteger
    let d = M == 18 ? f0 : divisors(of: f0).complement
    return M == 3 ? toTheNextInteger / d : quotientUpward(toTheNextInteger, d)
}
func hex(_ x: Double) -> String { String(x.bitPattern, radix: 16) }
func bits(_ s: Substring) -> Double { Double(bitPattern: UInt64(s, radix: 16)!) }

var out = ""
out.reserveCapacity(1 << 24)
while let line = readLine() {
    let p = line.split(separator: " ")
    switch p[0] {
    case "q": out += hex(quotientUpward(bits(p[1]), bits(p[2]))) + "\n"
    case "s": out += hex(sumUpward(bits(p[1]), bits(p[2]))) + "\n"
    case "d":
        let (d, m) = divisors(of: bits(p[1]))
        out += hex(d) + " " + hex(m) + "\n"
    default:
        // One term of gomoryRow's loop (after the shift; valueError is checked apart).
        let integer = p[0] == "i" && M != 17
        let (a, f0, e) = (bits(p[1]), bits(p[2]), bits(p[3]))
        let room = divisors(of: f0).room
        lastF = .nan; lastU = .nan
        let formula = integer ? gammaUpwardInteger(a, f0: f0) : gammaUpwardContinuous(a, f0: f0)
        guard let formula else { out += "NIL\n"; continue }
        if formula == 0 && (M == 12 || e == 0) && M != 13 { out += "SKIP\n"; continue }
        let raise = M == 7 ? e / room : (M == 19 ? quotientUpward(e, f0) : quotientUpward(e, room))
        let gamma = M == 6 ? formula + raise : sumUpward(formula, raise)
        guard gamma.isFinite else { out += "NOTFINITE\n"; continue }
        out += "G \(hex(gamma)) \(hex(formula)) \(hex(raise)) \(hex(lastF)) \(hex(lastU))\n"
    }
    if out.utf8.count > (1 << 23) { print(out, terminator: ""); out = "" }
}
print(out, terminator: "")
