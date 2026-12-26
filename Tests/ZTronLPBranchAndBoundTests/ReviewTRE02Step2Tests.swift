import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// Review of step TRE-02.2 (`DualProofRow`, `fromRay(_:lp:)`), 2026-12-22.

/// A sum of products of doubles without any rounding: a fixed-point number over the whole
/// range of a product of two doubles, in limbs of 32 bits.
private struct ExactSum {
    static let offset = 2240
    private var limbs = [Int64](repeating: 0, count: 140)

    private static func split(_ d: Double) -> (UInt64, Int) {
        let raw = Int(d.exponentBitPattern)
        return raw == 0
            ? (d.significandBitPattern, -1074) : (d.significandBitPattern | (1 << 52), raw - 1075)
    }

    mutating func add(_ a: Double, _ b: Double = 1) {
        precondition(a.isFinite && b.isFinite)
        let (ma, ea) = Self.split(a)
        let (mb, eb) = Self.split(b)
        let negative = (a.sign == .minus) != (b.sign == .minus)
        let product = ma.multipliedFullWidth(by: mb)
        let position = ea + eb + Self.offset
        let shift = UInt64(position % 32)
        var k = position / 32
        var carry: UInt64 = 0
        for word in [product.low & 0xFFFF_FFFF, product.low >> 32, product.high & 0xFFFF_FFFF, product.high >> 32, 0] {
            let shifted = (word << shift) | carry
            carry = shifted >> 32
            limbs[k] += negative ? -Int64(shifted & 0xFFFF_FFFF) : Int64(shifted & 0xFFFF_FFFF)
            k += 1
        }
    }

    /// The sum, rounded (to about one unit in the last place) after it was made.
    var value: Double {
        var digits = limbs
        func normalize(_ digits: inout [Int64]) {
            for k in 0..<(digits.count - 1) {
                let low = digits[k] & 0xFFFF_FFFF
                digits[k + 1] += (digits[k] - low) >> 32
                digits[k] = low
            }
        }
        normalize(&digits)
        var sign = 1.0
        if digits[digits.count - 1] < 0 {
            sign = -1
            digits = digits.map { -$0 }
            normalize(&digits)
        }
        guard let top = digits.lastIndex(where: { $0 != 0 }) else { return 0 }
        var total = 0.0
        for k in stride(from: max(0, top - 3), through: top, by: 1) {
            total += scalbn(Double(digits[k]), 32 * k - Self.offset)
        }
        return sign * total
    }
}

private enum Review {
    static let inf = Double.infinity

    /// The rule of the step, written a second time: which multipliers count (`nil`: the row
    /// has to be refused).
    static func used(_ y: [Double], _ lp: CompiledLP) -> [Double]? {
        let largest = y.map { abs($0) }.max() ?? 0
        var kept = y
        for i in y.indices where y[i] != 0 {
            let bound = y[i] > 0 ? lp.rl[i] : lp.ru[i]
            if abs(bound) == inf {
                if abs(y[i]) > 1e-9 * largest { return nil }
                kept[i] = 0
            }
        }
        return kept
    }

    /// Coefficients and constant of the row of `y` (already zeroed), without rounding error
    /// but the last.
    static func exact(_ y: [Double], _ lp: CompiledLP) -> (p: [Double], rho: Double) {
        var rho = ExactSum()
        for i in y.indices where y[i] != 0 { rho.add(y[i], y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
        let p = (0..<lp.n).map { j -> Double in
            var sum = ExactSum()
            for q in lp.a.colStart[j]..<lp.a.colStart[j + 1] { sum.add(lp.a.values[q], y[Int(lp.a.rowIndex[q])]) }
            return sum.value
        }
        return (p, rho.value)
    }

    /// `constant − Σ coefficients·x` of the stored doubles, exact.
    static func miss(_ row: DualProofRow, at x: [Double]) -> Double {
        var sum = ExactSum()
        sum.add(row.constant)
        for t in row.columns.indices { sum.add(-row.coefficients[t], x[Int(row.columns[t])]) }
        return sum.value
    }

    /// 1e-9·(1 + |ρ| + Σ|p_j·x_j|).
    static func allowance(_ row: DualProofRow, at x: [Double]) -> Double {
        var size = 1 + abs(row.constant)
        for t in row.columns.indices { size += abs(row.coefficients[t] * x[Int(row.columns[t])]) }
        return 1e-9 * size
    }

    /// A pure integer model with a planted point: 4 or 5 columns with bounds of both signs, 3
    /// to 6 rows with whole coefficients, each an equation, a ≥, a ≤, a ranged or a free row.
    static func model(_ rng: inout SeededGenerator) -> CompiledLP {
        let n = rng.integer(in: 4...5)
        let m = rng.integer(in: 3...6)
        let xl = (0..<n).map { _ in Double(rng.integer(in: -2...0)) }
        let xu = xl.map { $0 + Double(rng.integer(in: 1...3)) }
        let planted = (0..<n).map { Double(rng.integer(in: Int(xl[$0])...Int(xu[$0]))) }
        var rows: [(entries: [(Int, Double)], lower: Double, upper: Double)] = []
        for _ in 0..<m {
            var entries: [(Int, Double)] = []
            var activity = 0.0
            for j in 0..<n where rng.chance(0.7) {
                let drawn = Double(rng.integer(in: -9...9))
                if drawn == 0 { continue }
                entries.append((j, drawn))
                activity += drawn * planted[j]
            }
            let below = Double(rng.integer(in: 0...3))
            let above = Double(rng.integer(in: 0...3))
            switch rng.integer(in: 0...9) {
            case 0...1: rows.append((entries, activity, activity))
            case 2...4: rows.append((entries, activity - below, inf))
            case 5...7: rows.append((entries, -inf, activity + above))
            case 8: rows.append((entries, activity - below, activity + above + 1))
            default: rows.append((entries, -inf, inf))
            }
        }
        return NodePropagationTests.problem(
            c: [Double](repeating: 0, count: n), xl: xl, xu: xu, integers: (0..<n).map { Int32($0) }, rows: rows)
    }

    /// Multipliers of kind `kind`: 0 dense, 1 sparse, 2 huge, 3 tiny, 4 over 12 decades, 5 over
    /// 40 decades. On a row bound that is not there: mostly turned to the side that is, at
    /// times 1e-12 of the largest (negligible), at times left as drawn.
    static func multipliers(_ kind: Int, _ lp: CompiledLP, _ rng: inout SeededGenerator) -> [Double] {
        var y = (0..<lp.m).map { _ -> Double in
            let sign = rng.chance(0.5) ? 1.0 : -1.0
            let size = rng.uniform(in: 0.1...3)
            switch kind {
            case 0: return sign * size
            case 1: return rng.chance(0.4) ? sign * size : 0
            case 2: return sign * size * 1e14
            case 3: return sign * size * 1e-13
            case 4: return sign * pow(10, rng.uniform(in: -6...6))
            default: return sign * pow(10, rng.uniform(in: -20...20))
            }
        }
        let largest = y.map { abs($0) }.max() ?? 0
        let leave = rng.chance(0.1)
        for i in y.indices where y[i] != 0 && !leave {
            if abs(y[i] > 0 ? lp.rl[i] : lp.ru[i]) != inf { continue }
            if rng.chance(0.2) || (lp.rl[i] == -inf && lp.ru[i] == inf) {
                y[i] = (y[i] > 0 ? 1e-12 : -1e-12) * largest
            } else {
                y[i] = -y[i]
            }
        }
        return y
    }
}

/// One failing test for each finding.
@Suite struct ReviewTRE02Step2FindingTests {
    /// **Finding 1 (medium).** `fromRay`'s comment: the row holds at every point that satisfies
    /// the rows "for any `y` for which it exists", and "the stored row is the exact one up to
    /// about one unit in the last place of each number". The compensated sum loses what is
    /// below 2^-106 of its largest term, in the coefficients and in the constant each its own
    /// amount. Five equations x = 3 and w ≥ 1, multipliers (2^106, 2^53, −1.5, −2^53, −2^106,
    /// 2^17): the exact row is −1.5x + 2^17·w ≥ 2^17 − 4.5; stored is −2x + … ≥ 2^17 − 4, which
    /// the feasible point (3, 1) misses by 2. `farkasCheck` certifies the ray at the node
    /// w = 0, so step 6's check would let it through. No engine's ray was seen to come near
    /// such a span (32 decades).
    /// What should hold: a row that holds at the point, or no row.
    @Test func theRowOfAnyMultipliersHoldsAtAFeasiblePointWhateverTheirSpan() {
        let x3: (entries: [(Int, Double)], lower: Double, upper: Double) = ([(0, 1)], 3, 3)
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [10, 1], integers: [0, 1],
            rows: [x3, x3, x3, x3, x3, ([(1, 1)], 1, Double.infinity)])
        let y = [0x1p106, 0x1p53, -1.5, -0x1p53, -0x1p106, 0x1p17]
        let node = lp.applying([BoundChange(column: 1, lower: 0, upper: 0)])
        print("REVIEW|span: check \(node.farkasCheck(y)), certifies \(node.farkasCheck(y).certifies)")
        let row = DualProofRow.fromRay(y, lp: lp)
        print("REVIEW|span: row \(String(describing: row)), exact \(Review.exact(y, lp))")
        let miss = row.map { Review.miss($0, at: [3, 1]) } ?? 0
        let allowance = row.map { Review.allowance($0, at: [3, 1]) } ?? 0
        #expect(miss <= allowance, "the feasible point (3, 1) misses the row by \(miss), allowed \(allowance)")
    }

    /// **Finding 2 (low).** The comment of `fromRay` names two theorems of `DualProofs.lean`
    /// that the file does not have: `R3_with_cuts` and `R3b`. The one meant is `R3b_with_cuts`
    /// (and `R3b_rho_without_cut_cuts_a_point`, `R3b_cut_multiplier_instance`).
    @Test func theCommentOfFromRayNamesTheoremsThatExist() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/DualProofPool.swift"), encoding: .utf8)
        #expect(!text.contains("`R3_with_cuts`") && !text.contains("(`R3b`:"))
    }
}

/// What was checked and found right.
@Suite struct ReviewTRE02Step2ConfirmationTests {
    static let inf = Double.infinity

    /// The specification's example by hand, and each multiplier alone.
    @Test func theExampleByHand() {
        let lp = DualProofTests.twoRows()
        #expect(DualProofRow.fromRay([1, -0.5], lp: lp)
            == DualProofRow(columns: [0, 1], coefficients: [0.5, 1.5], constant: 2.5, usesCutoff: false, lastActive: 0))
        #expect(DualProofRow.fromRay([1, 0], lp: lp)
            == DualProofRow(columns: [0, 1], coefficients: [1, 1], constant: 3, usesCutoff: false, lastActive: 0))
        #expect(DualProofRow.fromRay([0, -1], lp: lp)
            == DualProofRow(columns: [0, 1], coefficients: [-1, 1], constant: -1, usesCutoff: false, lastActive: 0))
        #expect(DualProofRow.fromRay([-1, 0], lp: lp) == nil)
        #expect(DualProofRow.fromRay([0, 1], lp: lp) == nil)
        #expect(DualProofRow.fromRay([0, 0], lp: lp)
            == DualProofRow(columns: [], coefficients: [], constant: 0, usesCutoff: false, lastActive: 0))
    }

    /// `R1_row` by enumeration: 300 models with equations, ≥, ≤, ranged and free rows, six
    /// kinds of multipliers each. The row is refused exactly when a multiplier that is not
    /// negligible stands on a missing bound; otherwise it holds at every feasible point, its
    /// numbers are the exact ones of the zeroed multipliers to a few units in the last place,
    /// and its form is right.
    @Test func theRowOfAnyMultipliersHoldsOnThreeHundredModels() {
        var rng = SeededGenerator(seed: 20_261_222)
        var (rows, refused, zeroed, pointsSeen, wrongRefusals, badForm, missed) = (0, 0, 0, 0, 0, 0, 0)
        var (worstMiss, worstUlps, withoutPoints) = (-Self.inf, 0.0, 0)
        for _ in 0..<300 {
            let lp = Review.model(&rng)
            guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else {
                withoutPoints += 1
                continue
            }
            pointsSeen += points.count
            for kind in 0..<6 {
                let y = Review.multipliers(kind, lp, &rng)
                let used = Review.used(y, lp)
                let row = DualProofRow.fromRay(y, lp: lp)
                if (used == nil) != (row == nil) { wrongRefusals += 1 }
                guard let used, let row else {
                    refused += 1
                    continue
                }
                rows += 1
                if used != y { zeroed += 1 }
                let exact = Review.exact(used, lp)
                var dense = [Double](repeating: 0, count: lp.n)
                for t in row.columns.indices { dense[Int(row.columns[t])] = row.coefficients[t] }
                for (got, want) in zip(dense + [row.constant], exact.p + [exact.rho]) where got != want {
                    worstUlps = max(worstUlps, abs(got - want) / want.ulp)
                }
                if row.columns != row.columns.sorted() || Set(row.columns).count != row.columns.count
                    || row.coefficients.contains(0) || row.coefficients.count != row.columns.count
                    || row.usesCutoff || row.lastActive != 0
                { badForm += 1 }
                for x in points {
                    let relative = (row.constant - row.activity(at: x)) / Review.allowance(row, at: x)
                    worstMiss = max(worstMiss, relative)
                    if relative > 1 { missed += 1 }
                }
            }
        }
        print("REVIEW|300 models: \(pointsSeen) points, \(rows) rows (\(zeroed) with a zeroed multiplier), \(refused) refused, "
            + "worst miss \(worstMiss) of the allowance, worst \(worstUlps) ulps")
        #expect(withoutPoints == 0 && rows > 1_000 && refused > 50 && zeroed > 200)
        #expect(wrongRefusals == 0 && badForm == 0 && missed == 0, "\(wrongRefusals), \(badForm), \(missed)")
        #expect(worstUlps <= 2, "\(worstUlps)")
    }

    /// The rounding of the constant: 2,000 cases of whole row bounds up to 1e6 with 20 rows and
    /// multipliers over 12 decades, half of them with pairs that cancel but for a few digits.
    /// Largest `ρ_computed − ρ_exact` against the relaxation of step 3, 1e-9·(1 + |ρ|).
    @Test func theConstantIsFarInsideTheRelaxation() {
        var rng = SeededGenerator(seed: 7)
        var (worst, worstShare, worstCancellation, worstPlain) = (0.0, 0.0, 0.0, 0.0)
        for index in 0..<2_000 {
            var bounds: [Double] = []
            var y: [Double] = []
            for _ in 0..<10 {
                let b = Double(rng.integer(in: -1_000_000...1_000_000))
                let v = pow(10, rng.uniform(in: -6...6)) * (rng.chance(0.5) ? 1 : -1)
                bounds.append(b)
                y.append(v)
                if index % 2 == 0 {
                    bounds.append(b)
                    y.append(-v * (1 + (rng.chance(0.5) ? 0 : 1e-13)))
                } else {
                    bounds.append(Double(rng.integer(in: -1_000_000...1_000_000)))
                    y.append(pow(10, rng.uniform(in: -6...6)))
                }
            }
            let lp = NodePropagationTests.problem(
                c: [0], xl: [0], xu: [1], integers: [0], rows: bounds.map { ([(0, 1)], $0, $0) })
            guard let row = DualProofRow.fromRay(y, lp: lp) else {
                Issue.record("no row")
                return
            }
            var difference = ExactSum()
            difference.add(row.constant)
            for i in y.indices { difference.add(-y[i], bounds[i]) }
            let error = difference.value
            worst = max(worst, error)
            worstShare = max(worstShare, abs(error) / (1e-9 * (1 + abs(row.constant))))
            let size = zip(y, bounds).reduce(0) { $0 + abs($1.0 * $1.1) }
            worstCancellation = max(worstCancellation, size / max(abs(row.constant), 1e-9))
            let plain = zip(y, bounds).reduce(0) { $0 + $1.0 * $1.1 }
            worstPlain = max(worstPlain, abs(plain - row.constant) / (1e-9 * (1 + abs(row.constant))))
        }
        print("REVIEW|constant: worst computed − exact \(worst), worst share of the relaxation \(worstShare), "
            + "worst cancellation \(worstCancellation), a plain sum's share \(worstPlain)")
        #expect(worstShare <= 1e-6)
        // The compensation is of use: a plain sum passes the relaxation here.
        #expect(worstPlain > 1)
    }

    /// Kills "plain sums": the constant and a coefficient after a cancellation of 16 digits.
    @Test func bothSumsAreCompensated() {
        let one: (Double) -> (entries: [(Int, Double)], lower: Double, upper: Double) = { ([(0, $0)], $0, $0) }
        let lp = NodePropagationTests.problem(c: [0], xl: [0], xu: [4], integers: [0], rows: [one(1), one(1), one(1)])
        let row = DualProofRow.fromRay([1e16, 1, -1e16], lp: lp)
        #expect(row?.coefficients == [1] && row?.constant == 1, "\(String(describing: row))")
    }

    /// "Negligible" is relative to the largest multiplier, 1e-9 of it, the threshold itself
    /// included, whatever the scale of the ray; above it the row is refused, at any scale.
    @Test func negligibleIsRelativeAndTheThresholdIsIncluded() {
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [4, 4], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], 3, Self.inf), ([(0, 1)], -Self.inf, 7), ([(1, 1)], -Self.inf, Self.inf)])
        for scale in [1.0, 1e-12, 1e12, 0x1p-900] {
            let plain = DualProofRow.fromRay([scale, 0, 0], lp: lp)
            #expect(plain?.coefficients == [scale, scale] && plain?.constant == 3 * scale)
            let threshold = 1e-9 * scale
            #expect(DualProofRow.fromRay([scale, threshold, 0], lp: lp) == plain, "\(scale)")
            #expect(DualProofRow.fromRay([scale, threshold.nextUp, 0], lp: lp) == nil, "\(scale)")
            // A free row takes no multiplier of either sign.
            #expect(DualProofRow.fromRay([scale, 0, threshold], lp: lp) == plain, "\(scale)")
            #expect(DualProofRow.fromRay([scale, 0, -threshold], lp: lp) == plain, "\(scale)")
            #expect(DualProofRow.fromRay([scale, 0, -2 * threshold], lp: lp) == nil, "\(scale)")
        }
        // The largest multiplier is itself on the missing bound.
        #expect(DualProofRow.fromRay([1e-12, 1, 0], lp: lp) == nil)
    }

    /// A ranged row and an equation: a positive multiplier reads the lower bound and a
    /// negative one the upper, also where both are there. A tiny multiplier on a bound that
    /// exists stays, in both.
    @Test func aRangedRowIsReadAtTheSideOfTheSign() {
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [4, 4], integers: [0, 1],
            rows: [([(0, 1), (1, 1)], 2, 5), ([(0, 1), (1, -1)], 1, 1)])
        #expect(DualProofRow.fromRay([2, 0], lp: lp)?.constant == 4)
        #expect(DualProofRow.fromRay([-2, 0], lp: lp)?.constant == -10)
        #expect(DualProofRow.fromRay([0, 3], lp: lp)?.constant == 3)
        #expect(DualProofRow.fromRay([0, -3], lp: lp)?.constant == -3)
        let tiny = DualProofRow.fromRay([1, 0x1p-40], lp: lp)
        #expect(tiny?.constant == 2 + 0x1p-40 && tiny?.coefficients == [1 + 0x1p-40, 1 - 0x1p-40])
    }

    /// No coefficient but an exact zero is left out: one that is 1e-13 of the other weighs 1e-3
    /// over a column of width 1e10, and leaving it out without moving the constant cuts.
    @Test func aSmallCoefficientIsStored() {
        let lp = NodePropagationTests.problem(
            c: [0, 0], xl: [0, 0], xu: [4, 1e10], integers: [0, 1], rows: [([(0, 1), (1, 1e-13)], 1, Self.inf)])
        let row = DualProofRow.fromRay([1], lp: lp)
        #expect(row?.columns == [0, 1] && row?.coefficients == [1, 1e-13])
    }

    /// What a missing bound is: ±∞ and nothing else. A bound of ±1e20 or of the largest double
    /// is a number (the readers turn 1e20 into ∞ before a `CompiledLP` exists), and the row
    /// with it is valid; a sum that overflows gives no row, in the constant or a coefficient.
    @Test func largeBoundsAreNumbersAndOverflowRefuses() {
        func lp(_ lower: Double, _ a: Double = 1) -> CompiledLP {
            NodePropagationTests.problem(
                c: [0], xl: [0], xu: [4], integers: [0], rows: [([(0, 1)], 1, Self.inf), ([(0, a)], lower, Self.inf)])
        }
        #expect(DualProofRow.fromRay([1, 1], lp: lp(-1e20))?.constant == -1e20)
        #expect(DualProofRow.fromRay([1, 1], lp: lp(-.greatestFiniteMagnitude))?.constant == -.greatestFiniteMagnitude)
        #expect(DualProofRow.fromRay([1, 2], lp: lp(-.greatestFiniteMagnitude)) == nil)
        #expect(DualProofRow.fromRay([1, 1e200], lp: lp(1, 1e200)) == nil)
        #expect(DualProofRow.fromRay([1, 1], lp: lp(-Self.inf)) == nil)
    }

    @Test func aWrongLengthOrANumberThatIsNoneRefuses() {
        let lp = DualProofTests.twoRows()
        for y in [[], [1], [1, -0.5, 0], [Double.nan, 0], [0, -Self.inf], [Self.inf, 0]] as [[Double]] {
            #expect(DualProofRow.fromRay(y, lp: lp) == nil, "\(y)")
        }
        let none = NodePropagationTests.problem(c: [0], xl: [0], xu: [1], integers: [0], rows: [])
        #expect(DualProofRow.fromRay([], lp: none)?.columns == [])
    }

    /// Rays of the engine: every one-column branch of 40 models that leaves the LP infeasible,
    /// both methods. Each certified ray gives a row; it holds at every enumerated feasible
    /// point, excludes the node's box, and its gap is the check's value.
    @Test func theRowsOfTheEnginesRaysHoldAndCloseTheirNodes() async throws {
        var (rays, certified, noRow, missed, open, gapOff) = (0, 0, 0, 0, 0, 0)
        var (least, greatest, worstUlps) = (Self.inf, 0.0, 0.0)
        for seed in 1...40 {
            let lp = DualProofTests.model(seed)
            guard let points = IntegerEnumeration.feasiblePoints(of: lp) else { continue }
            for method in [Simplex.Method.dual, .primal] {
                let engine = Simplex(method)
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let root = try await engine.solveRoot(&worker, gate: &gate)
                guard case .optimal = root.outcome else { continue }
                for j in 0..<lp.n {
                    for value in [0.0, 3] {
                        let changes = [BoundChange(column: Int32(j), lower: value, upper: value)]
                        let node = try await engine.solveNode(
                            &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
                        guard case .infeasible = node.outcome, let ray = engine.infeasibilityRay(worker) else { continue }
                        rays += 1
                        let box = lp.applying(changes)
                        let check = box.farkasCheck(ray)
                        guard check.certifies else { continue }
                        certified += 1
                        guard let row = DualProofRow.fromRay(ray, lp: lp) else {
                            noRow += 1
                            continue
                        }
                        let size = ray.map { abs($0) }.max() ?? 0
                        (least, greatest) = (min(least, size), max(greatest, size))
                        let gap = row.constant - row.largestActivity(lower: box.xl, upper: box.xu)
                        if gap <= 0 { open += 1 }
                        if abs(gap - check.value) > 1e-9 * max(1, abs(check.value)) { gapOff += 1 }
                        if points.contains(where: { row.constant - row.activity(at: $0) > Review.allowance(row, at: $0) }) {
                            missed += 1
                        }
                        if let used = Review.used(ray, lp) {
                            let exact = Review.exact(used, lp).rho
                            if exact != row.constant { worstUlps = max(worstUlps, abs(row.constant - exact) / exact.ulp) }
                        }
                    }
                }
            }
        }
        print("REVIEW|engine: \(rays) rays, \(certified) certified, largest multiplier \(least) to \(greatest), constant off by \(worstUlps) ulps")
        #expect(certified > 50)
        #expect(noRow == 0 && missed == 0 && open == 0 && gapOff == 0, "\(noRow), \(missed), \(open), \(gapOff)")
    }

    /// With a cut row in the problem (`CutLoop.augmented`, as `BranchAndBound` hands the search
    /// its problem): x + y ≤ 1, y + z ≤ 1, x + z ≤ 1 with the clique cut −x − y − z ≥ −1. At the
    /// node t ≥ 2 of a column with 2t ≤ 2(x + y + z) + 1 the LP without the cut has the point
    /// (½, ½, ½) and the ray leans on the cut. The row holds at every integer point; the ray against the problem without the
    /// cut gives no row.
    @Test func aRayOnACutRowIsReadWithTheCutsRow() async throws {
        let plain = NodePropagationTests.problem(
            c: [0, 0, 0, -1], xl: [0, 0, 0, 0], xu: [1, 1, 1, 3], integers: [0, 1, 2, 3],
            rows: [
                ([(0, 1), (1, 1)], -Self.inf, 1), ([(1, 1), (2, 1)], -Self.inf, 1), ([(0, 1), (2, 1)], -Self.inf, 1),
                ([(0, 2), (1, 2), (2, 2), (3, -2)], -1, Self.inf),
            ])
        let lp = plain.appendingRows([(columns: [0, 1, 2], coefficients: [-1, -1, -1], lower: -1, upper: Self.inf)])
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let changes = [BoundChange(column: 3, lower: 2, upper: 3)]
        let node = try await engine.solveNode(
            &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
        guard case .infeasible = node.outcome, let ray = engine.infeasibilityRay(worker) else {
            Issue.record("the node is \(node.outcome)")
            return
        }
        #expect(ray.count == 5 && abs(ray[4]) > 1e-9, "the premise: the ray leans on the cut: \(ray)")
        #expect(!plain.applying(changes).farkasCheck(Array(ray.prefix(4))).certifies, "the premise: not without it")
        guard let row = DualProofRow.fromRay(ray, lp: lp) else {
            Issue.record("no row")
            return
        }
        let box = lp.applying(changes)
        #expect(row.constant > row.largestActivity(lower: box.xl, upper: box.xu))
        for x in IntegerEnumeration.feasiblePoints(of: plain) ?? [] {
            #expect(row.constant - row.activity(at: x) <= Review.allowance(row, at: x), "\(x)")
        }
        #expect(DualProofRow.fromRay(ray, lp: plain) == nil)
    }

    /// `largestActivity` over boxes with missing bounds is +∞ or a number, never "not a
    /// number", and is the enumerated maximum on a finite box.
    @Test func theLargestActivityIsTheMaximumOverTheBox() {
        let row = DualProofRow(columns: [0, 2], coefficients: [2, -3], constant: 0, usesCutoff: false, lastActive: 0)
        #expect(row.largestActivity(lower: [-1, 9, -2], upper: [4, 9, 5]) == 14)
        #expect(row.largestActivity(lower: [-Self.inf, 0, -2], upper: [Self.inf, 0, Self.inf]) == Self.inf)
        #expect(row.largestActivity(lower: [-Self.inf, 0, -Self.inf], upper: [4, 0, 5]) == Self.inf)
        #expect(row.largestActivity(lower: [-Self.inf, 0, -2], upper: [4, 0, Self.inf]) == 14)
        #expect(row.activity(at: [4, 100, -2]) == 14)
    }

    /// What the author's first finding means at this step, as a number and not as a new
    /// finding. A pure integer model whose optimum (x = 1, w = 0) misses each of three rows by 8e-8,
    /// inside the 1e-7 the incumbent rule admits: the search with `dualProofs` off returns it.
    /// The row of the engine's own ray at the node w ≥ 1, multipliers (16, 16, 16), is missed by
    /// it by the sum, 3.8e-6 or 38 tolerances: read with one tolerance it says x ≤ 1 − 3.9e-5,
    /// for an integer x ≤ 0.
    @Test func theOptimumOfASearchCanMissTheRowOfARayByMoreThanOneTolerance() async throws {
        let s = 1e-3
        let rho = -2 * s + 8e-8
        func model(_ costOfW: Double) -> CompiledLP {
            NodePropagationTests.problem(
            c: [-1, costOfW, 0, 0, 0], xl: [0, 0, 0, 0, 0], xu: [1, 1, 1000, 1000, 1000], integers: [0, 1, 2, 3, 4],
            rows: [
                ([(2, 1), (3, -1), (0, -2 * s)], rho, Self.inf), ([(3, 1), (4, -1), (0, -2 * s)], rho, Self.inf),
                ([(4, 1), (2, -1), (0, -2 * s), (1, -1)], rho, Self.inf),
            ])
        }
        let lp = model(-0.5)
        let optimum = [1.0, 0, 0, 0, 0]
        let admitted = IncumbentRule.admits(optimum, on: lp, feasibility: 1e-7)
        let analysis = try await BranchAndBound(presolve: .boundsOnly, deterministic: true).solve(lp, context: SolveContext())
        // With −300 for the cost of w the search without `dualProofs` misses the same point
        // itself (measured: 0 instead of −1). Printed, not asked for.
        let other = try await BranchAndBound(presolve: .boundsOnly, deterministic: true)
            .solve(model(-300), context: SolveContext())
        print("REVIEW|tolerance: with the cost -300 of w the search returns \(String(describing: other.objectiveValue))")
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let node = try await engine.solveNode(
            &worker, changes: [BoundChange(column: 1, lower: 1, upper: 1)], parent: root.state, cutoff: nil,
            iterationLimit: 1_000, gate: &gate)
        let ray = engine.infeasibilityRay(worker)
        let row = ray.flatMap { DualProofRow.fromRay($0, lp: lp) }
        let miss = row.map { Review.miss($0, at: optimum) } ?? .nan
        let unit = min(1, row?.coefficients.map { abs($0) }.max() ?? 0)
        print("REVIEW|tolerance: admitted \(admitted), search \(analysis.status) \(String(describing: analysis.objectiveValue)), "
            + "node \(node.outcome), ray \(String(describing: ray)), row \(String(describing: row)), miss \(miss), unit \(unit)")
        #expect(admitted && analysis.objectiveValue == -1)
        #expect(miss > 1e-7 * unit + 1e-9 * (1 + abs(row?.constant ?? 0)))
        // The same against a tolerance in the row's largest coefficient, not capped at 1.
        #expect(miss > 1e-7 * (row?.coefficients.map { abs($0) }.max() ?? 0))
    }
}
