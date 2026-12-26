import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the two suites of the review of row TRE-02.3 (`DualProofRow.cleaned`) share.
enum ReviewTRE02Step3 {
    static let inf = Double.infinity

    /// constant − p·x, in twice the working precision: positive when `x` misses the row.
    static func miss(_ row: DualProofRow, at x: [Double]) -> Double {
        var sum = CompensatedSum()
        sum.addProduct(1, row.constant)
        for t in row.columns.indices { sum.addProduct(-row.coefficients[t], x[Int(row.columns[t])]) }
        return sum.value
    }

    /// The ray of the dual simplex for `lp` under `changes`, checked by `farkasCheck`.
    static func ray(_ lp: CompiledLP, _ changes: [[BoundChange]]) async throws -> [(changes: [BoundChange], ray: [Double])] {
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal = root.outcome else { return [] }
        var result: [(changes: [BoundChange], ray: [Double])] = []
        for change in changes {
            let node = try await engine.solveNode(
                &worker, changes: change, parent: root.state, cutoff: nil, iterationLimit: 1_000, gate: &gate)
            guard case .infeasible = node.outcome, let ray = engine.infeasibilityRay(worker),
                lp.applying(change).farkasCheck(ray).certifies
            else { continue }
            result.append((change, ray))
        }
        return result
    }

    /// Whole columns A (0), S (1), B (2) and eight binaries z:
    ///
    ///     A − 8S − w·z ≥ 0,   9S − 5B ≥ 0,   A ≤ 40q + 22,   B ≥ 9q,   w = (3, 5, 2, 9, 9, 9, 5, 2).
    ///
    /// The point A = 40q + 22, S = 5q, B = 9q, z = (0, 0, 1, 1, 1, 0, 0, 1), of weight 22,
    /// satisfies every row with equality in whole numbers; so does each z of that weight.
    static func flow(_ q: Double) -> (lp: CompiledLP, point: [Double]) {
        let w: [Double] = [3, 5, 2, 9, 9, 9, 5, 2]
        let lp = NodePropagationTests.problem(
            c: [0, 0, 0] + w.map { -$0 }, xl: [0, 0, 9 * q] + [Double](repeating: 0, count: 8),
            xu: [40 * q + 22, 5 * q + 100, 9 * q + 100] + [Double](repeating: 1, count: 8),
            integers: (0..<11).map { Int32($0) },
            rows: [
                ([(0, 1), (1, -8)] + w.enumerated().map { (3 + $0.offset, -$0.element) }, 0, inf),
                ([(1, 9), (2, -5)], 0, inf),
            ])
        return (lp, [40 * q + 22, 5 * q, 9 * q, 0, 0, 1, 1, 1, 0, 0, 1])
    }

    /// Model `seed` of a mixed family whose continuous columns have no upper bound, with a
    /// planted feasible point: 6 rows (two equations, two ≥, two ≤), 18 columns.
    static func mixed(_ seed: Int) -> (lp: CompiledLP, point: [Double]) {
        let base = InstanceGenerator.randomMILP(
            rows: 6, columns: 18, seed: UInt64(seed), integerFraction: 0.6, upper: 3, integralData: false)
        var rng = SeededGenerator(seed: UInt64(seed + 999))
        let mask = base.integerMask()
        let point = (0..<base.n).map { _ in Double(rng.integer(in: 0...3)) }
        var activity = [Double](repeating: 0, count: base.m)
        for j in 0..<base.n {
            for p in base.a.range(ofColumn: j) { activity[Int(base.a.rowIndex[p])] += base.a.values[p] * point[j] }
        }
        let rl = (0..<base.m).map { $0 % 3 == 0 ? activity[$0] : $0 % 3 == 1 ? activity[$0] - 1 : -inf }
        let ru = (0..<base.m).map { $0 % 3 == 0 ? activity[$0] : $0 % 3 == 1 ? inf : activity[$0] + 1 }
        let lp = CompiledLP(
            a: base.a, c: base.c, sense: .maximize, xl: base.xl, xu: (0..<base.n).map { mask[$0] ? 3 : inf }, rl: rl,
            ru: ru, integerColumns: base.integerColumns)
        return (lp, point)
    }
}

/// Findings of the review of row TRE-02.3: each test fails on the step as it stands.
@Suite struct ReviewTRE02Step3FindingTests {
    /// The comment of `cleaned` says that the relaxation 1e-9·(1 + |constant|) "pays for the
    /// roundings of the sums that made it", that of `dualProofRelaxation` that it is "far above
    /// one rounding of each". One rounding of a coefficient p_j moves the row by up to
    /// 1.1e-16·|p_j·x_j|, which the constant does not bound: where the large terms cancel the
    /// constant is 0 and the relaxation 1e-9. Here the engine's own ray is (0.25, 2/9), the
    /// coefficient of B is 10/9 rounded and B is 1e10 and 1e11: a point that satisfies every row
    /// exactly, in whole numbers, misses the cleaned row by 4.9e-7 and more, over one
    /// feasibility tolerance (1e-7), the slack the propagation of the row allows it.
    /// What should hold: a feasible point misses the cleaned row by no more than that.
    @Test func theCleanedRowKeepsAnExactlyFeasiblePointOfLargeValues() async throws {
        for q in [1_111_111_111.0, 11_111_111_111] {
            let (lp, point) = ReviewTRE02Step3.flow(q)
            #expect(IncumbentRule.admits(point, on: lp, feasibility: 0), "the premise: feasible with no tolerance at all")
            let ones = (3..<lp.n).map { BoundChange(column: Int32($0), lower: 1, upper: 1) }
            let rays = try await ReviewTRE02Step3.ray(lp, [ones])
            #expect(rays.count == 1, "the premise: the node z = 1 is infeasible with a ray")
            for (_, ray) in rays {
                let row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
                #expect(row != nil, "the premise: the row is kept")
                let miss = row.map { ReviewTRE02Step3.miss($0, at: point) } ?? 0
                #expect(miss <= 1e-7, "q = \(q): missed by \(miss), ray \(ray), constant \(row?.constant ?? .nan)")
            }
        }
    }

    /// The comments of `cleaned` and of its constants name theorems of
    /// `verification/lean/DualProofs.lean`. What should hold: each full name of its section R4
    /// is a theorem of that file. (`R4b`, given there for the missing bound, is in the file the
    /// relaxation; the missing bound is `R4d_missing_bound`.)
    @Test func theTheoremsTheCommentsOfCleanedNameExist() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let proofs = try String(
            contentsOf: root.appendingPathComponent("verification/lean/DualProofs.lean"), encoding: .utf8)
        var unknown: Set<String> = []
        var named = 0
        for file in ["DualProofPool.swift", "Constants.swift"] {
            let text = try String(
                contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/\(file)"), encoding: .utf8)
            for match in text.matches(of: /R4[a-z]?_[A-Za-z_]+/) {
                named += 1
                if !proofs.contains("theorem \(match.output) ") && !proofs.contains("theorem \(match.output)\n") {
                    unknown.insert(String(match.output))
                }
            }
        }
        #expect(named > 0, "the premise: the comments name theorems")
        #expect(unknown.isEmpty, "not in DualProofs.lean: \(unknown.sorted())")
    }
}

/// What the review of row TRE-02.3 checked and found right, and the mutants of `cleaned` that
/// the step's own tests let through.
@Suite struct ReviewTRE02Step3ConfirmationTests {
    static let inf = Double.infinity

    static func relaxed(_ constant: Double) -> Double { constant - 1e-9 * (1 + abs(constant)) }

    /// The four cases by hand, on a column that is not where its term stands in the row: the
    /// term is the third, the column is column 5, and column 2 has other bounds. x_0 + 2x_1 + t·x_5 ≥ 3
    /// with t = ±1e-12 and x_5 in [−2e12, 5e12]: the largest value of the term is 5 for +, 2 for −.
    /// (Reading the bound at the place of the term passes the step's tests.)
    @Test func theBoundReadIsTheColumnsOwnAndTheEndTheSignsOwn() {
        let lower = [0.0, 0, -7e12, 0, 0, -2e12], upper = [4.0, 4, 9e12, 1, 1, 5e12]
        for (a, constant) in [(1e-12, 3.0 - 5), (-1e-12, 3.0 - 2)] {
            let row = DualProofRow(columns: [0, 1, 5], coefficients: [1, 2, a], constant: 3, usesCutoff: false, lastActive: 0)
            let cleaned = row.cleaned(globalLower: lower, globalUpper: upper, n: 6)
            #expect(cleaned?.columns == [0, 1])
            #expect(abs((cleaned?.constant ?? .nan) - Self.relaxed(constant)) <= 1e-14, "\(a): \(String(describing: cleaned))")
        }
        // Both ends below zero and both above: the largest value is then negative, the constant rises.
        for (a, low, high, constant) in [(1e-12, -9e12, -7e12, 3.0 + 7), (-1e-12, 5e12, 7e12, 3.0 + 5)] {
            let row = DualProofRow(columns: [0, 1, 5], coefficients: [1, 2, a], constant: 3, usesCutoff: false, lastActive: 0)
            let cleaned = row.cleaned(
                globalLower: [0, 0, 0, 0, 0, low], globalUpper: [4, 4, 0, 0, 0, high], n: 6)
            #expect(abs((cleaned?.constant ?? .nan) - Self.relaxed(constant)) <= 1e-14, "\(a): \(String(describing: cleaned))")
        }
    }

    /// Validity by enumeration: 2,000 random rows over four whole columns in [0, 3] and two
    /// columns that take four values each, up to 1e13 in absolute value, with terms of 1e-13
    /// to 9e-13 of the largest on those two. The constant is the row's least activity over a
    /// random half of the 4⁶ points (the "feasible" ones), so that one of them is tight. Every
    /// one of them satisfies the cleaned row. The premise has teeth: read at the other end, the
    /// rows would lose points.
    @Test func everyFeasiblePointSatisfiesTheCleanedRow() {
        var rng = SeededGenerator(seed: 23)
        var lost = 0, dropped = 0, lostAtTheOtherEnd = 0, kept = 0
        for _ in 0..<2_000 {
            // Columns 0 … 5 in a random order: the wide ones are anywhere.
            let wide = [rng.integer(in: 0...2), rng.integer(in: 3...5)]
            let offset = wide.map { _ in Double(rng.integer(in: -3...0)) }
            var lower = [Double](repeating: 0, count: 6), upper = [Double](repeating: 3, count: 6)
            var coefficients = (0..<6).map { _ in Double(rng.integer(in: 1...9)) * (rng.chance(0.5) ? 1 : -1) }
            let largest = (0..<6).filter { !wide.contains($0) }.map { abs(coefficients[$0]) }.max() ?? 1
            for (k, j) in wide.enumerated() {
                lower[j] = 1e13 * offset[k] / 3
                upper[j] = 1e13 * (offset[k] + 3) / 3
                coefficients[j] = largest * rng.uniform(in: 1e-13...9e-13) * (rng.chance(0.5) ? 1 : -1)
            }
            var points: [[Double]] = []
            for index in 0..<4096 where rng.chance(0.05) {
                points.append((0..<6).map { j in
                    let digit = Double(index >> (2 * j) & 3)
                    return digit == 3 ? upper[j] : lower[j] + digit * (upper[j] - lower[j]) / 3
                })
            }
            var row = DualProofRow(
                columns: (0..<6).map { Int32($0) }, coefficients: coefficients, constant: 0, usesCutoff: false, lastActive: 0)
            row.constant = points.map { row.activity(at: $0) }.min() ?? 0
            guard let cleaned = row.cleaned(globalLower: lower, globalUpper: upper, n: 6) else { continue }
            kept += 1
            dropped += row.columns.count - cleaned.columns.count
            var other = cleaned
            for j in wide { other.constant += abs(coefficients[j]) * (upper[j] - lower[j]) }
            for point in points {
                if ReviewTRE02Step3.miss(cleaned, at: point) > 0 { lost += 1 }
                if ReviewTRE02Step3.miss(other, at: point) > 1e-3 { lostAtTheOtherEnd += 1 }
            }
        }
        #expect(kept == 2_000 && dropped == 4_000, "\(kept) rows, \(dropped) terms")
        #expect(lost == 0)
        #expect(lostAtTheOtherEnd > 1_000, "\(lostAtTheOtherEnd)")
    }

    /// "Below 1e-12" is of the row's largest coefficient: a row and the same row times 1e6 or
    /// 1e-6 lose the same term. (An absolute 1e-12 passes the step's tests.)
    @Test func theThresholdIsRelativeToTheRowsLargestCoefficient() {
        for scale in [1e-14, 1e-6, 1, 1e6, 1e14] {
            let row = DualProofRow(
                columns: [0, 1, 2], coefficients: [scale, 2 * scale, 1e-13 * scale], constant: 3 * scale, usesCutoff: false,
                lastActive: 0)
            let cleaned = row.cleaned(globalLower: [0, 0, 0], globalUpper: [4, 4, 4], n: 3)
            #expect(cleaned?.columns == [0, 1], "\(scale): \(String(describing: cleaned))")
        }
    }

    /// `usesCutoff` and `lastActive` pass through, as the comment says (a `false` and a 0 in
    /// their place pass the step's tests; the first would turn a row of group TRE-03 that holds
    /// below a cutoff into one that is read as valid everywhere).
    @Test func theMarksPassThrough() {
        let row = DualProofRow(columns: [0], coefficients: [1], constant: 1, usesCutoff: true, lastActive: 17)
        let cleaned = row.cleaned(globalLower: [0], globalUpper: [4], n: 1)
        #expect(cleaned?.usesCutoff == true && cleaned?.lastActive == 17)
    }

    /// The relaxation is taken of the constant after the drop, and the drop is rounded downward
    /// by `Cut.loweredBound`, to the bit.
    @Test func theConstantIsLoweredThenRelaxed() {
        var rng = SeededGenerator(seed: 5)
        var rounded = 0
        for _ in 0..<500 {
            let constant = rng.uniform(in: -10...10), a = rng.uniform(in: 1e-13...9e-13), bound = rng.uniform(in: 1...1e13)
            let row = DualProofRow(columns: [0, 1], coefficients: [1, a], constant: constant, usesCutoff: false, lastActive: 0)
            let cleaned = row.cleaned(globalLower: [0, 0], globalUpper: [4, bound], n: 2)
            let lowered = Cut.loweredBound(constant, dropping: a, at: bound)
            #expect(cleaned?.constant == Self.relaxed(lowered))
            if lowered != constant - a * bound { rounded += 1 }
        }
        #expect(rounded > 100, "the premise: a plain subtraction gives another number (\(rounded) of 500)")
    }

    /// The same model in other units (rows times 1e-6 to 1e6, columns times 1e-6 to 1e3): the
    /// engine's rays come with a largest coefficient of 3 to 6, so that the 1 in
    /// 1e-9·(1 + |constant|), which is absolute, costs the row at most 4e-7 of its bound: the
    /// row x ≤ 0.5 (in the first unit) stays below 0.500001 and still closes x ≥ 0.6.
    @Test func theRelaxationLeavesTheRowItsStrengthInOtherUnits() async throws {
        var rows = 0
        for r in [1e-6, 1e-3, 1, 1e3, 1e6] {
            for k in [1e-6, 1e-3, 1, 1e3] {
                let chain = [(1, 2), (2, 3), (3, 1)].map { pair in
                    (entries: [(pair.0, r * k), (pair.1, -r * k), (0, -2 * r * k)], lower: -r, upper: Self.inf)
                }
                let lp = NodePropagationTests.problem(
                    c: [-k, 0, 0, 0], xl: [0, 0, 0, 0], xu: [1 / k, 1000 / k, 1000 / k, 1000 / k], integers: [0, 1, 2, 3],
                    rows: chain)
                let node = [BoundChange(column: 0, lower: 0.6 / k, upper: 1 / k)]
                for (_, ray) in try await ReviewTRE02Step3.ray(lp, [node]) {
                    let row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
                    #expect(row?.columns == [0], "rows \(r), columns \(k): \(String(describing: row))")
                    let bound = (row?.constant ?? .nan) / (row?.coefficients.first ?? .nan) * k
                    #expect(bound >= 0.5 && bound <= 0.500001, "rows \(r), columns \(k): x ≤ \(bound)")
                    rows += 1
                }
            }
        }
        #expect(rows == 20)
    }

    /// The known refusal (noise on a column without an upper bound) has an alternative that
    /// needs no change of `cleaned`: the bounds the rows imply without any cutoff, which its
    /// comment admits. On 60 mixed models whose continuous columns have no upper bound the
    /// problem's own bounds refuse more than half of the rays; the bounds `LinearPropagator`
    /// derives from the problem keep every one, each row holds at the planted point to 1e-7
    /// and still closes the node it came from.
    @Test func boundsImpliedWithoutACutoffKeepTheRowsTheProblemsOwnRefuse() async throws {
        var rays = 0, refused = 0, rescued = 0, closing = 0, worst = -Self.inf, largestNoise = 0.0
        for seed in 1...60 {
            let (lp, point) = ReviewTRE02Step3.mixed(seed)
            var propagator = LinearPropagator(lp)
            _ = propagator.propagate(workLimit: .max)
            var rng = SeededGenerator(seed: UInt64(seed))
            let nodes = (0..<30).map { _ -> [BoundChange] in
                var changes: [BoundChange] = []
                for column in lp.integerColumns where rng.chance(0.4) {
                    let v = Double(rng.integer(in: 0...3))
                    changes.append(
                        rng.chance(0.5)
                            ? BoundChange(column: column, lower: v, upper: 3) : BoundChange(column: column, lower: 0, upper: v))
                }
                return changes
            }
            for (changes, ray) in try await ReviewTRE02Step3.ray(lp, nodes) {
                guard let raw = DualProofRow.fromRay(ray, lp: lp) else { continue }
                rays += 1
                if raw.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n) != nil { continue }
                refused += 1
                let largest = raw.coefficients.map(abs).max() ?? 1
                for (j, a) in zip(raw.columns, raw.coefficients) where a > 0 && !lp.xu[Int(j)].isFinite {
                    largestNoise = max(largestNoise, a / largest)
                }
                guard let row = raw.cleaned(globalLower: propagator.lower, globalUpper: propagator.upper, n: lp.n) else { continue }
                rescued += 1
                worst = max(worst, ReviewTRE02Step3.miss(row, at: point))
                let box = lp.applying(changes)
                if row.largestActivity(lower: box.xl, upper: box.xu) < row.constant { closing += 1 }
            }
        }
        print("REVIEW|rays \(rays) refused \(refused) noise \(largestNoise) rescued \(rescued) closing \(closing) worst \(worst)")
        #expect(refused * 2 > rays && refused > 20, "\(refused) of \(rays)")
        #expect(largestNoise < 1e-14)
        #expect(rescued == refused && closing == refused, "\(rescued) and \(closing) of \(refused)")
        #expect(worst <= 1e-7)
    }

    /// The smallest repair of the first finding, computed here and not built: one more unit
    /// roundoff of the terms, 2⁻⁵²·Σ |p_j|·max(|l_j|, |u_j|), off the constant covers the
    /// rounding of the coefficients at every size.
    @Test func aRelaxationByTheTermsOwnRoundingWouldKeepThePoint() async throws {
        var rows = 0
        for q in [1_111_111.0, 1_111_111_111, 11_111_111_111] {
            let (lp, point) = ReviewTRE02Step3.flow(q)
            let ones = (3..<lp.n).map { BoundChange(column: Int32($0), lower: 1, upper: 1) }
            for (_, ray) in try await ReviewTRE02Step3.ray(lp, [ones]) {
                guard var row = DualProofRow.fromRay(ray, lp: lp)?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
                else { continue }
                rows += 1
                var size = 0.0
                for (j, a) in zip(row.columns, row.coefficients) { size += abs(a) * max(abs(lp.xl[Int(j)]), abs(lp.xu[Int(j)])) }
                row.constant -= Double.ulpOfOne * size
                #expect(ReviewTRE02Step3.miss(row, at: point) <= 0, "q = \(q)")
                // It costs the row nothing a propagation would see: 5e-5 at 1e11.
                #expect(Double.ulpOfOne * size <= 1e-4)
            }
        }
        #expect(rows == 3)
    }

    /// A row without a term says 0 ≥ constant and is not kept, also when the constant is
    /// positive (the rows alone have no point); a search does not get there, since its root LP
    /// is infeasible then.
    @Test func aRowWithoutATermIsNotKept() {
        let lp = NodePropagationTests.problem(
            c: [0], xl: [0], xu: [4], integers: [0], rows: [([(0, 1)], 3, Self.inf), ([(0, 1)], -Self.inf, 2)])
        let row = DualProofRow.fromRay([1, -1], lp: lp)
        #expect(row?.columns == [] && row?.constant == 1)
        #expect(row?.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: 1) == nil)
        #expect(lp.farkasCheck([1, -1]).certifies)
    }
}
