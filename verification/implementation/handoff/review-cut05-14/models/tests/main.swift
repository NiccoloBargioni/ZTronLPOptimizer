// Transcription of the clean-related assertions of new/CutTests.swift (and finding-tests.swift).
struct Req: Error {}
var failures: [String: Int] = [:]
var current = ""
func expect(_ c: Bool, _ line: Int = #line) { if !c { failures[current, default: 0] += 1 } }
func req<T>(_ v: T?) throws -> T { guard let v else { failures[current, default: 0] += 1; throw Req() }; return v }
let noLimit = -Double.infinity
let minEfficacy = 1e-5

func T1() throws {
    let lp = box(xl: [0, -4, 2], xu: [1, 8, 4])
    let small = 0x1p-50
    let positive = Cut(columns: [0, 1], coefficients: [1, small], atLeast: 10, family: .knapsackCover)
    let fromUpper = try req(positive.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2]))
    expect(fromUpper.columns == [0]); expect(fromUpper.coefficients == [1]); expect(fromUpper.lower == 10 - 0x1p-47)
    expect(positive.lower - fromUpper.lower == small * 8)
    expect(positive.clean(against: lp, minEfficacy: noLimit, at: [0, 0, 2])?.lower == 10 - 0x1p-47)
    let negative = Cut(columns: [0, 1], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
    let fromLower = try req(negative.clean(against: lp, minEfficacy: noLimit, at: [0, -4, 2]))
    expect(fromLower.columns == [0]); expect(fromLower.lower == 10 - 0x1p-48)
    expect(negative.lower - fromLower.lower == -small * -4)
    let rising = Cut(columns: [0, 2], coefficients: [1, -small], atLeast: 10, family: .knapsackCover)
    let risen = try req(rising.clean(against: lp, minEfficacy: noLimit, at: [0, 0, 2]))
    expect(risen.lower == 10 + 0x1p-49); expect(rising.lower - risen.lower == -small * 2)
    let several = Cut(columns: [2, 1, 0], coefficients: [small, small, -4], atLeast: 10, family: .knapsackCover)
    let cleaned = try req(several.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 4]))
    expect(cleaned.columns == [0]); expect(cleaned.coefficients == [-4]); expect(cleaned.lower == 10 - 0x1.8p-47)
    let floor = Cut.floorRatio
    let free = box(xl: [0, -.infinity], xu: [1, .infinity])
    let atLimit = Cut(columns: [0, 1], coefficients: [-1, floor], atLeast: 10, family: .knapsackCover)
    expect(atLimit.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2])?.coefficients == [-1, floor])
    expect(atLimit.clean(against: free, minEfficacy: noLimit, at: [0, 0])?.coefficients == [-1, floor])
    let below = Cut(columns: [0, 1], coefficients: [-1, floor.nextDown], atLeast: 10, family: .knapsackCover)
    expect(below.clean(against: lp, minEfficacy: noLimit, at: [0, 8, 2])?.columns == [0])
    expect(below.clean(against: free, minEfficacy: noLimit, at: [0, 0]) == nil)
}

func T2() throws {
    let lp = box(xl: [0, -1], xu: [1, 1])
    let origin: [Double] = [0, 0]
    let cut = Cut(columns: [0, 1], coefficients: [1, 0x1p-60], atLeast: 1, family: .knapsackCover)
    let cleaned = try req(cut.clean(against: lp, minEfficacy: noLimit, at: origin))
    expect(cleaned.columns == [0]); expect(cleaned.lower < 1); expect(cleaned.lower == (1.0).nextDown)
    let mirrored = Cut(columns: [0, 1], coefficients: [1, -0x1p-60], atLeast: 1, family: .knapsackCover)
    expect(mirrored.clean(against: lp, minEfficacy: noLimit, at: origin)?.lower == (1.0).nextDown)
}

func T3() throws {
    let lp = box(xl: [0, -4], xu: [1, 8])
    let origin: [Double] = [0, 0]
    let small = 0x1p-50
    let infinite = Cut(columns: [0, 1], coefficients: [1, small], atLeast: .infinity, family: .knapsackCover)
    expect(infinite.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
    let atMost = Cut(columns: [0, 1], coefficients: [1, small], atLeast: .infinity, family: .gomory)
    expect(atMost.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
    for lower in [-Double.infinity, .nan] {
        let cut = Cut(columns: [0, 1], coefficients: [1, -small], atLeast: lower, family: .knapsackCover)
        expect(cut.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
    }
}

func T4() throws {
    let inf = Double.infinity
    let lp = box(xl: [0, 0, -inf, -inf], xu: [1, inf, 4, inf])
    let point: [Double] = [0, 3, 1, 0]
    let small = 0x1p-50
    let floor = Cut.floorRatio
    func cleaned(_ column: Int32, _ coefficient: Double) -> Cut? {
        Cut(columns: [0, column], coefficients: [1, coefficient], atLeast: 10, family: .knapsackCover)
            .clean(against: lp, minEfficacy: noLimit, at: point)
    }
    expect(cleaned(3, small) == nil); expect(cleaned(3, -small) == nil)
    let raised = try req(cleaned(1, small))
    expect(raised.columns == [0, 1] && raised.coefficients == [1, floor] && raised.lower == 10)
    expect(cleaned(1, -small)?.columns == [0]); expect(cleaned(1, -small)?.lower == 10)
    expect(cleaned(2, small)?.columns == [0]); expect(cleaned(2, small)?.lower == 10 - 0x1p-48)
    let lowered = try req(cleaned(2, -small))
    expect(lowered.columns == [0, 2] && lowered.coefficients == [1, -floor])
    let moved = 10 - (floor - small) * 4
    expect(lowered.lower <= moved && lowered.lower >= moved - 4 * moved.ulp)
    let kept = Cut(columns: [1, 3], coefficients: [1, -2], atLeast: 10, family: .knapsackCover)
    expect(kept.clean(against: lp, minEfficacy: noLimit, at: point)?.columns == [1, 3])
}

func T5() throws {
    let inf = Double.infinity
    let floor = Cut.floorRatio
    expect(abs(floor - 2e-6) <= 1e-20)
    func cut(_ a: Double) -> Cut { Cut(columns: [0, 1], coefficients: [1, a], atLeast: 1, family: .knapsackCover) }
    func cleaned(_ a: Double, in l: Double, _ u: Double, at x1: Double) -> Cut? {
        cut(a).clean(against: box(xl: [0, l], xu: [10, u]), minEfficacy: noLimit, at: [0, x1])
    }
    let small = 1e-9
    let raised = try req(cleaned(small, in: 0, 10, at: 0))
    expect(raised.columns == [0, 1] && raised.coefficients == [1, floor] && raised.lower == 1)
    let dropped = try req(cleaned(small, in: 0, 10, at: 10))
    expect(dropped.columns == [0] && dropped.coefficients == [1])
    expect(dropped.lower == Cut.loweredBound(1, dropping: small, at: 10))
    let rounded = (1.0).addingProduct(-small, 10)
    expect(rounded == 1 - small * 10 && dropped.lower <= rounded && dropped.lower >= rounded.nextDown)
    expect(cleaned(small, in: 0, 10, at: 0.004)?.coefficients == [1, floor])
    expect(cleaned(small, in: 0, 10, at: 0.006)?.coefficients == [1])
    expect(cleaned(floor / 2, in: 0, 10, at: 5)?.coefficients == [1])
    for x1 in [0.0, 10, 1e6] {
        let onlyRaised = try req(cleaned(small, in: 0, inf, at: x1))
        expect(onlyRaised.coefficients == [1, floor] && onlyRaised.lower == 1)
    }
    for x1 in [10.0, 0, -1e6] {
        let onlyDropped = try req(cleaned(small, in: -inf, 10, at: x1))
        expect(onlyDropped.coefficients == [1] && onlyDropped.lower == dropped.lower)
    }
    let about = try req(cleaned(small, in: -5, inf, at: 0))
    expect(about.coefficients == [1, floor])
    let fallen = 1 - 5 * (2e-6 - 1e-9)
    expect(abs(about.lower - fallen) <= 1e-12 * fallen && about.lower < 1)
    expect(cleaned(small, in: -inf, inf, at: 0) == nil)
    let mirroredRaised = try req(cleaned(-small, in: -10, 0, at: 0))
    expect(mirroredRaised.coefficients == [1, -floor] && mirroredRaised.lower == 1)
    let mirroredDropped = try req(cleaned(-small, in: -10, 0, at: -10))
    expect(mirroredDropped.coefficients == [1] && mirroredDropped.lower == dropped.lower)
    expect(cleaned(-small, in: -10, 0, at: -0.004)?.coefficients == [1, -floor])
    expect(cleaned(-small, in: -10, 0, at: -0.006)?.coefficients == [1])
    expect(cleaned(-floor / 2, in: -10, 0, at: -5)?.coefficients == [1])
    for x1 in [0.0, -10, -1e6] {
        let onlyRaised = try req(cleaned(-small, in: -inf, 0, at: x1))
        expect(onlyRaised.coefficients == [1, -floor] && onlyRaised.lower == 1)
    }
    for x1 in [-10.0, 0, 1e6] {
        let onlyDropped = try req(cleaned(-small, in: -10, inf, at: x1))
        expect(onlyDropped.coefficients == [1] && onlyDropped.lower == dropped.lower)
    }
    let mirroredAbout = try req(cleaned(-small, in: -inf, 5, at: 0))
    expect(mirroredAbout.coefficients == [1, -floor] && mirroredAbout.lower == about.lower)
    expect(cleaned(-small, in: -inf, inf, at: 0) == nil)
    let onceRejected = try req(cut(1e-8).clean(against: box(xl: [0, 0], xu: [10, 10]), minEfficacy: minEfficacy, at: [0, 0]))
    expect(onceRejected.coefficients == [1, floor] && onceRejected.lower == 1)
    expect(cut(1e-8).clean(against: box(xl: [0, 0], xu: [10, 10]), minEfficacy: minEfficacy, at: [0, 10])?.columns == [0])
    let pairs: [(Double, Double)] = [(0, 10), (0, inf), (-inf, 10), (-5, inf), (-inf, 5), (-10, 0), (-10, inf), (-inf, 0)]
    var compared = 0
    for a in [small, -small, 1e-8, -1e-8, floor / 2, -floor / 2, floor.nextDown] {
        for (l, u) in pairs {
            let (low, high) = (l.isFinite ? l : -1e6, u.isFinite ? u : 1e6)
            for x1 in [low, high, low + 0.004 * (high - low), (low + high) / 2] {
                let before = cut(a)
                let after = try req(cleaned(a, in: l, u, at: x1))
                let grid = (0...8).map { low + Double($0) / 8 * (high - low) } + [x1]
                for x0 in [0.0, 0.5, 1, 2, 10] {
                    for other in grid where before.violation(at: [x0, other]) <= 0 {
                        compared += 1
                        expect(after.violation(at: [x0, other]) <= 0)
                    }
                }
            }
        }
    }
    expect(compared > 2000)
}

func T6() throws {
    let floor = Cut.floorRatio * 0x1p20
    let lp = box(xl: [0, -4], xu: [1, .infinity])
    let cut = Cut(columns: [0, 1], coefficients: [0x1p20, 0x1p-8], atLeast: 16, family: .knapsackCover)
    let cleaned = try req(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0]))
    expect(cleaned.coefficients == [0x1p20, floor]); expect(cleaned.lower == 16 - 4 * floor + 0x1p-6)
    let mirrored = Cut(columns: [0, 1], coefficients: [0x1p20, -0x1p-8], atLeast: 16, family: .knapsackCover)
    let above = box(xl: [0, -.infinity], xu: [1, 4])
    let cm = try req(mirrored.clean(against: above, minEfficacy: noLimit, at: [0, 0]))
    expect(cm.coefficients == [0x1p20, -floor] && cm.lower == cleaned.lower)
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next() -> Double { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(state >> 11) * 0x1p-53 }
    let half = Cut.floorRatio / 2
    for _ in 0..<400 {
        let lower = (next() - 0.5) * 20
        let bound = (next() - 0.5) * 200
        let isPositive = next() < 0.5
        let lp = isPositive ? box(xl: [0, bound], xu: [1, .infinity]) : box(xl: [0, -.infinity], xu: [1, bound])
        let a = isPositive ? half : -half
        let cut = Cut(columns: [0, 1], coefficients: [1, a], atLeast: lower, family: .knapsackCover)
        let c = try req(cut.clean(against: lp, minEfficacy: noLimit, at: [0, bound]))
        expect(c.coefficients == [1, 2 * a])
        expect((c.lower - lower).addingProduct(-a, bound) <= 0)
        let nearest = lower.addingProduct(a, bound)
        expect(c.lower >= nearest - 4 * nearest.ulp)
    }
}

func T7() throws {
    let inf = Double.infinity
    let floor = Cut.floorRatio
    let lp = box(xl: [0, 0], xu: [10, inf])
    let cut = Cut(columns: [0, 1], coefficients: [1, 1e-9], atLeast: 1, family: .knapsackCover)
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 10])?.coefficients == [1, floor])
    let dropped = try req(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 10], upper: [10, 10]))
    expect(dropped.coefficients == [1] && dropped.lower == Cut.loweredBound(1, dropping: 1e-9, at: 10))
    let about = try req(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, -5]))
    expect(about.coefficients == [1, floor] && about.lower < 1 && abs(about.lower - (1 - 5 * (2e-6 - 1e-9))) <= 1e-12)
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, -inf], upper: [10, inf]) == nil)
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, .nan]) == nil)
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [0, .nan], upper: [10, 10])?.coefficients == [1])
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [0, 0], upper: [10, .nan])?.coefficients == [1, floor])
    let kept = Cut(columns: [0, 1], coefficients: [1, 1], atLeast: 1, family: .knapsackCover)
    expect(kept.clean(against: lp, minEfficacy: noLimit, at: [0, 0], lower: [.nan, -inf], upper: [.nan, inf])?.columns == [0, 1])
}

func T8() throws {
    let inf = Double.infinity
    let lp = unitBox(3)
    let free = box(xl: [0, -inf, 0], xu: [1, inf, 1])
    let origin: [Double] = [0, 0, 0]
    let wide = Cut(columns: [0, 1], coefficients: [1e6, 1], atLeast: 1e6, family: .knapsackCover)
    expect(wide.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
    let wider = Cut(columns: [0, 1], coefficients: [(1e6).nextUp, 1], atLeast: 1e6, family: .knapsackCover)
    expect(wider.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
    let signed = Cut(columns: [0, 1, 2], coefficients: [-3, 2, 3.1e6], atLeast: 1e6, family: .gomory)
    expect(signed.clean(against: free, minEfficacy: minEfficacy, at: origin) == nil)
    let repaired = try req(wide.clean(against: lp, minEfficacy: minEfficacy, at: origin))
    expect(repaired.columns == [0, 1] && repaired.coefficients == [1e6, Cut.floorRatio * 1e6])
    expect(repaired.lower == 1e6)
    let both = try req(signed.clean(against: lp, minEfficacy: minEfficacy, at: origin))
    expect(both.columns == [1, 2] && both.coefficients == [Cut.floorRatio * 3.1e6, 3.1e6])
    let inside = Cut(columns: [0, 1], coefficients: [4e5, 1], atLeast: 4e5, family: .knapsackCover)
    let kept = try req(inside.clean(against: free, minEfficacy: minEfficacy, at: origin))
    expect(kept.columns == [0, 1] && kept.coefficients == [4e5, 1] && kept.lower == 4e5)
    var state: UInt64 = 0x9E37_79B9_7F4A_7C15
    func next() -> Double { state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(state >> 11) * 0x1p-53 }
    var returned = 0
    for scale in [1.0, 1e-300, 0x1p-1040, 0x1p-1060, 5e-324] {
        for _ in 0..<200 {
            let coefficients = (0..<3).map { _ in (next() < 0.5 ? -1.0 : 1.0) * scale * Double(sign: .plus, exponent: Int(47 * next()), significand: 1 + next()) }
            let cut = Cut(columns: [0, 1, 2], coefficients: coefficients, atLeast: 0, family: .knapsackCover)
            guard let cleaned = cut.clean(against: lp, minEfficacy: noLimit, at: [next(), next(), next()]) else { continue }
            returned += 1
            let magnitudes = cleaned.coefficients.map(abs)
            let (largest, smallest) = (magnitudes.max()!, magnitudes.min()!)
            expect(largest / smallest <= Cut.maxDynamism)
            expect(smallest >= Cut.floorRatio * largest)
        }
    }
    expect(returned > 900)
}

func T10() throws {
    let lp = unitBox(2)
    let cut = Cut(columns: [0, 1], coefficients: [3, 4], atLeast: 10, family: .knapsackCover)
    expect(cut.clean(against: lp, minEfficacy: 0.61, at: [1, 1]) == nil)
    let kept = try req(cut.clean(against: lp, minEfficacy: 0.59, at: [1, 1]))
    expect(kept.columns == [0, 1] && kept.coefficients == [3, 4] && kept.lower == 10)
    let wide = box(xl: [0, 0], xu: [1, 1e13])
    var weak = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .knapsackCover)
    weak.setEfficacy(at: [0.5, 1e6])
    expect(abs(weak.efficacy - 0.5) <= 1e-6)
    expect(weak.clean(against: wide, minEfficacy: minEfficacy, at: [0.5, 1e6]) == nil)
    expect(weak.clean(against: lp, minEfficacy: minEfficacy, at: [0.5, 1])?.columns == [0])
}

func T11() throws {
    let lp = unitBox(2)
    let origin: [Double] = [0, 0]
    func cleaned(_ c: [Double], atLeast lower: Double) -> Cut? {
        Cut(columns: [0, 1], coefficients: c, atLeast: lower, family: .knapsackCover).clean(against: lp, minEfficacy: noLimit, at: origin)
    }
    expect(cleaned([1, 2], atLeast: 1) != nil)
    expect(cleaned([1, .nan], atLeast: 1) == nil); expect(cleaned([.infinity, 1], atLeast: 1) == nil)
    let cut = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
    expect(cut.clean(against: lp, minEfficacy: noLimit, at: [.nan, 0]) == nil)
    expect(cleaned([0, 0], atLeast: 1) == nil)
    var zeros = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
    zeros.coefficients = [0, 0]
    expect(zeros.clean(against: lp, minEfficacy: noLimit, at: origin) == nil)
    let free = box(xl: [-.infinity, 0], xu: [.infinity, 1])
    var zero = Cut(columns: [0, 1], coefficients: [1, 2], atLeast: 1, family: .knapsackCover)
    zero.coefficients[0] = 0
    expect(zero.clean(against: free, minEfficacy: noLimit, at: origin)?.columns == [1])
}

func T12() throws {
    let lp = box(xl: [0, 0, 0], xu: [5, 5, 8])
    func cleaned(_ c: [Double], atLeast lower: Double, at x: [Double]) throws -> (gomory: Cut, cover: Cut) {
        let columns = (0..<Int32(c.count)).map { $0 }
        let g = Cut(columns: columns, coefficients: c, atLeast: lower, family: .gomory)
        let k = Cut(columns: columns, coefficients: c, atLeast: lower, family: .knapsackCover)
        return (try req(g.clean(against: lp, minEfficacy: minEfficacy, at: x)), try req(k.clean(against: lp, minEfficacy: minEfficacy, at: x)))
    }
    let dropped = try cleaned([3, 4, 0x1p-50], atLeast: 10, at: [1, 1, 8])
    let moved = 10 - 0x1p-47
    expect(dropped.cover.lower == moved)
    expect(dropped.gomory.lower == moved - 1e-9 * (1 + moved))
    expect(dropped.gomory.columns == [0, 1])
}

// The three findings: true = passes (the finding's expectation holds).
func F1() -> Bool {
    let lp = box(xl: [0, 0], xu: [10, .infinity])
    let cut = Cut(columns: [0, 1], coefficients: [1, 1e-16], atLeast: 1, family: .gomory)
    return (cut.clean(against: lp, minEfficacy: minEfficacy, at: [0, 1e6])?.violation(at: [0, 1e6]) ?? -.infinity) > 0
}
func F2() -> Bool {
    let lp = box(xl: [0, 0], xu: [10, .infinity])
    let cut = Cut(columns: [0, 1], coefficients: [1, -1e-6], atLeast: 1, family: .gomory)
    return (cut.clean(against: lp, minEfficacy: minEfficacy, at: [2.5, 2e6])?.violation(at: [2.5, 2e6]) ?? -.infinity) > 0
}
func F3() -> Bool {
    let lp = box(xl: [0, 0], xu: [1, 1e13])
    let cut = Cut(columns: [0, 1], coefficients: [1, 1e-13], atLeast: 1, family: .gomory)
    return (cut.clean(against: lp, minEfficacy: minEfficacy, at: [0.5, 1e6])?.violation(at: [0.5, 1e6]) ?? -.infinity) > 0
}

let tests: [(String, () throws -> Void)] = [("T1", T1), ("T2", T2), ("T3", T3), ("T4", T4), ("T5", T5), ("T6", T6), ("T7", T7), ("T8", T8), ("T10", T10), ("T11", T11), ("T12", T12)]
let mutants = CommandLine.arguments.count > 1 ? CommandLine.arguments[1...].map { Int($0)! } : Array(0...35)
for m in mutants {
    MUT = m; failures = [:]
    for (name, t) in tests { current = name; do { try t() } catch {} }
    let killed = failures.isEmpty ? "SURVIVES" : "killed by " + failures.keys.sorted().map { "\($0)(\(failures[$0]!))" }.joined(separator: " ")
    print("M\(m): \(killed)   findings: \(F1()) \(F2()) \(F3())")
}
