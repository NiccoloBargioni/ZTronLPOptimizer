import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex

// The review of group CRA-01 (the penalty crash: the sweeps), the whole group, 2026-12-22
// (Opus 5.5 · high). Two suites:
// - `ReviewCRA01FindingTests`: one bare failing test per finding, red on the code as it was
//   reviewed; each comment says what fails and by how much. Nothing was repaired.
// - `ReviewCRA01ConfirmationTests`: green; what was checked and found sound that the group's
//   own tests do not pin, and a killer for each mutant the group's tests let pass.

/// What both suites share.
enum ReviewCRA01 {
    /// The crash run to its end with an open gate.
    static func runToEnd(_ lp: CompiledLP) async -> PenaltyCrash {
        var crash = PenaltyCrash(lp: lp)
        var gate = WorkGate(deadline: .none)
        do { _ = try await crash.run(gate: &gate) } catch { Issue.record("the run threw \(error)") }
        return crash
    }

    /// CRA-01.7's measure, computed apart from the type: the largest distance of a row's
    /// activity from its range, and 1e-2·(1 + the largest finite row bound magnitude).
    static func violation(_ lp: CompiledLP, _ x: [Double]) -> (violation: Double, allowed: Double) {
        let activity = lp.rowActivity(x)
        var (worst, largest) = (0.0, 0.0)
        for i in 0..<lp.m {
            if lp.rl[i].isFinite {
                largest = max(largest, abs(lp.rl[i]))
                worst = max(worst, lp.rl[i] - activity[i])
            }
            if lp.ru[i].isFinite {
                largest = max(largest, abs(lp.ru[i]))
                worst = max(worst, activity[i] - lp.ru[i])
            }
        }
        return (worst, 1e-2 * (1 + largest))
    }

    /// The largest |activity − A·x| / (1 + |A·x|) over the rows.
    static func activityGap(_ crash: PenaltyCrash) -> Double {
        let exact = crash.lp.rowActivity(crash.x)
        var worst = 0.0
        for i in 0..<crash.lp.m { worst = max(worst, abs(crash.activity[i] - exact[i]) / (1 + abs(exact[i]))) }
        return worst
    }

    /// Random LPs of wider scale than the group's `CrashLPs.random`: coefficients of 1e-3 to
    /// 1e3, bounds of 1e-2 to 1e6, costs of 1e-6 to 1e6 (each with a random sign); free,
    /// one-sided, boxed and fixed columns, an empty column every seventh; ≤, ≥, range,
    /// equality and free rows.
    static func wideLP(seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = rng.integer(in: 3...25)
        let n = rng.integer(in: 3...30)
        func logUniform(_ lo: Double, _ hi: Double) -> Double {
            pow(10, rng.uniform(in: lo...hi)) * (rng.chance(0.5) ? 1 : -1)
        }
        let inf = Double.infinity
        var entries: [(row: Int, col: Int, value: Double)] = []
        for j in 0..<n where j % 7 != 3 {
            for i in 0..<m where rng.chance(0.35) { entries.append((row: i, col: j, value: logUniform(-3, 3))) }
        }
        var (xl, xu) = ([Double](), [Double]())
        for j in 0..<n {
            let (a, b) = (abs(logUniform(-2, 6)), abs(logUniform(-2, 6)))
            switch j % 6 {
            case 0: (xl, xu) = (xl + [-inf], xu + [inf])
            case 1: (xl, xu) = (xl + [-a], xu + [inf])
            case 2: (xl, xu) = (xl + [-a], xu + [b])
            case 3: (xl, xu) = (xl + [a], xu + [a])
            case 4: (xl, xu) = (xl + [-inf], xu + [b])
            default: (xl, xu) = (xl + [a], xu + [a + b])
            }
        }
        var (rl, ru) = ([Double](), [Double]())
        for i in 0..<m {
            let (a, b) = (logUniform(-2, 5), abs(logUniform(-2, 4)))
            switch i % 5 {
            case 0: (rl, ru) = (rl + [-inf], ru + [a])
            case 1: (rl, ru) = (rl + [a], ru + [inf])
            case 2: (rl, ru) = (rl + [a], ru + [a + b])
            case 3: (rl, ru) = (rl + [a], ru + [a])
            default: (rl, ru) = (rl + [-inf], ru + [inf])
            }
        }
        let c = (0..<n).map { _ in rng.chance(0.15) ? 0 : logUniform(-6, 6) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, xl: xl, xu: xu, rl: rl, ru: ru)
    }

    /// A file of the package, read from the path of this file.
    static func packageFile(_ relative: String) -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        return (try? String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)) ?? ""
    }

    /// The row's schedule made by hand from `moveColumn` (rounds × sweeps, then λ += r/μ and
    /// μ /= 10, as `run` does), counting the moves tried (a step that is not 0) and the ones
    /// dropped (4 passes).
    static func schedule(_ lp: CompiledLP, rounds: Int, sweeps: Int) -> (x: [Double], tried: Int, dropped: Int) {
        var crash = PenaltyCrash(lp: lp)
        var (tried, dropped) = (0, 0)
        for _ in 0..<rounds {
            for _ in 0..<sweeps {
                for j in 0..<lp.n {
                    let (step, before, entries) = (crash.proposedStep(j), crash.work, lp.a.count(inColumn: j))
                    crash.moveColumn(j)
                    if step != 0 { tried += 1 }
                    if entries > 0, crash.work - before == 4 * entries { dropped += 1 }
                }
            }
            for i in 0..<lp.m {
                let r = crash.residual(i)
                if r != 0 { crash.lambda[i] += r / crash.mu }
            }
            crash.mu /= 10
            crash.resetRunningValue()
        }
        return (crash.x, tried, dropped)
    }
}

// MARK: - Findings (red)

@Suite struct ReviewCRA01FindingTests {
    /// Finding 1 (medium). `activity` is a running sum that is never read anew from `x`, so it
    /// drifts from A·x, and every later move is measured, and every residual read, on the
    /// drifted value. Two LPs:
    /// (a) `wideLP(seed: 25)` (5 × 30, coefficients of 1e-3 to 1e3): after `run`, row 3 reads
    ///     activity −0.69105 where A·x is −0.69179: off by 7.5e-4, 4.4e-4 relative (the group's
    ///     test asks 1e-9 on its own LPs). 6 of 60 such seeds are over 1e-9.
    /// (b) open choice 1 makes it large: a column in [−1e19, ∞) starts at −1e19 though 0 is in
    ///     its box; the column before it moves by 10 in the same row, which the activity −1e19
    ///     absorbs (its spacing is 2048); the big column comes back to 0, and the row x₀ + x₁ ≤ 5
    ///     reads activity 0 where A·x is 10: violated by 5 while `residual(0)` is 0, at the end
    ///     of the run too (CRA-01.7's measure: 5 against an allowed 0.06).
    /// Fails: (a) 4.4e-4 against 1e-9; (b) 0.91 against 1e-9.
    @Test func theKeptActivityStaysTheRowActivity() async {
        let wide = await ReviewCRA01.runToEnd(ReviewCRA01.wideLP(seed: 25))
        let gapA = ReviewCRA01.activityGap(wide)
        #expect(gapA <= 1e-9, "(a) wideLP(25): activity is off A·x by \(gapA) relative after the run")

        let inf = Double.infinity
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 2, cols: 2,
                [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1), (row: 1, col: 1, value: 1)]),
            c: [-1, 0], xl: [0, -1e19], xu: [10, inf], rl: [-inf, -1], ru: [5, inf])
        let big = await ReviewCRA01.runToEnd(lp)
        let gapB = ReviewCRA01.activityGap(big)
        let (violation, allowed) = ReviewCRA01.violation(lp, big.x)
        #expect(
            gapB <= 1e-9,
            "(b) x \(big.x): activity \(big.activity), A·x \(lp.rowActivity(big.x)); residual(0) \(big.residual(0)), true violation \(violation) (allowed \(allowed))"
        )
    }

    /// Finding 2 (medium). Rule L1 ("every loop that can run more than ~1 ms calls
    /// `gate.tick()`") is not met: `sweep` asks the gate once, before its first column, as
    /// §5.15 words it. One sweep over 999,502 entries (20,000 × 50,000) took 2.9 s and 3.5 s in
    /// debug here; a deadline that passes 50 ms into it is seen only when the next sweep starts.
    /// The test gives the sweep a deadline 50 ms away and asks that it either throw `.deadline`
    /// or end within L1's largest latency (0.8 s debug, 0.2 s release, as `LatencyBounds` of
    /// the liveness tests): it ends normally seconds after the deadline.
    @Test func aDeadlineThatPassesDuringASweepIsSeen() async {
        var rng = SeededGenerator(seed: 99)
        let (m, n) = (20_000, 50_000)
        var entries: [(row: Int, col: Int, value: Double)] = []
        entries.reserveCapacity(20 * n)
        for j in 0..<n {
            for _ in 0..<20 {
                entries.append((row: rng.integer(in: 0...(m - 1)), col: j, value: rng.uniform(in: -1...1)))
            }
        }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: (0..<n).map { _ in rng.uniform(in: -1...1) },
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 10, count: n),
            rl: (0..<m).map { _ in rng.uniform(in: 1...3) }, ru: (0..<m).map { _ in rng.uniform(in: 4...6) })
        var crash = PenaltyCrash(lp: lp)
        #if DEBUG
            let latency = 0.8
        #else
            let latency = 0.2
        #endif
        var gate = WorkGate(deadline: .after(seconds: 0.05))
        let limit = Double(Deadline.now) / 1e9 + 0.05
        var thrown: StopSignal?
        do { try await crash.sweep(gate: &gate) } catch { thrown = error }
        let late = Double(Deadline.now) / 1e9 - limit
        print("ReviewCRA01 latency: a sweep over \(lp.nnz) entries ended \(late) s after its deadline, thrown \(String(describing: thrown))")
        #expect(
            thrown == .deadline || late <= latency,
            "a sweep over \(lp.nnz) entries ended \(late) s after its deadline without seeing it (L1: \(latency) s)")
    }

    /// Finding 3 (medium; wording). Two sentences of `proposedStep`'s doc comment are false:
    /// (a) "H = 0 (no violated row in the column, or no row at all; then g = c_j": H is asked of
    ///     the computed Σa²/μ, which underflows to 0 with a violated row (an entry of 1e-170, or
    ///     entries of 1e-12 when ‖c‖∞ = 1e300 makes μ 1e300); then g ≠ c_j and the H = 0 branch
    ///     runs (`ReviewCRA01ConfirmationTests.anUnderflowingCurvatureTakesTheFlatBranch`).
    /// (b) "a row that changes side, or a multiplier that is not zero, makes the true change
    ///     another one": with every row on its side the change is exactly g·t + H·t²/2 whatever
    ///     λ is (`model_exact` has λ in it; `aMultiplierAloneKeepsTheModelExact` measures it).
    /// Fails while either sentence stands.
    @Test func theDocOfTheStepSaysWhenHIsZeroAndWhenTheModelIsExact() {
        let source = ReviewCRA01.packageFile("Sources/ZTronLPSimplex/PenaltyCrash.swift")
        #expect(!source.isEmpty, "PenaltyCrash.swift not found")
        #expect(
            !source.contains("H = 0 (no violated row in the column, or no row at all; then g = c_j"),
            "(a) H = 0 is said to mean no violated row; an underflowing Σa²/μ is H = 0 with one")
        #expect(
            !source.contains("or a multiplier that is not zero, makes"),
            "(b) a multiplier is said to make the change other than the model; with the rows on their sides it does not")
    }

    /// Finding 4 (low). `work` does not count the entries visited (the group's note: "Work is
    /// counted in column entries visited"; §5.15: "about 30·nnz when no move is undone and
    /// 120·nnz at most"): `proposedStep` reads the column once before every move, and that pass
    /// is not counted (open choice 2). A kept move visits its column twice (read, apply) and
    /// counts one pass; a run visits 60·nnz to 150·nnz entries and counts 30·nnz to 120·nnz.
    /// One column, one row, a move that is kept: entries visited 2, `work` 1.
    @Test func theWorkCountsTheEntriesVisited() {
        let inf = Double.infinity
        var crash = PenaltyCrash(lp: CrashLPs.single(cost: -1, column: 0...3, row: -inf...1))
        crash.moveColumn(0)
        #expect(crash.x == [3])
        #expect(crash.work == 2, "a kept move read and wrote its one entry (2 visits); work counts \(crash.work)")
    }

    /// Finding 5 (low). CRA-01.7's count is met by one on seed 7 and is not robust: on
    /// `constructedSuite(count: 50, seed: s)` the crash ends within the row's bound on 48, 46,
    /// 48, 41, 47, 47, 46, 49, 46, 46 instances for s = 1 … 10 (debug; seed 7 gives 46 here as
    /// in release). Seed 4 gives 41 of 50 (over: indices 7, 15, 17, 21, 23, 26, 36, 46, 47, by
    /// ratios 1.21 to 2.63). What holds them back is the schedule's sweeps, not the dropped
    /// moves (`theFourOfSevenAreHeldBackByTheSweeps`). Fails: 41 against 45.
    @Test func theFeasibilityCountHoldsOnAnotherSeed() async {
        let suite = InstanceGenerator.constructedSuite(count: 50, seed: 4)
        var within = 0
        for instance in suite {
            let crash = await ReviewCRA01.runToEnd(instance.lp)
            let (violation, allowed) = ReviewCRA01.violation(instance.lp, crash.x)
            if violation <= allowed { within += 1 }
        }
        #expect(within >= 45, "seed 4: \(within) of 50 within the row's bound; the row asks 45")
    }

    /// Finding 6 (low). The undo writes the saved activities back in the order they were
    /// saved, so a column that holds two entries of one row (a `SparseCSC` made by its
    /// memberwise `init`, which does not merge them; `fromTriplets` does) is put back to the
    /// value between the two: `activity` is no longer A·x after a dropped move. One column with
    /// the row x ≤ 1 stored as 1 + 1 (so 2x ≤ 1), cost −1, box [0, 10]: the step to 10 is
    /// undone, the half step to 5 is undone, x stays 0 and `activity` reads 15 (A·x is 0).
    @Test func anUndoRestoresARowHeldTwice() {
        let inf = Double.infinity
        let a = SparseCSC(rows: 1, cols: 1, colStart: [0, 2], rowIndex: [0, 0], values: [1, 1])
        var crash = PenaltyCrash(lp: CompiledLP(a: a, c: [-1], xl: [0], xu: [10], rl: [-inf], ru: [1]))
        crash.moveColumn(0)
        #expect(
            crash.activity == crash.lp.rowActivity(crash.x),
            "x \(crash.x): activity \(crash.activity), A·x \(crash.lp.rowActivity(crash.x))")
    }

    /// Finding 7 (low; wording, the author's own note). The comment of the group's test
    /// `theValueIsSummedWithCompensation` names "the residuals 1e8, 1, −1e8"; the test has
    /// 2²⁷ = 134,217,728, 1 and 2²⁷, all positive. Fails while the comment stands.
    @Test func theCompensationTestNamesItsResiduals() {
        let source = ReviewCRA01.packageFile("Tests/ZTronLPSimplexTests/PenaltyCrashTests.swift")
        #expect(!source.isEmpty, "PenaltyCrashTests.swift not found")
        #expect(
            !source.contains("residuals 1e8, 1, −1e8"), "the comment names 1e8, 1, −1e8; the test has 2²⁷, 1, 2²⁷")
    }
}

// MARK: - Confirmations (green)

@Suite struct ReviewCRA01ConfirmationTests {
    /// Judge-first 1 on LPs of wider scale than the group's: over every move of the row's whole
    /// schedule (6 × 5 sweeps, 60 seeds, 28,380 moves) `value()` read anew never rises by more
    /// than the allowance 1e-12·(1 + |h|) (worst 0.56 of it), `x` stays in its box exactly and
    /// finite, and the running value stays with `value()` (worst 3.4e-10 relative: it only
    /// scales the allowance).
    @Test func wideScaleMovesKeepTheAllowance() {
        var (moves, worstRise, worstApart, outside) = (0, 0.0, 0.0, 0)
        for seed: UInt64 in 0..<60 {
            let lp = ReviewCRA01.wideLP(seed: seed)
            var crash = PenaltyCrash(lp: lp)
            for _ in 0..<6 {
                for _ in 0..<5 {
                    for j in 0..<lp.n {
                        let before = crash.value()
                        crash.moveColumn(j)
                        let after = crash.value()
                        moves += 1
                        worstRise = max(worstRise, (after - before) / (1e-12 * (1 + abs(before))))
                        worstApart = max(worstApart, abs(crash.runningValue - after) / (1 + abs(after)))
                        if !(crash.x[j].isFinite && lp.xl[j] <= crash.x[j] && crash.x[j] <= lp.xu[j]) { outside += 1 }
                    }
                }
                for i in 0..<lp.m {
                    let r = crash.residual(i)
                    if r != 0 { crash.lambda[i] += r / crash.mu }
                }
                crash.mu /= 10
                crash.resetRunningValue()
            }
        }
        print("ReviewCRA01 wide scale: \(moves) moves, worst rise \(worstRise) allowances, running apart \(worstApart)")
        #expect(moves == 28_380)
        #expect(worstRise <= 1, "value() rose by \(worstRise) allowances")
        #expect(worstApart <= 1e-9, "the running value left value() by \(worstApart) relative")
        #expect(outside == 0, "\(outside) moves left the box or are not finite")
    }

    /// Judge-first 2: the measured change `(r′ − r)·(λ + (r′ + r)/2μ)` is φ(r′) − φ(r) for
    /// φ(r) = λ·r + r²/2μ on every side, because φ(0) = 0 is the value inside. On data where
    /// every number is exact (dyadic), the running value moves by exactly what `value()` moves
    /// by, and by the hand value: a row crossed from below to above, a row left upwards, a row
    /// entered from below.
    @Test func theMeasuredChangeIsExactOnEverySide() {
        let inf = Double.infinity
        let cases:
            [(
                lower: Double, upper: Double, start: Double, cost: Double, row: ClosedRange<Double>, lambda: Double,
                mu: Double, change: Double, end: Double
            )] = [
                // Crossing: [0, 1] at −2 (r = −2), λ = 1, μ = 1, c = −3: g = −4, H = 1, step 4 → 2
                // (r′ = 1): h goes from 6 + 0 to −6 + 1.5.
                (-inf, 8, -2, -3, 0...1, 1, 1, -10.5, 2),
                // Leaving upwards: x ≤ 1 at 0 (inside), c = −1, box [0, 3], λ = 1/2, μ = 1: H = 0,
                // step 3 (r′ = 2): −3 + 1 + 2.
                (0, 3, 0, -1, -inf...1, 0.5, 1, 0, 3),
                // Entering from below: [1, 4] at −2 (r = −3), c = 0, λ = 0, μ = 2: g = −3/2,
                // H = 1/2, step 3 → 1 (r′ = 0): 0 − 9/4.
                (-inf, 8, -2, 0, 1...4, 0, 2, -2.25, 1),
            ]
        for (k, item) in cases.enumerated() {
            var crash = PenaltyCrash(lp: CrashLPs.single(cost: item.cost, column: item.lower...item.upper, row: item.row))
            crash.x = [item.start]
            crash.activity = [item.start]
            crash.lambda = [item.lambda]
            crash.mu = item.mu
            crash.resetRunningValue()
            let (value, running) = (crash.value(), crash.runningValue)
            crash.moveColumn(0)
            #expect(crash.x == [item.end], "case \(k): x \(crash.x)")
            #expect(crash.runningValue - running == item.change, "case \(k): measured \(crash.runningValue - running)")
            #expect(crash.value() - value == item.change, "case \(k): value() moved by \(crash.value() - value)")
        }
    }

    /// For finding 3 (b): a multiplier that is not zero, with the row staying on its side,
    /// leaves the change exactly the model g·t + H·t²/2. x ≤ 0 at x = 4 (r = 4), λ = 1/2, μ = 2,
    /// c = 1/4, box [2, 10]: g = 11/4, H = 1/2, step −11/2 clipped to −2 (r′ = 2, still above):
    /// the model gives −5.5 + 1 = −4.5, and so does the measured change.
    @Test func aMultiplierAloneKeepsTheModelExact() {
        let inf = Double.infinity
        var crash = PenaltyCrash(lp: CrashLPs.single(cost: 0.25, column: 2...10, row: -inf...0))
        crash.x = [4]
        crash.activity = [4]
        crash.lambda = [0.5]
        crash.mu = 2
        crash.resetRunningValue()
        let running = crash.runningValue
        #expect(crash.proposedStep(0) == -2)
        crash.moveColumn(0)
        let (g, curvature, t) = (2.75, 0.5, -2.0)
        #expect(crash.runningValue - running == g * t + curvature * t * t / 2)
        #expect(crash.x == [2])
    }

    /// Judge-first 3, and for finding 3 (a): extreme data leave a finite point in the box and a
    /// run that returns. An entry of 1e-170 in a violated row makes Σa²/μ underflow to 0: the
    /// H = 0 branch runs (no −g/0): with c = 0 the step is 0, with c = −1 it goes to the finite
    /// upper bound 1e30. An entry of 1e-160 with c = −1 and no upper bound gives a Newton step
    /// −g/H of 1e320 = ∞: `proposedStep` returns 0 and the move counts one pass (kills the
    /// mutant that returns the step unchecked: it then measures a NaN twice, 4 passes).
    @Test func anUnderflowingCurvatureTakesTheFlatBranch() async {
        let inf = Double.infinity
        func one(_ entry: Double, cost: Double, upper: Double, row: ClosedRange<Double>) -> CompiledLP {
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 1, [(row: 0, col: 0, value: entry)]), c: [cost], xl: [0],
                xu: [upper], rl: [row.lowerBound], ru: [row.upperBound])
        }
        let flat = PenaltyCrash(lp: one(1e-170, cost: 0, upper: inf, row: 1...inf))
        #expect(flat.residual(0) == -1)
        #expect(flat.proposedStep(0) == 0)
        #expect(PenaltyCrash(lp: one(1e-170, cost: -1, upper: 1e30, row: 1...inf)).proposedStep(0) == 1e30)
        var overflow = PenaltyCrash(lp: one(1e-160, cost: -1, upper: inf, row: 1...inf))
        #expect(overflow.proposedStep(0) == 0)
        overflow.moveColumn(0)
        #expect(overflow.work == 1)

        let lps: [CompiledLP] = [
            one(1e-170, cost: 0, upper: inf, row: 1...inf),
            one(1e-170, cost: -1, upper: 1e30, row: 1...inf),
            one(1e-155, cost: 0, upper: inf, row: 1...inf),
            one(1e-154, cost: -1, upper: inf, row: 1...2),
            CompiledLP(
                a: SparseCSC.fromTriplets(
                    rows: 2, cols: 2,
                    [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 3), (row: 1, col: 1, value: 1e10)]),
                c: [1, -2], xl: [-1e30, -1e30], xu: [1e30, 1e30], rl: [1, -inf], ru: [2, 5]),
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1e-12), (row: 0, col: 1, value: 1)]),
                c: [1e300, 1], xl: [0, 0], xu: [10, 10], rl: [1], ru: [inf]),
            CompiledLP(
                a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1), (row: 0, col: 1, value: 1)]),
                c: [1e-300, -1e-300], xl: [0, 0], xu: [1e30, 1e30], rl: [1], ru: [inf]),
            CompiledLP(
                a: SparseCSC.fromTriplets(
                    rows: 2, cols: 2,
                    [(row: 0, col: 0, value: 1e-150), (row: 1, col: 0, value: 1e200), (row: 1, col: 1, value: 1)]),
                c: [-1, 0], xl: [0, 0], xu: [inf, inf], rl: [1, -inf], ru: [inf, inf]),
        ]
        for (k, lp) in lps.enumerated() {
            let crash = await ReviewCRA01.runToEnd(lp)
            #expect(crash.x.count == lp.n, "case \(k)")
            let bad = (0..<lp.n).filter {
                !(crash.x[$0].isFinite && lp.xl[$0] <= crash.x[$0] && crash.x[$0] <= lp.xu[$0])
            }
            #expect(bad.isEmpty, "case \(k): x \(crash.x) leaves the box or is not finite")
        }
    }

    /// The allowance is 1e-12·(1 + |h|) with h the running value (kills the two mutants that
    /// make it absolute, or relative to the change itself). Column 1 in [0, 2], cost −1, the row
    /// x₁ ≤ 1 with λ = 2 and μ = 1e11: the step to 2 raises h by 1/2μ = 5e-12. With a fixed
    /// column of cost 1e6 beside it (|h| ≈ 1e6) the move is kept; without that cost (h = 0) it
    /// is undone and the half step to 1 is kept.
    @Test func theAllowanceIsRelativeToTheRunningValue() {
        let inf = Double.infinity
        func crash(largeCost: Double) -> PenaltyCrash {
            var crash = PenaltyCrash(
                lp: CompiledLP(
                    a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 1, value: 1)]), c: [largeCost, -1],
                    xl: [1, 0], xu: [1, 2], rl: [-inf], ru: [1]))
            crash.lambda = [2]
            crash.mu = 1e11
            crash.resetRunningValue()
            return crash
        }
        var large = crash(largeCost: 1e6)
        large.moveColumn(1)
        #expect(large.x == [1, 2], "|h| = 1e6: a rise of 5e-12 is within the allowance")
        #expect(large.work == 1, "kept at once: work \(large.work)")
        var small = crash(largeCost: 0)
        small.moveColumn(1)
        #expect(small.x == [1, 1], "h = 0: a rise of 5e-12 is over the allowance; the half step is kept")
    }

    /// Judge-first 1, the reset: a caller that changes λ and does not call
    /// `resetRunningValue()` changes the allowance only. Row 1 holds the fixed column 0 at 1
    /// against ≤ 0 (r = 1): with λ₁ = 1e6, h is about 1e6; then λ₁ is set to 0. Without the
    /// reset the rise of 5e-12 of column 1 (as in the test above) is kept on the stale
    /// allowance of about 1e-6; with it, it is undone and the half step kept.
    @Test func aForgottenResetChangesOnlyTheAllowance() {
        let inf = Double.infinity
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 2, cols: 2, [(row: 0, col: 1, value: 1), (row: 1, col: 0, value: 1)]),
            c: [0, -1], xl: [1, 0], xu: [1, 2], rl: [-inf, -inf], ru: [1, 0])
        var stale = PenaltyCrash(lp: lp)
        stale.lambda = [2, 1e6]
        stale.mu = 1e11
        stale.resetRunningValue()
        stale.lambda[1] = 0
        var fresh = stale
        fresh.resetRunningValue()
        #expect(abs(stale.runningValue - 1e6) < 1, "the stale running value \(stale.runningValue)")
        stale.moveColumn(1)
        fresh.moveColumn(1)
        #expect(stale.x == [1, 2], "the stale allowance keeps the rise")
        #expect(fresh.x == [1, 1], "the true allowance refuses it")
        #expect(stale.work == 1 && fresh.work == 3, "work \(stale.work), \(fresh.work)")
    }

    /// Judge-first 6: what holds back the four instances of seed 7 over the bound (27, 29, 40,
    /// 41) is the number of sweeps, not the rule "half once, then drop": with the row's 6 × 5
    /// each is over (ratios 1.61, 1.14, 1.05, 1.48) and drops few of the moves it tries (25, 1,
    /// 11, 25, at most 3.1 %); with 20 sweeps a round each is within (0.135, 0.009, 0.004,
    /// 0.166). And seed 7 in debug gives the release count, 46 of 50.
    @Test func theFourOfSevenAreHeldBackByTheSweeps() async {
        let suite = InstanceGenerator.constructedSuite(count: 50, seed: 7)
        for k in [27, 29, 40, 41] {
            let lp = suite[k].lp
            let rowSchedule = ReviewCRA01.schedule(lp, rounds: 6, sweeps: 5)
            let (over, allowed) = ReviewCRA01.violation(lp, rowSchedule.x)
            #expect(over > allowed, "instance \(k): within the bound with the row's schedule")
            #expect(
                Double(rowSchedule.dropped) <= 0.05 * Double(rowSchedule.tried),
                "instance \(k): \(rowSchedule.dropped) of \(rowSchedule.tried) dropped")
            let longer = ReviewCRA01.schedule(lp, rounds: 6, sweeps: 20)
            let (after, _) = ReviewCRA01.violation(lp, longer.x)
            #expect(after <= allowed, "instance \(k): 6 × 20 sweeps leave \(after / allowed) of the bound")
            print("ReviewCRA01 seed 7 instance \(k): ratio 6x5 \(over / allowed), 6x20 \(after / allowed), dropped \(rowSchedule.dropped) of \(rowSchedule.tried)")
        }
        var within = 0
        for instance in suite {
            let crash = await ReviewCRA01.runToEnd(instance.lp)
            let (violation, allowed) = ReviewCRA01.violation(instance.lp, crash.x)
            if violation <= allowed { within += 1 }
        }
        #expect(within == 46, "seed 7, debug: \(within) of 50")
    }
}
