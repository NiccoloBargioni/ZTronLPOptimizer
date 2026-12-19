import Foundation
// MARK: - generator
MUTANT = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "none"

var rng = SystemRandomNumberGenerator()
struct SplitMix: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
var g = SplitMix(s: 0x5EED_0513)
func u() -> Double { Double.random(in: 0..<1, using: &g) }
func pick<T>(_ xs: [T]) -> T { xs[Int.random(in: 0..<xs.count, using: &g)] }
func logUniform(_ lo: Double, _ hi: Double) -> Double { pow(10, lo + (hi - lo) * u()) }

func randomRange() -> Double {
    switch Int.random(in: 0..<10, using: &g) {
    case 0: return 0
    case 1: return pick([Double.leastNonzeroMagnitude, 1e-310, 1e-300, 0x1p-1022])
    case 2: return pick([1e300, 1.7e308, Double.greatestFiniteMagnitude, 8.5e307])
    case 3: return .infinity
    case 4: return Double(Int.random(in: 1...20, using: &g))
    default: return logUniform(-20, 20)
    }
}
func randomDistance(_ range: Double) -> Double {
    switch Int.random(in: 0..<9, using: &g) {
    case 0: return 0
    case 1: return range.isFinite ? range : 1e300
    case 2: return range.isFinite ? range.nextUp : .infinity
    case 3: return .infinity
    case 4: return range.isFinite ? range / 2 : logUniform(-5, 20)
    case 5: return range.isFinite ? range * u() : logUniform(-5, 300)
    case 6: return logUniform(-20, 20)
    case 7: return range.isFinite ? range * (1 + 1e-15 * u()) : 0
    default: return range.isFinite ? range * u() * 0.5 : logUniform(-5, 10)
    }
}
func randomLargest() -> Double {
    switch Int.random(in: 0..<8, using: &g) {
    case 0: return pick([Double.leastNonzeroMagnitude, 1e-320, 0x1p-1022, 1e-300])
    case 1: return pick([1e300, 1e306, Double.greatestFiniteMagnitude / 2])
    case 2: return pick([2, 1, 0.5, 4])
    default: return logUniform(-10, 10)
    }
}

let cases = Int(CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "1000")!
var out = ""
out.reserveCapacity(1 << 24)
let fh = FileHandle.standardOutput
for c in 0..<cases {
    let n = pick([1, 1, 2, 2, 3, 4, 5, 8])
    let largest = randomLargest()
    let floor = termFloor * largest
    let allEqual = Int.random(in: 0..<20, using: &g) == 0
    var every: [(term: Term, gamma: Double)] = []
    let largestAt = Int.random(in: 0..<n, using: &g)
    for j in 0..<n {
        var gamma: Double
        if j == largestAt || allEqual { gamma = largest } else {
            switch Int.random(in: 0..<10, using: &g) {
            case 0: gamma = floor
            case 1: gamma = floor.nextUp
            case 2: gamma = floor.nextDown
            case 3: gamma = floor / 2
            case 4: gamma = pick([Double.leastNonzeroMagnitude, 1e-310, 0x1p-1022])
            case 5: gamma = largest * u()
            case 6: gamma = largest
            default: gamma = floor * logUniform(-12, 0)
            }
            if !(gamma > 0) { gamma = Double.leastNonzeroMagnitude }
            if gamma > largest { gamma = largest }
        }
        let range = randomRange()
        let distance = randomDistance(range)
        every.append((Term(column: Int32(j), bound: 0, atUpper: false, range: range, distance: distance), gamma))
    }
    let f0 = pick([0.5, 0.01, 0.99, 1.0 / 3, 0.3, 0.75, 0.499999, 0.01 + 0.98 * u()])
    let M = divisors(of: f0).room
    let valueError: Double = pick([0, 0, M.nextDown, M * u(), 1e-12, 0x1p-60, M / 2])
    let r = tail(every, f0: f0, valueError: valueError)
    var line = "\(c) \(f0.bitPattern) \(valueError.bitPattern) \(r.status) \(r.dropped.bitPattern) \(r.relax.bitPattern) |"
    for e in every { line += " \(e.gamma.bitPattern),\(e.term.range.bitPattern),\(e.term.distance.bitPattern)" }
    line += " |"
    for t in r.terms { line += " \(t.column),\(t.gamma.bitPattern)" }
    out += line + "\n"
    if out.utf8.count > (1 << 22) { fh.write(out.data(using: .utf8)!); out = "" }
}
fh.write(out.data(using: .utf8)!)
