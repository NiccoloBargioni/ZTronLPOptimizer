import Foundation
import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

// The review of the whole group UNB-01 (branch and bound decides a mixed-integer problem
// whose root relaxation is unbounded: a checked ray, a zero-cost search for one feasible
// point, §9.5's table of three rows).
//
// `ReviewUNB01GroupFindingTests`: one bare failing test for each finding of the group
// review, red as the code stands; each ends by itself in well under a second. The findings
// of the four step reviews (`ReviewUNB01Step1…4Tests.swift`) are not repeated here.
// `ReviewUNB01GroupConfirmationTests`: green; one for each thing checked and found sound that
// the group's suite and the step reviews do not pin, one for each measurement of the report,
// and one for each mutant that survived them.
//
// Nothing is repaired here: the owner decides.
//
// Since PRE-23 (2026-12-22) the default root presolve has the rule M3 (`.integerRows`: a row
// of integer columns whose coefficients are g times whole numbers has its sides rounded to
// multiples of g), which decides `2x − 2y = 1` and the gcd rows of family B's kind 1 at the
// root. The tests that lost their models to it have them back (test only, no assertion
// changed but the ones named where they stand): a model behind a continuous column where a
// search that does not end is needed, the rule set without `.integerRows` where a number was
// recorded before the rule, and new floors where the test is about the default.

private let inf = Double.infinity

// MARK: - Models

private struct GroupSplitMix {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform in lo...hi.
    mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int(next() % UInt64(hi - lo + 1)) }
    mutating func chance(_ p: Double) -> Bool { Double(next() >> 11) / Double(1 << 53) < p }
}

private func groupDense(
    c: [Double], c0: Double = 0, rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
    integer: [Int], sense: ObjectiveSense = .minimize
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: [Double](repeating: 0, count: n), sense: sense,
        xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer.map { Int32($0) })
    return lp.withObjective(c, constant: c0)
}

/// Family A of the review: seeded mixed models, 55 % of them with every column in a box; the
/// others with columns without a bound on one side or on both. Costs, senses and constants
/// vary; a fifth of the rows is shifted off the planted point.
private func groupFamilyA(seed: UInt64) -> CompiledLP {
    var g = GroupSplitMix(seed &* 7919 &+ 13)
    let n = g.int(3, 8)
    let m = g.int(1, 5)
    let boxedOnly = g.chance(0.55)
    var xl = [Double](repeating: 0, count: n)
    var xu = [Double](repeating: 0, count: n)
    var integer: [Int] = []
    var plant = [Double](repeating: 0, count: n)
    for j in 0..<n {
        let isInteger = g.chance(0.7) || j == 0
        if isInteger { integer.append(j) }
        let kind = boxedOnly ? 0 : g.int(0, 3)
        switch kind {
        case 0:
            xl[j] = Double(g.int(-2, 1))
            xu[j] = xl[j] + Double(g.int(1, 7))
        case 1:
            xl[j] = 0
            xu[j] = inf
        case 2:
            xl[j] = -inf
            xu[j] = Double(g.int(0, 3))
        default:
            xl[j] = -inf
            xu[j] = inf
        }
        let lo = xl[j].isFinite ? xl[j] : (xu[j].isFinite ? xu[j] - 5 : -3)
        let hi = xu[j].isFinite ? xu[j] : lo + 5
        plant[j] = Double(g.int(Int(lo), Int(hi)))
        if !isInteger, g.chance(0.5) { plant[j] = Swift.min(hi, plant[j] + 0.5) }
    }
    let scales: [Double] = [1, 1, 1, 0.1, 1.0 / 3.0]
    var rows: [[Double]] = []
    var rl: [Double] = []
    var ru: [Double] = []
    for _ in 0..<m {
        let scale = scales[g.int(0, scales.count - 1)]
        var row = [Double](repeating: 0, count: n)
        var activity = 0.0
        for j in 0..<n where g.chance(0.6) {
            let v = Double(g.int(-5, 5))
            row[j] = v * scale
            activity += v * scale * plant[j]
        }
        rows.append(row)
        let feasible = g.chance(0.8)
        let shift = feasible ? 0.0 : Double(g.int(-3, 3)) * scale + 0.5 * scale
        switch g.int(0, 3) {
        case 0:
            rl.append(-inf)
            ru.append(activity + shift + Double(g.int(0, 3)) * scale)
        case 1:
            rl.append(activity + shift - Double(g.int(0, 3)) * scale)
            ru.append(inf)
        case 2:
            rl.append(activity + shift)
            ru.append(activity + shift)
        default:
            rl.append(activity + shift - Double(g.int(0, 2)) * scale)
            ru.append(activity + shift + Double(g.int(0, 2)) * scale)
        }
    }
    var c = [Double](repeating: 0, count: n)
    for j in 0..<n where g.chance(0.8) { c[j] = Double(g.int(-4, 4)) * (g.chance(0.2) ? 0.1 : 1) }
    let sense: ObjectiveSense = g.chance(0.3) ? .maximize : .minimize
    let c0 = g.chance(0.3) ? Double(g.int(-5, 5)) + 0.25 : 0
    return groupDense(c: c, c0: c0, rows: rows, rl: rl, ru: ru, xl: xl, xu: xu, integer: integer, sense: sense)
}

/// Family B of the review: every column an integer ≥ 0 without an upper bound, whole
/// coefficients in −9...9, a last column in no row with the cost −1 (the ray).
/// kind 0: equality rows through a planted point (the answer is `.unbounded`).
/// kind 1: the same with one row made insoluble by its gcd (no integer point).
/// kind 2: inequality rows and ranges through a planted point.
/// kind 3: equality rows through a planted point and no column of its own for the ray: the
///         costs are drawn, and the relaxation is unbounded on some seeds only.
private func groupFamilyB(seed: UInt64, kind: Int) -> (lp: CompiledLP, plant: [Double]?) {
    var g = GroupSplitMix(seed &* 104_729 &+ UInt64(kind) &* 31 &+ 7)
    let n = g.int(3, 6)
    let m = g.int(1, 3)
    var plant = (0..<n).map { _ in Double(g.int(0, 9)) }
    var rows: [[Double]] = []
    var rl: [Double] = []
    var ru: [Double] = []
    for _ in 0..<m {
        var row = [Double](repeating: 0, count: n)
        for j in 0..<n where g.chance(0.85) { row[j] = Double(g.int(-9, 9)) }
        let activity = zip(row, plant).reduce(0) { $0 + $1.0 * $1.1 }
        rows.append(row + [0])
        if kind == 2 {
            switch g.int(0, 2) {
            case 0:
                rl.append(-inf)
                ru.append(activity + Double(g.int(0, 2)))
            case 1:
                rl.append(activity - Double(g.int(0, 2)))
                ru.append(inf)
            default:
                rl.append(activity - Double(g.int(0, 1)))
                ru.append(activity + Double(g.int(0, 1)))
            }
        } else {
            rl.append(activity)
            ru.append(activity)
        }
    }
    var feasible = true
    if kind == 1 {
        let i = g.int(0, m - 1)
        let factor = Double(g.int(2, 3))
        rows[i] = rows[i].map { $0 * factor }
        let side = rl[i] * factor + 1
        rl[i] = side
        ru[i] = side
        feasible = !rows[i].contains { $0 != 0 }
    }
    var c = [Double](repeating: 0, count: n + 1)
    c[n] = -1
    if kind == 3 {
        for j in 0..<n { c[j] = Double(g.int(-3, 3)) }
        c[n] = 0
    }
    plant.append(0)
    let lp = groupDense(
        c: c, rows: rows, rl: rl, ru: ru, xl: [Double](repeating: 0, count: n + 1),
        xu: [Double](repeating: inf, count: n + 1), integer: Array(0...n))
    return (lp, feasible ? plant : nil)
}

/// Whole numbers on the integer columns, and every bound and row to the last bit (the
/// families' data are whole numbers far below 2^53, so the activities are exact).
private func groupExactlyFeasible(_ x: [Double], _ lp: CompiledLP) -> Bool {
    guard x.count == lp.n else { return false }
    for j in lp.integerColumns where x[Int(j)] != x[Int(j)].rounded() { return false }
    for j in 0..<lp.n where !(x[j] >= lp.xl[j] && x[j] <= lp.xu[j]) { return false }
    let activity = lp.a.multiply(x)
    for i in 0..<lp.m where !(activity[i] >= lp.rl[i] && activity[i] <= lp.ru[i]) { return false }
    return true
}

/// The ray with whole entries: scaled by the smallest denominator up to 5,000 that makes
/// every entry whole to 1e-9; `nil` where there is none.
private func groupWholeRay(_ ray: [Double]) -> [Double]? {
    for q in 1...5000 {
        let scaled = ray.map { $0 * Double(q) }
        if scaled.allSatisfy({ abs($0 - $0.rounded()) <= 1e-9 * Swift.max(1, abs($0)) }) {
            return scaled.map { $0.rounded() }
        }
    }
    return nil
}

/// The ray conditions on whole numbers, without a tolerance: no step against a finite bound,
/// no step against a finite row side, and the cost falls (a minimization: `lp.c` as given).
private func groupExactRay(_ r: [Double], _ lp: CompiledLP) -> Bool {
    guard r.count == lp.n, r.contains(where: { $0 != 0 }) else { return false }
    for j in 0..<lp.n {
        if lp.xl[j].isFinite && r[j] < 0 { return false }
        if lp.xu[j].isFinite && r[j] > 0 { return false }
    }
    let activity = lp.a.multiply(r)
    for i in 0..<lp.m {
        if lp.rl[i].isFinite && activity[i] < 0 { return false }
        if lp.ru[i].isFinite && activity[i] > 0 { return false }
    }
    return zip(lp.c, r).reduce(0) { $0 + $1.0 * $1.1 } < 0
}

/// The reviewers' two models. Step 3's: min −x, 2x − 2y = 1, x, y ≥ 0 integer (no integer
/// point; no search for a point ends), here behind a continuous column s in [0, ½]:
/// 2x − 2y + s = 1, the construction of
/// `UnboundedRelaxationTests.infeasibleBehindAContinuousColumn`. Since PRE-23 the default root
/// presolve decides the row of whole numbers itself (M3: 2x − 2y is even, 1 is odd;
/// `.infeasible` with no node); a row with a continuous column is not M3's, 2(x − y) would
/// have to lie in [½, 1], so there is still no point with x and y whole and still no search
/// ends. Until PRE-23 this was `c: [-1, 0], rows: [[2, -2]]` on two columns. Step 2's: five
/// integer columns ≥ 0 in three equality rows with the point (4, 8, 5, 5, 9), and z in no row.
private let groupStep3Model = groupDense(
    c: [-1, 0, 0], rows: [[2, -2, 1]], rl: [1], ru: [1], xl: [0, 0, 0], xu: [inf, inf, 0.5], integer: [0, 1])
private let groupStep2Model = groupDense(
    c: [0, 0, 0, 0, 0, -1],
    rows: [[5, -6, 6, -4, 2, 0], [9, 8, -6, -7, -2, 0], [-3, -1, 5, -2, -3, 0]],
    rl: [0, 17, -32], ru: [0, 17, -32], xl: [0, 0, 0, 0, 0, 0], xu: [inf, inf, inf, inf, inf, inf],
    integer: [0, 1, 2, 3, 4, 5])

/// The costs of a search for a point: zeros (mode 0, the group's), or bounded below on the
/// box (mode 1, the repair the step 2 review names): +1 on a column with a finite lower bound
/// and no upper bound, −1 on the mirror, 0 elsewhere, in the minimization form.
private func groupSearchCosts(_ lp: CompiledLP, mode: Int) -> [Double] {
    var costs = [Double](repeating: 0, count: lp.n)
    guard mode == 1 else { return costs }
    let flip: Double = lp.sense == .maximize ? -1 : 1
    for j in 0..<lp.n {
        if lp.xl[j].isFinite && lp.xu[j] == inf { costs[j] = flip }
        if lp.xu[j].isFinite && lp.xl[j] == -inf { costs[j] = -flip }
    }
    return costs
}

/// The search for a point as `feasibilitySearch` runs it, with the costs of `mode`; the root
/// presolve's rules are the default ones unless `presolveRules` says otherwise.
private func groupInnerSearch(
    _ lp: CompiledLP, mode: Int, nodeLimit: Int, deterministic: Bool, threads: Int? = 1,
    presolveRules: Presolve.Options.Rules = .all
) async throws -> (status: SolveStatus, nodes: Int, point: [Double]?) {
    var strategy = BranchAndBound(nodeLimit: nodeLimit, deterministic: deterministic, presolveRules: presolveRules)
    strategy.stopAtFirstIncumbent = true
    var context = SolveContext()
    context.threads = threads
    let a = try await strategy.solve(lp.withObjective(groupSearchCosts(lp, mode: mode)), context: context)
    return (a.status, a.nodesProcessed, a.primal)
}

// MARK: - The fingerprint of an answer

private final class GroupEventLog: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []
    func add(_ event: SolverEvent) {
        let text: String
        switch event {
        case .finished(let status, _): text = "finished(\(status))"
        default: text = "\(event)"
        }
        lock.lock()
        events.append(text)
        lock.unlock()
    }
    func all() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}

private func groupBits(_ x: Double?) -> String { x.map { String($0.bitPattern, radix: 16) } ?? "nil" }

private func groupFNV(_ text: String) -> UInt64 {
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in text.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01b3
    }
    return hash
}

/// Everything an answer says, to the last bit: status, objective, bound, point, nodes, open
/// nodes, LP iterations, incumbents, root iterations, warnings and the sequence of events.
/// Configurations: 0 primal, `.boundsOnly`, no cuts; 3 dual, `.reduce`, no cuts; 4 primal,
/// `.boundsOnly`, default cuts; 7 as 0 with four threads. All deterministic, node limit 1500.
/// The root presolve's rules are those the hashes were recorded with: `.all` without
/// `.integerRows`, which joined `.all` after them (PRE-23.5; the hash covers the rule's work:
/// iterations, nodes, events).
private func groupFingerprint(_ lp: CompiledLP, configuration: Int) async throws -> (root: SolveStatus, hash: UInt64) {
    let log = GroupEventLog()
    var context = SolveContext()
    context.threads = configuration == 7 ? 4 : 1
    context.progress = { log.add($0) }
    let strategy = BranchAndBound(
        engine: Simplex(configuration == 3 ? .dual : .primal), cuts: configuration == 4 ? .default : .none,
        presolve: configuration == 3 ? .reduce : .boundsOnly, nodeLimit: 1500, deterministic: true,
        presolveRules: Presolve.Options.Rules.all.subtracting(.integerRows))
    let a = try await strategy.solve(lp, context: context)
    var parts = ["\(a.status)", groupBits(a.objectiveValue)]
    parts.append(groupBits(a.bound))
    parts.append(a.primal.map { $0.map { groupBits($0) }.joined(separator: ",") } ?? "nil")
    parts.append("n\(a.nodesProcessed)")
    parts.append("o\(a.nodesOpen)")
    parts.append("it\(a.lpIterations)")
    parts.append("inc\(a.incumbents)")
    parts.append("rootit\(a.root.iterations)")
    parts.append("w=" + a.warnings.joined(separator: ";"))
    parts.append("e=" + log.all().joined(separator: ";"))
    return (a.root.status, groupFNV(parts.joined(separator: "|")))
}

// MARK: - A node engine that records the costs of the problems it is handed

private final class GroupCostLog: @unchecked Sendable {
    private let lock = NSLock()
    private var costs: [[Double]] = []
    func add(_ c: [Double]) {
        lock.lock()
        costs.append(c)
        lock.unlock()
    }
    func all() -> [[Double]] {
        lock.lock()
        defer { lock.unlock() }
        return costs
    }
}

/// `Simplex(.primal)` as a node engine, every call forwarded; the costs of each problem a
/// worker is made for are recorded, in the order of the calls.
private struct GroupCostRecordingSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = SimplexEngine

    var inner = Simplex(.primal)
    let log = GroupCostLog()

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        try await inner.solve(problem, context: context)
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> SimplexEngine {
        log.add(lp.c)
        return inner.makeWorker(lp: lp, context: context)
    }

    func solveRoot(_ w: inout SimplexEngine, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        try await inner.solveRoot(&w, gate: &gate)
    }

    func solveNode(
        _ w: inout SimplexEngine, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        try await inner.solveNode(
            &w, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing SimplexEngine) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker)
    }
}

// MARK: - Findings

@Suite struct ReviewUNB01GroupFindingTests {
    /// **High. A bounded model is answered `.unbounded`: the ray is one only within the
    /// tolerance of `rayCheck`** (`BranchAndBound.swift` 533 and 941, the check at the default
    /// tolerance 1e-7; the author's open choice 3, who had no model that tells the two apart).
    ///
    /// min −1e-6·x with x − w = 0 and (1 + δ)·x − w − y ≤ 0, δ = 1e-11, x ≥ 0 integer, w ≥ 0,
    /// y binary. The two rows give δ·x ≤ y ≤ 1: x ≤ 1e11, and the optimum is −1e5 at
    /// (1e11, 1e11, 1), which the incumbent rule admits and whose rows are exact in doubles.
    /// `BranchAndBound()` answers `.unbounded` with the point (0, 0, 1), the ray (1, 1, 0) and
    /// the warning "… prove the model unbounded". The ray's activity on the second row is
    /// 1.0e-11 where a ray's is at most 0: `rayCheck` at its default lets it pass (1.0e-11 is
    /// below 1e-7 times the row's terms, 2), `rayCheck(tolerance: 0)` refuses it with the
    /// excess 1.0e-11. The answer's own point moved 1e13 along the answer's own ray is refused
    /// by the incumbent rule (the row reads 99 against at most 0): this test's expectation.
    ///
    /// Measured for δ = 1e-11 … 1e-14, with the primal and the dual simplex, deterministic or
    /// not; for δ ≥ 1e-10 the answer is `.optimal`, as it should be (the simplex's second
    /// ratio pass finds the pivot of size δ; `rayCheck` alone would pass every δ up to 2e-7).
    /// Before the group the answer was `.infeasibleOrUnbounded` (the model is neither, but the
    /// status claimed less). HiGHS 1.16.1 with presolve off answers "Unbounded" on the same
    /// file, and with presolve on "Primal infeasible or unbounded".
    @Test func aRayThatIsOneOnlyWithinTheToleranceDoesNotMakeABoundedModelUnbounded() async throws {
        let delta = 1e-11, cost = 1e-6
        let lp = groupDense(
            c: [-cost, 0, 0], rows: [[1, -1, 0], [1 + delta, -1, -1]], rl: [0, -inf], ru: [0, 0],
            xl: [0, 0, 0], xu: [inf, inf, 1], integer: [0, 2])
        let feasibility = Simplex(.primal).searchTolerances.primalFeasibility
        // The controls: the optimum is a point, and nothing twice as far is one.
        #expect(IncumbentRule.admits([1e11, 1e11, 1], on: lp, feasibility: feasibility))
        #expect(lp.a.multiply([1e11, 1e11, 1]) == [0, 0] && lp.a.multiply([2e11, 2e11, 1]) == [0, 1])
        var context = SolveContext()
        context.timeLimit = 5
        let answer = try await BranchAndBound(nodeLimit: 5000).solve(lp, context: context)
        guard answer.status == .unbounded, let point = answer.primal, let ray = answer.root.primalRay else {
            return  // Not the false answer: nothing to show.
        }
        let far = zip(point, ray).map { $0 + 1e13 * $1 }
        #expect(
            IncumbentRule.admits(far, on: lp, feasibility: feasibility),
            "answered \(answer.status) with the point \(point) and the ray \(ray); exact excess of the ray \(String(describing: lp.rayCheck(ray, tolerance: 0))); the point moved 1e13 along the ray has the row activities \(lp.a.multiply(far)) and is no point of the model, whose optimum is \(-cost / delta)"
        )
    }

    /// **High. A model without an integer point is answered `.unbounded`: the "feasible
    /// point" misses a row of whole numbers by 1** (`BranchAndBound.swift` 892, the point is
    /// admitted by `IncumbentRule.admits`, whose row allowance is 1e-7 plus 2.2e-12 times the
    /// row's terms; `IncumbentRule.swift`, the line `let slack = …`).
    ///
    /// min −x, 2x − 2y = 1, x, y ≥ 1e12 integer: step 3's model moved away from zero. No
    /// integer point: 2x − 2y is even. `BranchAndBound()` answers `.unbounded` at the root with
    /// the point (1e12 + 1, 1e12), on which the row reads 2 (the answer's `violation.rows` is
    /// 1.0), within the allowance 2.2e-12 · 8e12 = 17.8. Every term is a whole number below
    /// 2^53: the activity is exact and the point is not one. It happens from bounds of about
    /// 1.13e11 on (measured: `.unbounded` at 1.2e11, 2e11, 5e11, 1e12, 1e13, 1e15; at 1e11 the
    /// search does not end). Before the group the answer was `.infeasibleOrUnbounded`, which
    /// is true. HiGHS: "Infeasible" (presolve on), "Primal infeasible or unbounded" (off).
    // Since PRE-23 the rule M3 decides this model at the root (`.infeasible`): the test is green and the defect is not repaired; its red twin is `ReviewPRE23SearchTwinFindingTests.aPointThatMissesARowByOneBehindAContinuousColumnDoesNotMakeAModelUnbounded` (2x − 2y + s = 1, s in [0, ½]).
    @Test func aPointThatMissesARowOfWholeNumbersByOneDoesNotMakeAModelUnbounded() async throws {
        let lp = groupDense(
            c: [-1, 0], rows: [[2, -2]], rl: [1], ru: [1], xl: [1e12, 1e12], xu: [inf, inf], integer: [0, 1])
        var context = SolveContext()
        context.timeLimit = 5
        let answer = try await BranchAndBound(nodeLimit: 100).solve(lp, context: context)
        #expect(
            answer.status != .unbounded,
            "answered \(answer.status) with the point \(String(describing: answer.primal)), row activity \(String(describing: answer.primal.map { lp.a.multiply($0) })) against the side 1, violation \(String(describing: answer.violation)); 2x − 2y = 1 has no integer point"
        )
    }

    /// **High. The same with ordinary numbers and the default cuts: a model without an
    /// integer point is answered `.unbounded` at a "point" near 1e15** (`BranchAndBound.swift`
    /// 892; `cuts: .default` is not the strategy's default).
    ///
    /// Seed 434 of the review's family A: six columns, three rows, coefficients between 0.1
    /// and 5, bounds between −2 and 2 or none. Its first row is
    /// −0.1·x0 + 0.3·x4 + 0.4·x5 = −1.15 on integer columns: ten times the left side is whole
    /// and ten times the right side is −11.5, so no integer point comes nearer than 0.05.
    /// HiGHS: "Infeasible". `BranchAndBound(cuts: .default, deterministic: true)` answers
    /// `.unbounded` with the point (0, 0, 1.07e15, 0, −7.57e14, 5.68e14), on which the row
    /// reads −1.4375: the search for a point went there and the incumbent rule's allowance
    /// (2.2e-12 of the row's terms, 4.5e14) took it. Without cuts the same model is not
    /// decided in 1,500 nodes in ten configurations. Before the group the answer with cuts
    /// was `.infeasibleOrUnbounded`. One of the 158 models of family A with an unbounded root.
    @Test func withCutsAPointNear1e15DoesNotMakeAnOrdinaryModelWithoutIntegerPointsUnbounded() async throws {
        let lp = groupFamilyA(seed: 434)
        // The control: the row, and that small integer points miss it by 0.05 or more.
        #expect(lp.rl[0] == lp.ru[0] && lp.rl[0] == -1.1500000000000001)
        var nearest = Double.infinity
        for x0 in 0...40 {
            for x4 in -40...2 {
                for x5 in 0...40 {
                    let activity = -0.1 * Double(x0) + 0.30000000000000004 * Double(x4) + 0.4 * Double(x5)
                    nearest = Swift.min(nearest, abs(activity - lp.rl[0]))
                }
            }
        }
        #expect(nearest > 0.049, "\(nearest)")
        var context = SolveContext()
        context.timeLimit = 10
        let answer = try await BranchAndBound(cuts: .default, nodeLimit: 1500, deterministic: true).solve(lp, context: context)
        #expect(
            answer.status != .unbounded,
            "answered \(answer.status) with the point \(String(describing: answer.primal)), row activities \(String(describing: answer.primal.map { lp.a.multiply($0) })) against the first row's side \(lp.rl[0])"
        )
    }

    /// **Not the group's; the cause of the finding above, and wider than the group.** The
    /// incumbent rule admits a point that misses a row of whole numbers by 1, once the row's
    /// terms sum to 4.5e11 or more (`IncumbentRule.swift`: slack = feasibility · unit +
    /// roundoff · Σ|a_ij x_j| with roundoff = 1e4 ulp = 2.2e-12). Here 2x − 2y = 1 at
    /// (1e12 + 1, 1e12): the activity is 2, computed without any rounding, and the rule says
    /// "feasible". With a bounded objective the same model is answered `.optimal` (min x + y:
    /// `.optimal` at (1e12, 1e12), measured, and so before the group); HiGHS: "Infeasible".
    /// On the review's family with an oracle the same allowance gave two answers `.optimal`
    /// on models without a point, with the default cuts (points near 9e15; seeds C517, C1269
    /// of `group/scratch/oracle-1.txt`); their roots are not unbounded and the group's code is
    /// not reached.
    @Test func theIncumbentRuleRefusesAPointThatMissesAnExactRowByOne() {
        let lp = groupDense(
            c: [1, 1], rows: [[2, -2]], rl: [1], ru: [1], xl: [1e12, 1e12], xu: [inf, inf], integer: [0, 1])
        let point: [Double] = [1e12 + 1, 1e12]
        #expect(lp.a.multiply(point) == [2])
        #expect(
            !IncumbentRule.admits(point, on: lp, feasibility: Simplex(.primal).searchTolerances.primalFeasibility),
            "the rule admits \(point) on 2x − 2y = 1, where the row reads \(lp.a.multiply(point))")
    }
}

// MARK: - Confirmations

@Suite struct ReviewUNB01GroupConfirmationTests {
    /// Unchanged elsewhere, by one bit. 111 answers of family A whose root is not unbounded
    /// (ids 0..<40, four configurations: see `groupFingerprint`), each hashed over everything
    /// the answer says and the events it sent. The numbers were taken from a build with
    /// `BranchAndBound.swift` and `SearchTree.swift` as they were before the group (the
    /// review's `base/` files) and are the same with the group's files. Since PRE-23 the runs
    /// are made without the rule `.integerRows` (see `groupFingerprint`): the hashes are those
    /// of before the rule and are not recorded again.
    ///
    /// The whole measurement (not repeated here): 600 models in 11 configurations (primal and
    /// dual, both presolve modes, cuts off and on, deterministic with 1 and 4 threads, not
    /// deterministic with 1 and 4 threads); of the answers behind a root that is not
    /// unbounded 5,073 are the same to the last bit and one to 1e-9 (a parallel run), none
    /// differs.
    @Test func answersBehindARootThatIsNotUnboundedAreThoseFromBeforeTheGroup() async throws {
        let pins: [(id: UInt64, configuration: Int, hash: UInt64)] = [
        (0, 0, 0x83bf0351e78d6bf7), (0, 3, 0x198859e4c1a557c4), (0, 4, 0x9aba8d9b7024777a),
        (0, 7, 0x83bf0351e78d6bf7), (1, 3, 0x91215014ec5932f4), (3, 0, 0xb6cf8982b0ea8e2),
        (3, 3, 0x8bbd01c22bc62b26), (3, 4, 0xb6cf8982b0ea8e2), (3, 7, 0xb6cf8982b0ea8e2), (4, 3, 0xfa91b02120b9c1fd),
        (5, 0, 0xbf0ce797273c50b6), (5, 3, 0x31ea2124d50b9c32), (5, 4, 0xbf0ce797273c50b6),
        (5, 7, 0xbf0ce797273c50b6), (6, 0, 0x5c53e12707f40dd), (6, 3, 0xd7a50b9cf1a49dbf), (6, 4, 0x5c53e12707f40dd),
        (6, 7, 0x5c53e12707f40dd), (8, 0, 0xa78b693be93ee019), (8, 3, 0x9f4957f9462f96f9),
        (8, 4, 0xa78b693be93ee019), (8, 7, 0xa78b693be93ee019), (9, 0, 0xc42e318731a92f98),
        (9, 3, 0xe43583cc32a2e68c), (9, 4, 0xc42e318731a92f98), (9, 7, 0xc42e318731a92f98),
        (10, 0, 0x5476109b2820e61c), (10, 3, 0x4780adb8ad233949), (10, 4, 0x5476109b2820e61c),
        (10, 7, 0x5476109b2820e61c), (11, 0, 0xc6ba4abe411057a), (11, 3, 0xd71ad06ebdbb11ab),
        (11, 4, 0xc6ba4abe411057a), (11, 7, 0xc6ba4abe411057a), (12, 0, 0x3dc4924f0598479a),
        (12, 3, 0xbd01a78888b8be58), (12, 4, 0x3dc4924f0598479a), (12, 7, 0x3dc4924f0598479a),
        (13, 0, 0x9ea717faa37ecae0), (13, 3, 0xe9841d5e52df305c), (13, 4, 0x9ea717faa37ecae0),
        (13, 7, 0x9ea717faa37ecae0), (14, 0, 0x738307a6bf875e70), (14, 3, 0x155c806a00728888),
        (14, 4, 0x738307a6bf875e70), (14, 7, 0x738307a6bf875e70), (15, 0, 0xc72895b884f83009),
        (15, 3, 0x1a723121be7d8663), (15, 4, 0xc72895b884f83009), (15, 7, 0xc72895b884f83009),
        (16, 0, 0x196f073d78321222), (16, 3, 0x47eea2d9b5eb1cda), (16, 4, 0xe498988536e08b7b),
        (16, 7, 0x196f073d78321222), (17, 0, 0x3542862408d44ef7), (17, 3, 0x92dd25208f81777b),
        (17, 4, 0x3542862408d44ef7), (17, 7, 0x3542862408d44ef7), (19, 0, 0xcceae667a6e818a),
        (19, 3, 0x8559a12cd315cc02), (19, 4, 0xcceae667a6e818a), (19, 7, 0xcceae667a6e818a),
        (21, 0, 0x33ee9c88ff06e288), (21, 3, 0xaeee20444565fb98), (21, 4, 0xc4378686e46cbf9b),
        (21, 7, 0x33ee9c88ff06e288), (22, 0, 0x68ec3342d8f6d12e), (22, 3, 0xa4d1ad89bbbb865a),
        (22, 4, 0x68ec3342d8f6d12e), (22, 7, 0x68ec3342d8f6d12e), (23, 0, 0xbba2e0ade749c91e),
        (23, 3, 0xbd5dea5da5a99fcf), (23, 4, 0x756fe8eab64e74d1), (23, 7, 0xbba2e0ade749c91e),
        (24, 0, 0xf0769d1c8c649b75), (24, 3, 0xd6d8d3f5c6bc4699), (24, 4, 0x361ff0a911f481c1),
        (24, 7, 0xf0769d1c8c649b75), (25, 0, 0x932911c852b71579), (25, 3, 0x659dd938ef9e4d7b),
        (25, 4, 0x932911c852b71579), (25, 7, 0x932911c852b71579), (28, 0, 0x161ff10f6ef6bd0b),
        (28, 3, 0x7139a71e93e9d50b), (28, 4, 0x161ff10f6ef6bd0b), (28, 7, 0x161ff10f6ef6bd0b),
        (29, 0, 0x1ccaa0f75e78028a), (29, 3, 0x9522629ea0e81e51), (29, 4, 0x1ccaa0f75e78028a),
        (29, 7, 0x1ccaa0f75e78028a), (30, 0, 0xe9934475a61e62d4), (30, 3, 0x795585535cb36d22),
        (30, 4, 0xe9934475a61e62d4), (30, 7, 0xe9934475a61e62d4), (33, 0, 0x1fc9b44630db60b9),
        (33, 3, 0xc668bba9b8442a49), (33, 4, 0xcffe4c60eeae2a11), (33, 7, 0x1fc9b44630db60b9),
        (36, 3, 0xfc2da18e4b3c8050), (37, 0, 0x45d9e9286e0698fa), (37, 3, 0x4dacfa2aaf45d49c),
        (37, 4, 0x45d9e9286e0698fa), (37, 7, 0x45d9e9286e0698fa), (38, 0, 0x628ce62cdf41dad2),
        (38, 3, 0x19a2041bd6e79ecf), (38, 4, 0x628ce62cdf41dad2), (38, 7, 0x628ce62cdf41dad2),
        (39, 0, 0x3697ada8b7c73982), (39, 3, 0x700c280172b412e2), (39, 4, 0x3697ada8b7c73982),
        (39, 7, 0x3697ada8b7c73982),
        ]
        var different: [String] = []
        for pin in pins {
            let (root, hash) = try await groupFingerprint(groupFamilyA(seed: pin.id), configuration: pin.configuration)
            if root == .unbounded || hash != pin.hash {
                different.append("A\(pin.id)/\(pin.configuration): root \(root), hash \(String(hash, radix: 16))")
            }
        }
        #expect(pins.count == 111)
        #expect(different.isEmpty, "\(different)")
    }

    /// Behind an unbounded root every definite answer certifies itself, on every path to the
    /// new code. Family B (whole numbers, integer columns without upper bounds), 40 seeds of
    /// each of its four kinds, in seven configurations: the default search (all threads), the
    /// deterministic one, the dual simplex, the interior point, the default cuts, plain
    /// branching without heuristics, and `presolve: .reduce`; node limit 100.
    ///
    /// - `.unbounded`: the model has its planted point; the answer's point is whole and meets
    ///   every bound and row to the last bit; the root's ray, scaled to whole numbers, meets
    ///   the ray conditions without a tolerance.
    /// - `.infeasible`: the model is one whose row has no solution by its gcd.
    /// - No model is answered `.unbounded` in one configuration and `.infeasible` in another.
    /// - `.reduce` never answers `.unbounded` on these (its root's ray is not read).
    ///
    /// Measured: 567 answers `.unbounded`, 72 `.infeasible`, 334 undecided at the node limit,
    /// 147 behind a bounded relaxation; none wrong. Of the 567 rays, 7 do not pass
    /// `rayCheck(tolerance: 0)` as doubles though they are rays (entries such as 92/101): a
    /// check without a tolerance, the other reading of the author's open choice 3, would
    /// refuse these healthy answers.
    ///
    /// Since PRE-23 the default root presolve proves the gcd rows of kind 1 infeasible (rule
    /// M3) in every configuration. Measured since (2026-12-22, twice): 567 answers
    /// `.unbounded`, 280 `.infeasible` (the 40 models of kind 1 in all seven configurations),
    /// 126 undecided at the node limit, 147 behind a bounded relaxation, 7 rays not exact as
    /// doubles; none wrong. The test is about the default and keeps it; two floors moved with
    /// the counts, each a little below what was measured, as before (until PRE-23:
    /// infeasible ≥ 60 of 72 measured, undecided ≥ 250 of 334; now ≥ 240 of 280 and ≥ 95 of
    /// 126; unbounded ≥ 500 and other ≥ 100 stand, their counts are the same).
    @Test func everyDefiniteAnswerBehindAnUnboundedRootCertifiesItself() async throws {
        typealias Run = @Sendable (CompiledLP) async throws -> (SolveRecord, [Double]?, SolveStatus)
        func simplex(_ strategy: BranchAndBound<Simplex>, threads: Int? = 1) -> Run {
            { lp in
                var context = SolveContext()
                context.threads = threads
                let a = try await strategy.solve(lp, context: context)
                return (a.base, a.root.primalRay, a.root.status)
            }
        }
        let interior: Run = { lp in
            let a = try await BranchAndBound(engine: InteriorPoint(), nodeLimit: 100, deterministic: true).solve(lp)
            return (a.base, a.root.crossover?.primalRay, a.root.status)
        }
        let configurations: [(String, Run)] = [
            ("default", simplex(BranchAndBound(nodeLimit: 100), threads: nil)),
            ("deterministic", simplex(BranchAndBound(nodeLimit: 100, deterministic: true))),
            ("dual", simplex(BranchAndBound(engine: Simplex(.dual), nodeLimit: 100, deterministic: true))),
            ("interior point", interior),
            ("cuts", simplex(BranchAndBound(cuts: .default, nodeLimit: 100, deterministic: true))),
            ("plain", simplex(BranchAndBound(branching: .mostFractional, heuristics: .none, nodeLimit: 100, deterministic: true))),
            ("reduce", simplex(BranchAndBound(presolve: .reduce, nodeLimit: 100, deterministic: true))),
        ]
        var wrong: [String] = []
        var unbounded = 0, infeasible = 0, undecided = 0, other = 0, onlyWithinTheTolerance = 0
        for kind in 0..<4 {
            for id in 0..<UInt64(40) {
                let (lp, plant) = groupFamilyB(seed: id, kind: kind)
                var statuses: Set<String> = []
                for (name, run) in configurations {
                    let (answer, ray, root) = try await run(lp)
                    let label = "B\(kind).\(id) \(name)"
                    switch answer.status {
                    case .unbounded:
                        unbounded += 1
                        statuses.insert("unbounded")
                        if name == "reduce" { wrong.append("\(label): .unbounded under .reduce") }
                        if plant == nil { wrong.append("\(label): .unbounded on a model without an integer point") }
                        if !(answer.primal.map { groupExactlyFeasible($0, lp) } ?? false) {
                            wrong.append("\(label): the point \(String(describing: answer.primal)) is not one")
                        }
                        if root == .unbounded {
                            if !(ray.flatMap { groupWholeRay($0) }.map { groupExactRay($0, lp) } ?? false) {
                                wrong.append("\(label): the ray \(String(describing: ray)) is not one")
                            }
                            if let ray, lp.rayCheck(ray, tolerance: 0) != nil { onlyWithinTheTolerance += 1 }
                        } else {
                            wrong.append("\(label): .unbounded behind a root \(root)")
                        }
                    case .infeasible:
                        infeasible += 1
                        statuses.insert("infeasible")
                        if plant != nil { wrong.append("\(label): .infeasible on a model with the point \(plant!)") }
                    case .infeasibleOrUnbounded:
                        undecided += 1
                    default:
                        other += 1
                        // A bounded relaxation (kind 3, or a presolve that bounds it): a point
                        // that is returned is one.
                        if let point = answer.primal, !groupExactlyFeasible(point, lp) {
                            wrong.append("\(label): \(answer.status) with a point that is not one")
                        }
                        if answer.status == .optimal, plant == nil { wrong.append("\(label): .optimal without a point") }
                    }
                }
                if statuses.count > 1 { wrong.append("B\(kind).\(id): \(statuses.sorted())") }
            }
        }
        #expect(wrong.isEmpty, "\(wrong.prefix(8))")
        // Not vacuous. The default search runs on all threads, so its share of the counts
        // can move by a few from run to run: bounds, not equalities.
        #expect(
            unbounded >= 500 && infeasible >= 240 && undecided >= 95 && other >= 100 && onlyWithinTheTolerance >= 1,
            "unbounded \(unbounded), infeasible \(infeasible), undecided \(undecided), other \(other), rays that are not exact as doubles \(onlyWithinTheTolerance)")
    }

    /// The measurement behind the report's account of the default search, pinned where it is
    /// reproducible (one worker; the counts of the search with all threads vary from run to
    /// run). Family B, the search for a point as `feasibilitySearch` runs it, node limit
    /// 500, on the first 60 seeds of the kinds with a planted point (149 models with an
    /// unbounded relaxation) and the first 25 of the kind without one. Models left without a
    /// point at the limit:
    ///
    /// - zero costs (the group's): 4 of 149 with the deterministic search, 4 with the default
    ///   node selection;
    /// - costs bounded below on the box (the repair the step 2 review names): 10 of 149 with
    ///   the deterministic search (more, not fewer), 0 with the default node selection;
    /// - no integer point (kind 1): 8 of 25 proved infeasible, 17 open at the limit, and so
    ///   with either cost (measured apart, in release, on 99 models: 38 or 39 proved within
    ///   2,000 nodes, the rest open). Since PRE-23 this part runs without the rule
    ///   `.integerRows`, which proves all 25 at the root; the other parts keep the default.
    ///
    /// No search returns a point that is not one, and none calls a model with a point
    /// infeasible. The whole measurement (release, node limit 5,000, 731 models with a point):
    /// zero costs leave 25 without a point on one worker, 6 on two, 0 on eight (the default
    /// here); costs bounded below leave 51 with the deterministic search and 0 with the
    /// default node selection on one, two and eight workers.
    @Test func theSearchForAPointOnTheReviewsFamily() async throws {
        var stuck: [String: Int] = [:]
        var false_: [String] = []
        for kind in [0, 2, 3] {
            for id in 0..<UInt64(60) {
                let (lp, plant) = groupFamilyB(seed: id, kind: kind)
                guard plant != nil else { continue }
                if kind == 3 {
                    // Only the seeds whose relaxation is unbounded.
                    let root = try await Simplex(.primal).solve(lp.relaxed())
                    guard root.status == .unbounded else { continue }
                }
                stuck["models", default: 0] += 1
                for mode in [0, 1] {
                    for deterministic in [true, false] {
                        let r = try await groupInnerSearch(lp, mode: mode, nodeLimit: 500, deterministic: deterministic)
                        let key = "\(mode == 0 ? "zero" : "bounded") \(deterministic ? "deterministic" : "best-bound")"
                        if let point = r.point {
                            if !groupExactlyFeasible(point, lp) { false_.append("B\(kind).\(id) \(key): \(point)") }
                        } else {
                            stuck[key, default: 0] += 1
                            if r.status == .infeasible { false_.append("B\(kind).\(id) \(key): infeasible") }
                        }
                    }
                }
            }
        }
        var proved = 0, open = 0
        for id in 0..<UInt64(25) {
            let (lp, plant) = groupFamilyB(seed: id, kind: 1)
            guard plant == nil else { continue }
            let r = try await groupInnerSearch(
                lp, mode: 0, nodeLimit: 500, deterministic: true,
                presolveRules: Presolve.Options.Rules.all.subtracting(.integerRows))
            if r.point != nil { false_.append("B1.\(id): a point \(r.point!)") }
            if r.status == .infeasible { proved += 1 } else { open += 1 }
        }
        #expect(false_.isEmpty, "\(false_)")
        #expect(stuck["models"] == 149, "\(stuck)")
        #expect(stuck["zero deterministic"] == 4 && stuck["zero best-bound"] == 4, "\(stuck)")
        #expect(stuck["bounded deterministic"] == 10 && stuck["bounded best-bound"] == nil, "\(stuck)")
        #expect(proved == 8 && open == 17, "proved \(proved), open \(open)")
    }

    /// The two reviewers' models under each repair named in the reviews, on one worker so
    /// that the counts are reproducible. A budget is the node limit of 1,000 here.
    ///
    /// - Step 3's model (no integer point; since PRE-23 behind a continuous column, see
    ///   `groupStep3Model`): no cost ends the search; only a budget does, and then the answer
    ///   is the one from before the group (measured on the model of two columns: 1,000 nodes
    ///   in 0.02 s in release, 0.13 s in debug; without a budget 4,155,092 nodes in 120 s with
    ///   one node open, so the memory budget does not end it either).
    /// - Step 2's model (the point (4, 8, 5, 5, 9)): the deterministic search finds no point
    ///   in 1,000 nodes with either cost (nor in 3 s: 92,000 and 101,000 nodes); the default
    ///   node selection finds it after 42 nodes with the costs bounded below and not in 1,000
    ///   nodes with zero costs (with all threads: sometimes, after 184 to 2,235 nodes).
    @Test func theReviewersTwoModelsUnderEachRepair() async throws {
        var lines: [String] = []
        for (name, lp) in [("step3", groupStep3Model), ("step2", groupStep2Model)] {
            for mode in [0, 1] {
                for deterministic in [true, false] {
                    let r = try await groupInnerSearch(lp, mode: mode, nodeLimit: 1000, deterministic: deterministic)
                    lines.append("\(name) \(mode == 0 ? "zero" : "bounded") \(deterministic ? "deterministic" : "best-bound"): \(r.point == nil ? "none" : "point") \(r.nodes)")
                    if let point = r.point { #expect(groupExactlyFeasible(point, lp), "\(name): \(point)") }
                    #expect(r.status != .infeasible || name == "step3")
                }
            }
        }
        #expect(
            lines == [
                "step3 zero deterministic: none 1000", "step3 zero best-bound: none 1000",
                "step3 bounded deterministic: none 1000", "step3 bounded best-bound: none 1000",
                "step2 zero deterministic: none 1000", "step2 zero best-bound: none 1000",
                "step2 bounded deterministic: none 1000", "step2 bounded best-bound: point 42",
            ], "\(lines)")
        // The budget and the answer of the group as it stands: the old answer, at once.
        let started = Deadline.now
        let answer = try await BranchAndBound(nodeLimit: 1000).solve(groupStep3Model)
        #expect(answer.status == .infeasibleOrUnbounded && answer.warnings == ["the LP relaxation is unbounded"])
        #expect(secondsSince(started) < 5)
    }

    /// A limit of the caller that leaves no room for a search: node limits of 0 and 1 on
    /// step 3's model give the old answer at once (the search for a point runs under the
    /// strategy's node limit and ends on it). And a point that the deterministic search finds
    /// only after its restart at 1,000 nodes (family B, kind 0, seed 91: 1,009 nodes) is taken:
    /// the answer is `.unbounded` with a point that is one.
    @Test func nodeLimitsAndARestartOnThePathOfTheSearchForAPoint() async throws {
        for limit in [0, 1] {
            let started = Deadline.now
            let answer = try await BranchAndBound(nodeLimit: limit).solve(groupStep3Model)
            #expect(answer.status == .infeasibleOrUnbounded, "node limit \(limit): \(answer.status)")
            #expect(secondsSince(started) < 2, "node limit \(limit)")
        }
        let (lp, plant) = groupFamilyB(seed: 91, kind: 0)
        let inner = try await groupInnerSearch(lp, mode: 0, nodeLimit: 5000, deterministic: true)
        #expect(plant != nil && inner.nodes > 1000 && inner.nodes < 1100, "\(inner.nodes) nodes")
        let answer = try await BranchAndBound(deterministic: true).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status)")
        #expect(answer.primal.map { groupExactlyFeasible($0, lp) } ?? false, "\(String(describing: answer.primal))")
    }

    /// Seed 20 084 of the PRE-21 review's models (left unchecked by the step 4 review: a point
    /// with a row violation of 6.1e-5). The answer `.unbounded` is true: the model has its
    /// anchor, which meets every bound and row to the last bit, and the root's ray (the
    /// continuous column 5 alone, without a lower bound) passes `rayCheck(tolerance: 0)`.
    /// The point returned without the rules of M2 misses a row by 6.1e-5 where the row's
    /// terms sum to 5.2e11: one unit in the last place of the activity (1.2e-16 of the terms),
    /// which is what the incumbent rule's allowance is for. With the default rules the
    /// returned point is exact.
    @Test func seed20084IsUnboundedAndItsPointIsOneWithinOneUnitInTheLastPlace() async throws {
        let (lp, anchor) = PRE21ReviewModels.model(seed: 20_084, mixed: true, minimumCoefficient: 0)
        func worst(_ x: [Double]) -> (absolute: Double, relative: Double) {
            var activity = [Double](repeating: 0, count: lp.m)
            var magnitude = [Double](repeating: 0, count: lp.m)
            for j in 0..<lp.n {
                for k in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                    activity[Int(lp.a.rowIndex[k])] += lp.a.values[k] * x[j]
                    magnitude[Int(lp.a.rowIndex[k])] += abs(lp.a.values[k] * x[j])
                }
            }
            var result = (absolute: 0.0, relative: 0.0)
            for i in 0..<lp.m {
                let v = Swift.max(lp.rl[i] - activity[i], activity[i] - lp.ru[i], 0)
                result.absolute = Swift.max(result.absolute, v)
                result.relative = Swift.max(result.relative, v / Swift.max(1, magnitude[i]))
            }
            return result
        }
        #expect(worst(anchor).absolute == 0)
        #expect((0..<lp.n).allSatisfy { anchor[$0] >= lp.xl[$0] && anchor[$0] <= lp.xu[$0] })
        #expect(lp.integerColumns.allSatisfy { anchor[Int($0)] == anchor[Int($0)].rounded() })
        let m2: Presolve.Options.Rules = [.redundantRows, .forcingRows, .dominatedColumns]
        let with = try await BranchAndBound(deterministic: true).solve(lp)
        let without = try await BranchAndBound(deterministic: true, presolveRules: Presolve.Options.Rules.all.subtracting(m2)).solve(lp)
        for (label, answer) in [("default", with), ("without M2", without)] {
            #expect(answer.status == .unbounded, "\(label): \(answer.status)")
            #expect(answer.root.primalRay.map { lp.rayCheck($0, tolerance: 0) == nil } ?? false, "\(label): the ray")
            #expect(answer.root.primalRay.map { ray in ray.indices.allSatisfy { ray[$0] == 0 || $0 == 5 } } ?? false)
        }
        #expect(with.primal.map { worst($0).absolute } == 0)
        let off = without.primal.map { worst($0) }
        #expect(off.map { $0.absolute > 1e-5 && $0.absolute < 1e-4 && $0.relative < 2.3e-16 } ?? false, "\(String(describing: off))")
    }

    /// Custom `presolveRules` without `.integerRounding`, and the zero costs of the search for
    /// a point: rule P4 does not fix an integer column at a fractional bound, in either
    /// presolve mode, and no model with a point is called infeasible. x integer in [0.5, 5]
    /// with x + w ≤ 4.5 (nothing holds x from below once its cost is zero), z ≥ 0 integer in
    /// no row with the cost −1: the search for a point returns (1, 0, 0) and the answer is
    /// `.unbounded`; under `.reduce` the answer is the undecided one, as for every model.
    @Test func withoutIntegerRoundingAFractionalBoundIsNotTakenForAPoint() async throws {
        var rules = Presolve.Options.Rules.all
        rules.remove(.integerRounding)
        let lp = groupDense(
            c: [-1, 0, -1], rows: [[1, 1, 0]], rl: [-inf], ru: [4.5], xl: [0.5, 0, 0], xu: [5, inf, inf], integer: [0, 2])
        var context = SolveContext()
        context.timeLimit = 5
        for presolve in [MILPPresolve.boundsOnly, .reduce] {
            let strategy = BranchAndBound(presolve: presolve, deterministic: true, presolveRules: rules)
            let (outcome, point) = try await strategy.feasibilitySearch(lp, context: context)
            #expect(outcome == .feasible && point == [1, 0, 0], "\(presolve): \(outcome) \(String(describing: point))")
            let zero = try await strategy.solve(lp.withObjective([0, 0, 0]), context: context)
            #expect(zero.status == .optimal && zero.primal == [1, 0, 0], "\(presolve): \(zero.status)")
            let answer = try await strategy.solve(lp, context: context)
            #expect(answer.status == (presolve == .boundsOnly ? .unbounded : .infeasibleOrUnbounded), "\(presolve): \(answer.status)")
            #expect(answer.status != .infeasible)
        }
    }

    /// What the ray's check tolerates, on the healthy side of the finding. The model of the
    /// first finding with δ = 1e-8 and 1e-10 is answered `.optimal` with x ≈ 1/δ: the simplex
    /// finds the pivot of size δ and hands over no ray. `rayCheck` itself would let the
    /// direction (1, 1, 0) pass at its default tolerance for both (and for every δ up to
    /// 2e-7: the row's activity δ against 1e-7 times the row's terms, 2 + δ), and refuses it
    /// at tolerance 0 with the excess δ: the check is no second line behind the engine there.
    @Test func whatTheRaysCheckToleratesAndWhereTheEngineHoldsTheLine() async throws {
        for delta in [1e-8, 1e-10] {
            let lp = groupDense(
                c: [-1, 0, 0], rows: [[1, -1, 0], [1 + delta, -1, -1]], rl: [0, -inf], ru: [0, 0],
                xl: [0, 0, 0], xu: [inf, inf, 1], integer: [0, 2])
            #expect(lp.rayCheck([1, 1, 0]) == nil, "δ = \(delta)")
            let excess = lp.rayCheck([1, 1, 0], tolerance: 0)
            #expect(excess.map { abs($0 - delta) < 1e-3 * delta } ?? false, "δ = \(delta): \(String(describing: excess))")
            var context = SolveContext()
            context.timeLimit = 5
            let answer = try await BranchAndBound(nodeLimit: 5000).solve(lp, context: context)
            #expect(answer.status == .optimal, "δ = \(delta): \(answer.status)")
            #expect(answer.objectiveValue.map { abs($0 + 1 / delta) < 1e-6 / delta } ?? false, "δ = \(delta): \(String(describing: answer.objectiveValue))")
        }
        let wide = groupDense(
            c: [-1, 0, 0], rows: [[1, -1, 0], [1 + 1.9e-7, -1, -1]], rl: [0, -inf], ru: [0, 0],
            xl: [0, 0, 0], xu: [inf, inf, 1], integer: [0, 2])
        #expect(wide.rayCheck([1, 1, 0]) == nil)
        let narrow = groupDense(
            c: [-1, 0, 0], rows: [[1, -1, 0], [1 + 2.1e-7, -1, -1]], rl: [0, -inf], ru: [0, 0],
            xl: [0, 0, 0], xu: [inf, inf, 1], integer: [0, 2])
        #expect(narrow.rayCheck([1, 1, 0]) != nil)
    }

    /// What a caller sees of a search for a point that does not end (step 3's model, here
    /// under a time limit of 0.3 s so that the test ends): the event `.started`, then nothing
    /// until the limit, then `.finished` with the answer from before the group. No `.nodes`
    /// event (the search for a point is silenced, row UNB-01.2), no incumbent, and the answer
    /// counts no node and no LP iteration though tens of thousands were processed. A caller
    /// with a progress listener cannot tell this call from one that hangs. Before the group
    /// the same two events came at once.
    ///
    /// (Read again with the repair of the search for a point, §13.17 item 105: until then the model was
    /// `groupStep3Model`. Its search now ends by its own limit of 1,040 nodes, about when this limit of 0.3 s comes,
    /// and then with a second warning. What a caller sees of a search that is still running is asked on a tree that
    /// ends after far more nodes, `PointSearchTests.long`; a caller still sees nothing of it until the limit.)
    @Test func whatACallerSeesOfASearchForAPointThatDoesNotEnd() async throws {
        let log = GroupEventLog()
        var context = SolveContext()
        context.timeLimit = 0.3
        context.progress = { log.add($0) }
        let started = Deadline.now
        let answer = try await BranchAndBound().solve(PointSearchTests.long, context: context)
        let seconds = secondsSince(started)
        let events = log.all()
        #expect(answer.status == .infeasibleOrUnbounded && answer.warnings == ["the LP relaxation is unbounded"])
        #expect(seconds >= 0.25, "the search ran to the limit: \(seconds) s")
        #expect(events.count == 2, "\(events)")
        #expect(events.first?.hasPrefix("started") ?? false, "\(events)")
        #expect(events.last == "finished(infeasibleOrUnbounded)", "\(events)")
        #expect(answer.nodesProcessed == 0 && answer.lpIterations == 0 && answer.incumbents == 0)
    }

    /// Kills the mutant "the zero objective is not zero" in its mildest form (the costs of the
    /// search for a point are 1e-9 times the model's: the group's suite and the four step
    /// suites pass with it). Every LP a search hands its node engine is recorded with its
    /// costs: the first is the model's (cost −1 on z), and every one after it, the search for
    /// a point's, has no cost at all.
    @Test func theSearchForAPointHasNoCostAtAll() async throws {
        let lp = groupDense(
            c: [2, 3, -1], rows: [[1, 1, 0]], rl: [1], ru: [1], xl: [0, 0, 0], xu: [1, 1, inf], integer: [0, 1, 2])
        let engine = GroupCostRecordingSimplex()
        let answer = try await BranchAndBound(engine: engine, deterministic: true).solve(lp)
        #expect(answer.status == .unbounded, "\(answer.status)")
        let costs = engine.log.all()
        #expect(costs.count >= 2 && costs.first == [2, 3, -1], "\(costs)")
        #expect(costs.dropFirst().allSatisfy { $0 == [0, 0, 0] }, "\(costs)")
    }
}
