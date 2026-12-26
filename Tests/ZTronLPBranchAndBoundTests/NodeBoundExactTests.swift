// The bound a node engine hands to the search (specification v0.2 §4.4, "The bound of a node"),
// judged without rounding.
//
// Why this file is here. The group review of DEF-01 (2026-12-24, finding N1, later graded high)
// found nodes whose bound was above the node's LP "alone", by 1e-3 relative, and its test
// `ReviewDEF01GroupFindingTests.noBoundOfAnOptimalNodeIsAboveTheNodesOptimum` is red on one of
// them. The bounds are right and the references were not. The rows of those models come in pairs
// that are parallel to 1e-9, so the multipliers at the optimum reach 3e8 and more, and a miss of
// 1e-9 on one row moves the optimum by tenths:
// - A solve in doubles ends on a vertex that misses a row by less than its tolerance. On the
//   node of `hard_parallel_35` HiGHS 1.16.1 and both solves of the package without presolve say
//   185.32784. Their bases are dual feasible exactly and primal feasible only within the
//   tolerance: each misses one row of the pair c21, c22 by 1.4e-9. The optimum is 185.50860766,
//   on the basis that the node engine had ended on.
// - `glpsol --exact` (GLPK 5.0) says 185.32784 too, and it is exact on other numbers than those of
//   the file: on the two rows x + y = 1 and (1 + 1e-11)·x + y = 1 + 5e-12, whose one solution is
//   x = 1/2, it finds x = 0.
//
// So nothing here compares a bound with another solve. By weak duality any row multipliers y
// prove a lower bound of the problem (`verification/lean/DualBound.lean`, `weak_duality`), and
// `NodeBoundProof` works that bound out of the engine's own multipliers with no rounding at
// all: a bound handed over that is no larger is at or below the optimum.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

// MARK: - Sums without rounding

/// A sum of products of up to three doubles with no rounding: a fixed-point number over the whole
/// range of such a product, in limbs of 32 bits that take up to 2^31 additions.
struct NodeBoundExactSum {
    /// The lowest limb counts 2^-offset: a product of three doubles has no place below 2^-3222.
    private static let offset = 3232
    private static let mask: UInt64 = 0xFFFF_FFFF
    private var limbs = [Int64](repeating: 0, count: 206)
    /// The limbs that were added to are among these.
    private var first = 206, last = -1

    private static func split(_ d: Double) -> (digits: UInt64, exponent: Int) {
        let raw = Int(d.exponentBitPattern)
        return raw == 0 ? (d.significandBitPattern, -1074) : (d.significandBitPattern | (1 << 52), raw - 1075)
    }

    /// Adds a·b·c.
    mutating func add(_ a: Double, _ b: Double = 1, _ c: Double = 1) {
        precondition(a.isFinite && b.isFinite && c.isFinite)
        if a == 0 || b == 0 || c == 0 { return }
        let (ma, ea) = Self.split(a), (mb, eb) = Self.split(b), (mc, ec) = Self.split(c)
        let negative = ((a < 0) != (b < 0)) != (c < 0)
        // 53 + 53 + 53 bits: the product fills three words, the highest with 31 bits.
        let two = ma.multipliedFullWidth(by: mb)
        let low = two.low.multipliedFullWidth(by: mc)
        let high = two.high.multipliedFullWidth(by: mc)
        let (middle, carried) = low.high.addingReportingOverflow(high.low)
        let top = high.high + (carried ? 1 : 0)
        let position = ea + eb + ec + Self.offset
        let shift = UInt64(position % 32)
        var k = position / 32
        var carry: UInt64 = 0
        first = Swift.min(first, k)
        for word in [low.low & Self.mask, low.low >> 32, middle & Self.mask, middle >> 32, top, 0] {
            let shifted = (word << shift) | carry
            carry = shifted >> 32
            let digit = Int64(shifted & Self.mask)
            limbs[k] += negative ? -digit : digit
            last = Swift.max(last, k)
            k += 1
        }
    }

    /// The sum times `sign` in digits from 0 to 2^32 − 1, the lowest first, and what is carried
    /// beyond the highest: negative exactly where that product is.
    private func digits(times sign: Int64) -> (digits: [Int64], carry: Int64) {
        var digits: [Int64] = []
        var carry: Int64 = 0
        guard first <= last else { return (digits, 0) }
        digits.reserveCapacity(last - first + 2)
        for k in first...last {
            let value = sign * limbs[k] + carry
            let digit = value & 0xFFFF_FFFF
            digits.append(digit)
            carry = (value - digit) >> 32
        }
        return (digits, carry)
    }

    /// −1, 0 or 1: the sign of the sum.
    var sign: Int {
        let (digits, carry) = digits(times: 1)
        if carry != 0 { return carry < 0 ? -1 : 1 }
        return digits.contains { $0 != 0 } ? 1 : 0
    }

    /// The sum as a double, to within a few units in its last place.
    var rounded: Double {
        let sign = self.sign
        var (digits, carry) = digits(times: Int64(sign))
        digits.append(carry)
        guard sign != 0, let top = digits.lastIndex(where: { $0 != 0 }) else { return 0 }
        var total = 0.0
        for k in Swift.max(0, top - 3)...top { total += scalbn(Double(digits[k]), 32 * (first + k) - Self.offset) }
        return Double(sign) * total
    }
}

// MARK: - What multipliers prove

/// What row multipliers prove of a problem (in its minimization form), without rounding.
enum NodeBoundProof {
    /// Column bounds that hold at every point of `lp` that costs less than `target`. The bounds
    /// of `lp` stay as they are; one it has not is made from the objective, read as a row: the
    /// other columns cost at least the least their bounds allow, so what a column of positive cost
    /// may add below `target` limits it above, and one of negative cost below
    /// (`verification/lean/NodePropagation.lean`, `implied_upper_pos`). The doubles are moved outward
    /// by 1e-9 of everything summed, far more than they are rounded by. Where some column can lower
    /// the objective without end, or has no cost, its bound stays missing.
    static func box(of lp: CompiledLP, below target: Double) -> (lower: [Double], upper: [Double]) {
        var (lower, upper) = (lp.xl, lp.xu)
        var least = 0.0
        var size = 1 + abs(target) + abs(lp.c0)
        for j in 0..<lp.n where lp.c[j] != 0 {
            let term = lp.c[j] * (lp.c[j] > 0 ? lp.xl[j] : lp.xu[j])
            guard term.isFinite else { return (lower, upper) }
            least += term
            size += abs(term)
        }
        let room = Swift.max(0, target - lp.c0 - least) + 1e-9 * size
        for j in 0..<lp.n {
            if lp.c[j] > 0, upper[j] == .infinity { upper[j] = lower[j] + room / lp.c[j] * (1 + 1e-9) }
            if lp.c[j] < 0, lower[j] == -.infinity { lower[j] = upper[j] + room / lp.c[j] * (1 + 1e-9) }
        }
        return (lower, upper)
    }

    /// How far `bound` is above what the multipliers `y` prove of `lp` by weak duality. At most 0:
    /// it is proved that no point of `lp` costs less than `bound`. One that did would lie in
    /// `box(of:below:)` (`N1a_points_below_kept`), and over that box the multipliers prove `bound`
    /// (`weak_duality`). Above 0: these multipliers do not prove it, and none do where `bound` is
    /// above the optimum. `nil` where a multiplier leans on a bound that not even the objective
    /// gives.
    ///
    /// A multiplier that leans on a side its row does not have is read as 0, as the engine's bound
    /// reads it: any multipliers prove a bound.
    static func excess(of bound: Double, on lp: CompiledLP, y given: [Double]) -> Double? {
        guard bound.isFinite, given.count == lp.m, given.allSatisfy(\.isFinite) else { return nil }
        var y = given
        for i in 0..<lp.m where (y[i] > 0 && !lp.rl[i].isFinite) || (y[i] < 0 && !lp.ru[i].isFinite) { y[i] = 0 }
        let (lower, upper) = box(of: lp, below: bound)
        var left = NodeBoundExactSum()  // `bound` less what is proved
        left.add(bound)
        left.add(-lp.c0)
        for i in 0..<lp.m where y[i] != 0 { left.add(-y[i], y[i] > 0 ? lp.rl[i] : lp.ru[i]) }
        for j in 0..<lp.n {
            let entries = lp.a.colStart[j]..<lp.a.colStart[j + 1]
            var reducedCost = NodeBoundExactSum()
            reducedCost.add(lp.c[j])
            for p in entries { reducedCost.add(-lp.a.values[p], y[Int(lp.a.rowIndex[p])]) }
            let sign = reducedCost.sign
            if sign == 0 { continue }
            let side = sign > 0 ? lower[j] : upper[j]
            guard side.isFinite else { return nil }
            left.add(-lp.c[j], side)
            for p in entries { left.add(lp.a.values[p], y[Int(lp.a.rowIndex[p])], side) }
        }
        return left.rounded
    }

    /// By how much `x` misses the row or the column bound of `lp` it misses most, without
    /// rounding, and which one: 0 only for a point of `lp`.
    static func miss(of x: [Double], on lp: CompiledLP) -> (by: Double, at: String) {
        var worst = (by: 0.0, at: "nothing")
        func look(_ by: Double, _ name: String) { if by > worst.by { worst = (by, name) } }
        var rows = [NodeBoundExactSum](repeating: NodeBoundExactSum(), count: lp.m)
        for j in 0..<lp.n {
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { rows[Int(lp.a.rowIndex[p])].add(lp.a.values[p], x[j]) }
            look(lp.xl[j] - x[j], "column x\(j + 1)")
            look(x[j] - lp.xu[j], "column x\(j + 1)")
        }
        for i in 0..<lp.m {
            for (side, below) in [(lp.rl[i], true), (lp.ru[i], false)] where side.isFinite {
                var over = rows[i]
                over.add(-side)
                look(below ? -over.rounded : over.rounded, "row c\(i + 1)")
            }
        }
        return worst
    }
}

// MARK: - The judged engine

/// What the judge of `NodeBoundJudgedSimplex` saw; shared by the workers of one search.
final class NodeBoundRecord: @unchecked Sendable {
    /// One LP that handed over a bound, with the multipliers the engine held.
    struct Judged: Sendable {
        let end: String
        let lp: CompiledLP
        let bound: Double
        let objective: Double?
        let y: [Double]
        /// `NodeBoundProof.excess(of: bound, on: lp, y: y)`.
        let excess: Double?
        /// Above what the multipliers prove by more than `CompiledLP.dualBound` says it may be: it
        /// is the double nearest to its sum, and that sum is off by second order in the rounding
        /// unit. One unit in the last place is twice the first and room for the second.
        var isAbove: Bool { excess.map { $0 > Swift.max(1, abs(bound)).ulp } ?? false }
        var line: String {
            "\(end): bound \(bound), above what its multipliers prove by \(excess.map { "\($0)" } ?? "?"), objective \(objective.map { "\($0)" } ?? "-")"
        }
    }

    private let lock = NSLock()
    /// How many LPs were judged, by how they ended.
    private(set) var counts: [String: Int] = [:]
    private(set) var above: [Judged] = []
    private(set) var unjudged: [Judged] = []
    /// The largest excess, relative to max(1, |its bound|).
    private(set) var largest = -Double.infinity
    /// Every judged LP, where the test asks for them.
    private(set) var kept: [Judged] = []
    let keeps: Bool

    init(keeps: Bool = false) { self.keeps = keeps }

    var total: Int { counts.values.reduce(0, +) }

    func take(_ judged: Judged) {
        lock.lock()
        defer { lock.unlock() }
        counts[judged.end, default: 0] += 1
        if keeps { kept.append(judged) }
        guard let excess = judged.excess else { return unjudged.append(judged) }
        largest = Swift.max(largest, excess / Swift.max(1, abs(judged.bound)))
        if judged.isAbove { above.append(judged) }
    }
}

struct NodeBoundJudgeWorker: ~Copyable {
    var engine: SimplexEngine
    let lp: CompiledLP
}

/// `Simplex` as the node engine of a search, every answer handed on unchanged. The bound of every
/// LP is judged on the way: the root's, a node's, a branching probe's, and the one the tree makes
/// of a node it solves whole (`TreeSearch.solveWhole`, whose lines `solve` repeats). As in the
/// review's audit, whose searches these are, the engine's rays and duals are not handed on: the
/// switches that read them are off in every search here.
struct NodeBoundJudgedSimplex: NodeLPStrategy {
    typealias State = Basis
    typealias Worker = NodeBoundJudgeWorker

    let inner: Simplex
    let record: NodeBoundRecord

    private func judge(_ end: String, _ bound: Double?, objective: Double?, y: [Double]?, on lp: CompiledLP) {
        guard let bound, bound.isFinite, let y else { return }
        record.take(
            .init(end: end, lp: lp, bound: bound, objective: objective, y: y, excess: NodeBoundProof.excess(of: bound, on: lp, y: y)))
    }

    private func judge(_ result: NodeLPResult<Basis>, _ what: String, y: [Double]?, on lp: CompiledLP) {
        switch result.outcome {
        case .optimal(let objective, _, _): judge(what + " optimal", result.dualBound, objective: objective, y: y, on: lp)
        case .cutoff: judge(what + " cutoff", result.dualBound, objective: nil, y: y, on: lp)
        case .limit: judge(what + " limit", result.dualBound, objective: nil, y: y, on: lp)
        case .infeasible, .unbounded: break
        }
    }

    func solve(_ problem: CompiledLP, context: SolveContext) async throws -> SimplexAnalysis {
        let analysis = try await inner.solve(problem, context: context)
        if analysis.status == .optimal, let x = analysis.primal, let reported = analysis.reducedCosts {
            let reducedCosts = problem.sense == .maximize ? reported.map { -$0 } : reported
            let objective = problem.internalObjective(at: x)
            let checked = problem.checkedReducedCosts(
                reducedCosts, objective: objective, near: x, missing: problem.missingBoundsInSearch)
            judge("whole", checked?.bound, objective: objective, y: Array(reducedCosts.dropFirst(problem.n)), on: problem)
        }
        return analysis
    }

    func makeWorker(lp: CompiledLP, context: SolveContext) -> NodeBoundJudgeWorker {
        NodeBoundJudgeWorker(engine: inner.makeWorker(lp: lp, context: context), lp: lp)
    }

    func solveRoot(_ w: inout NodeBoundJudgeWorker, gate: inout WorkGate) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveRoot(&w.engine, gate: &gate)
        judge(result, "root", y: w.engine.lastOutcome?.y, on: w.lp)
        return result
    }

    func solveNode(
        _ w: inout NodeBoundJudgeWorker, changes: [BoundChange], parent: Basis, cutoff: Double?, iterationLimit: Int,
        gate: inout WorkGate
    ) async throws -> NodeLPResult<Basis> {
        let result = try await inner.solveNode(
            &w.engine, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: iterationLimit, gate: &gate)
        judge(result, "node", y: w.engine.lastOutcome?.y, on: w.lp.applying(changes))
        return result
    }

    func probe(
        _ w: inout NodeBoundJudgeWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> Double? {
        try await countedProbe(&w, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate).bound
    }

    func countedProbe(
        _ w: inout NodeBoundJudgeWorker, changes: [BoundChange], parent: Basis, iterationLimit: Int, gate: inout WorkGate
    ) async throws -> ProbeResult {
        let result = try await inner.countedProbe(
            &w.engine, changes: changes, parent: parent, iterationLimit: iterationLimit, gate: &gate)
        judge("probe", result.bound, objective: result.objective, y: w.engine.lastOutcome?.y, on: w.lp.applying(changes))
        return result
    }

    func rootAnalysis(_ result: NodeLPResult<Basis>, worker: borrowing NodeBoundJudgeWorker) -> SimplexAnalysis {
        inner.rootAnalysis(result, worker: worker.engine)
    }
}

// MARK: - The nodes the finding is about

/// The four node LPs that the review's audit called "bound above the node's LP alone" (its files
/// `nodes/*_above*.mps`), as the column bounds that make them out of the review's models, with the
/// bound the engine handed over and the exact optimum.
///
/// `optimum` holds the two neighbouring doubles that the optimum lies between. It was computed
/// on 2026-12-24 from the files, every number read as the double it is and taken as that fraction,
/// by a dual simplex in fractions with no tolerance (`exactlp.py` of the repair pass, kept
/// with its papers): the last basis has a point that misses nothing and multipliers whose
/// weak-duality bound is the point's cost, both as fractions. That of the first node, for one, is a
/// fraction of 729 bits over 721. `multipliers` are those multipliers rounded to doubles; what they
/// still prove without rounding is in `noPointOfAFlaggedNodeCostsLessThanItsBound`.
struct NodeBoundFlaggedNode: Sendable, CustomTestStringConvertible {
    let kind: String
    let seed: Int
    let handedOver: Double
    let optimum: (below: Double, above: Double)
    /// The columns' lower bounds that are not 0, and all their upper bounds.
    let lower: [Int: Double]
    let upper: [Double]
    let multipliers: [Double]

    var testDescription: String { "\(kind) \(seed), bound \(handedOver)" }

    var lp: CompiledLP {
        let model = ReviewSPX01GroupSearchModel.hard(kind, seed).relaxed()
        return model.withColumnBounds(xl: (0..<model.n).map { lower[$0] ?? 0 }, xu: upper)
    }

    private static let inf = Double.infinity

    static let all: [NodeBoundFlaggedNode] = [
        .init(
            kind: "parallel", seed: 35, handedOver: 185.50860271530678,
            optimum: (185.50860765772245, 185.50860765772248),
            lower: [10: 3.0, 28: 6.0, 34: 5.0],
            upper: [
            6.0, 49979708248.13999, 6.0, 6.0, 6.0, 22.8657756939901,
            6.0, 6.0, 6.0, 9.03395362623547, 3.0, 6.0,
            6.0, inf, 6.0, 6.0, 6.0, 38.98720866376132,
            6.0, 11.103176323363993, 6.0, 53892425097.805405, 6.0, 23.103310415640976,
            6.0, 60.010153671656866, 6.0, 28.589977309207082, 6.0, 225.3613861469611,
            6.0, 6.0, 6.0, 9908553606.365257, 5.0, inf],
            multipliers: [
            0.0, 0.0, 0.0, 0.16792081024333905, 0.0,
            0.05471228828739562, 0.0, 0.0, 0.2756233961189343, 0.0,
            0.0, 0.12281458466311146, 0.0, 0.0, 0.0,
            -0.03959073772146786, 0.0, 0.1723468470293174, 0.0, 0.19779357047477697,
            301654765.56089395, -301654765.2571579, 0.0, 0.0, 0.09161936259916031]),
        .init(
            kind: "both8Parallel", seed: 35, handedOver: 222.2917979351312,
            optimum: (222.29180435056026, 222.29180435056028),
            lower: [0: 6.0, 2: 2.0, 4: 4.0, 16: 5.0, 20: 2.0, 24: 6.0, 30: 6.0],
            upper: [
            6.0, 60000.0, 2.0, 13.801608193119746, 4.0, 60.0,
            0.0, 0.6, 0.0, 0.0017721949033639734, 1.0, 61.791403411336034,
            0.0, 0.037601046088711516, 2.0, 0.1457884001025158, 5.0, 60000.0,
            0.0, 9366.306070691031, 2.0, 60000.0, 6.0, 102997.47970055699,
            6.0, 0.05496023801059138, 0.0, 6000.0, 0.0, 3465.085785463575,
            6.0, 0.5776739348820361, 6.0, 60000.0, 0.0, 0.0006],
            multipliers: [
            0.0, 4110.024614717202, 2494.358661193663, 0.0, 0.0,
            0.0, 0.0, 0.0, 1.132856112697264, 0.0,
            4.032470391432168e-05, 0.0, 1.1490761445413544e-05, 0.0, 3187753191.7056413,
            -3187753.2108510076, 0.0017600655931985364, 0.0, -1892.5933335793911, 0.0,
            564.2048880066097, 0.0, 0.0, 9561.072281505429, 0.000258844121363334]),
        .init(
            kind: "both8Parallel", seed: 35, handedOver: 222.69987187108967,
            optimum: (222.69988131456688, 222.6998813145669),
            lower: [0: 5.0, 2: 2.0, 4: 3.0, 16: 5.0, 20: 3.0, 22: 2.0, 24: 6.0, 30: 6.0, 32: 6.0],
            upper: [
            6.0, 60000.0, 2.0, 13.801608193119746, 3.0, 60.0,
            0.0, 0.6, 0.0, 0.0017721949033639734, 0.0, 61.791403411336034,
            0.0, 0.037601046088711516, 6.0, 0.1457884001025158, 5.0, 60000.0,
            0.0, 9366.306070691031, 3.0, 60000.0, 6.0, 102997.47970055699,
            6.0, 0.05496023801059138, 0.0, 6000.0, 0.0, 3465.085785463575,
            6.0, 0.5776739348820361, 6.0, 60000.0, 0.0, 0.0006],
            multipliers: [
            0.0, 554.6588947826942, 2810.0839505804406, 0.0, 0.0,
            0.0, 0.0, 0.0, 0.0, -6.105718469582051e-05,
            2.3045700679600082e-05, 0.0, 1.1793014187394342e-05, 0.0, -3702897361.07443,
            3702897.3410253683, 0.003848641742974426, 0.0, 0.0, 7.769603539593883e-05,
            0.0, -0.09583270496109456, 0.0, 5896.342063732951, 0.0]),
        .init(
            kind: "both8Parallel", seed: 35, handedOver: 223.91877566364388,
            optimum: (223.91877591304626, 223.9187759130463),
            lower: [0: 5.0, 2: 2.0, 16: 5.0, 20: 3.0, 24: 6.0, 30: 6.0, 32: 5.0],
            upper: [
            6.0, 60000.0, 2.0, 13.801608193119746, 2.0, 60.0,
            0.0, 0.6, 0.0, 0.0017721949033639734, 1.0, 61.791403411336034,
            0.0, 0.037601046088711516, 1.0, 0.1457884001025158, 5.0, 60000.0,
            0.0, 9366.306070691031, 3.0, 60000.0, 6.0, 102997.47970055699,
            6.0, 0.05496023801059138, 0.0, 6000.0, 0.0, 3465.085785463575,
            6.0, 0.5776739348820361, 6.0, 60000.0, 0.0, 0.0006],
            multipliers: [
            0.0, 1176.2621553600857, 1728.5874805999817, 0.0, 0.0,
            0.0, 2904.4497897800993, 0.0, 0.0, -4.418732006309812e-05,
            5.3063336193679703e-05, 0.0, 5.626292578114648e-06, 0.0, -887721460.0897785,
            887721.4660939282, 0.0005806638250076323, 0.0, 0.0, 7.216390823590258e-05,
            254.63200753730766, 0.0, 0.0, 3408.506851049969, 0.00042045958812625064]),
    ]
}

// MARK: - The tests

@Suite struct NodeBoundExactTests {
    typealias S = ReviewDEF01GroupSearches

    // MARK: The judge

    /// The sum keeps what doubles lose, over the whole range of a product of three.
    @Test func theSumOfTheJudgeRoundsNothing() {
        var sum = NodeBoundExactSum()
        for (x, y, z) in [(1e16, 1.0, 1.0), (1, 1, 1), (-1e16, 1, 1)] { sum.add(x, y, z) }
        #expect(sum.sign == 1 && sum.rounded == 1)
        sum.add(-1)
        #expect(sum.sign == 0 && sum.rounded == 0)
        // The ends of the range: the least double cubed, beside the largest squared.
        let least = Double.leastNonzeroMagnitude, most = Double.greatestFiniteMagnitude
        sum.add(least, -least, least)
        #expect(sum.sign == -1)
        sum.add(most, most, most)
        #expect(sum.sign == 1)
        sum.add(-most, most, most)
        #expect(sum.sign == -1)
        sum.add(least, least, least)
        #expect(sum.sign == 0)
        // (a + b)·c·d − a·c·d − b·c·d: nothing is left.
        var rng = SeededGenerator(seed: 20_261_224)
        for _ in 0..<200 {
            let scale = scalbn(1.0, rng.integer(in: -300...300))
            // Two doubles of 24 digits at one scale: their sum is a double.
            let a = Double(Float(rng.uniform(in: 0.5...1))) * scale, b = Double(Float(rng.uniform(in: 0.5...1))) * scale
            let whole = a + b
            let c = rng.uniform(in: -1...1) * scalbn(1.0, rng.integer(in: -300...300)), d = rng.uniform(in: -3...3)
            var left = NodeBoundExactSum()
            left.add(whole, c, d)
            left.add(-a, c, d)
            left.add(-c, b, d)
            #expect(left.sign == 0, "\(whole) \(a) \(b) \(c) \(d)")
            left.add(Double.leastNonzeroMagnitude)
            #expect(left.sign == 1)
        }
    }

    /// The judge passes a bound at the optimum and sees one that is a single last place above it,
    /// with the column bounds there and with one that only the objective gives.
    @Test(arguments: [4.0, Double.infinity]) func theJudgeSeesABoundAboveTheOptimum(upper: Double) throws {
        // min x + y with x + 2y ≥ 3 over x in [0, upper], y in [0, upper]: 3/2 at (0, 3/2).
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 2.0)]),
            c: [1, 1], xl: [0, 0], xu: [upper, upper], rl: [3], ru: [.infinity])
        #expect(NodeBoundProof.excess(of: 1.5, on: lp, y: [0.5]) == 0)
        #expect(NodeBoundProof.excess(of: 1.5.nextDown, on: lp, y: [0.5]) == -1.5.nextDown.ulp)
        #expect(NodeBoundProof.excess(of: 1.5.nextUp, on: lp, y: [0.5]) == 1.5.ulp)
        // Multipliers that are off prove less, by what the wrong reduced cost (−2^-20 on y) costs up
        // to the column's bound; without one, up to where y alone costs as much as the target.
        let off = try #require(NodeBoundProof.excess(of: 1.5, on: lp, y: [0.5 + 0x1p-21]))
        let reach = upper.isFinite ? upper : 1.5
        #expect(abs(off - (reach * 0x1p-20 - 3 * 0x1p-21)) <= 1e-7 * 0x1p-20, "\(off)")
        // A multiplier on a side the row does not have counts as 0: what is left proves 0.
        #expect(NodeBoundProof.excess(of: 1.5, on: lp, y: [-0.5]) == 1.5)
        // The point's side of it.
        #expect(NodeBoundProof.miss(of: [0, 1.5], on: lp).by == 0)
        #expect(NodeBoundProof.miss(of: [0, 1.5.nextDown], on: lp).by == 2 * 1.5.nextDown.ulp)
        #expect(NodeBoundProof.miss(of: [-0x1p-1074, 1.5], on: lp).by > 0)
    }

    // MARK: The finding

    /// The corrected twin of `ReviewDEF01GroupFindingTests.noBoundOfAnOptimalNodeIsAboveTheNodesOptimum`
    /// for the numbers it quotes: no point of the node costs less than the bound that was handed
    /// over. The proof is weak duality of the pinned multipliers without rounding, and needs no
    /// solve. The finding's reference for the first node, 185.32783814839317, is 0.18 below what
    /// the same multipliers prove; the bound is 4.9e-6 below the exact optimum.
    ///
    /// The pinned multipliers are a proof of the optimum itself to 3.1e-6, and nothing proves a
    /// bound above the optimum: raised to the double above the optimum the judge refuses it.
    @Test(arguments: NodeBoundFlaggedNode.all) func noPointOfAFlaggedNodeCostsLessThanItsBound(_ node: NodeBoundFlaggedNode) throws {
        let lp = node.lp
        let excess = try #require(NodeBoundProof.excess(of: node.handedOver, on: lp, y: node.multipliers))
        #expect(excess <= 0, "\(excess)")
        #expect(node.handedOver < node.optimum.below)
        #expect(node.optimum.above == node.optimum.below.nextUp)
        let short = try #require(NodeBoundProof.excess(of: node.optimum.above, on: lp, y: node.multipliers))
        #expect(short > 0 && short < 3.1e-6, "\(short)")
    }

    /// What the finding compared the bound with. Each flagged node is solved alone, without
    /// presolve, by both methods, as the finding's test does. A point that costs less than the
    /// pinned multipliers prove is no point of the node: measured without rounding it misses a row
    /// or a bound. It does so by less than the tolerance, so the solves are right to call it
    /// optimal and wrong as a judge of the bound.
    ///
    /// Measured on 2026-12-24, both methods alike: 185.32783814839317 where the optimum is
    /// 185.50860766 (row c22 is missed by 1.4e-9), 222.24068651356671 for 222.29180435 (c16, 1.6e-8),
    /// 222.68858098102396 for 222.69988131 (c16, 3.1e-9), 223.918237356543 for 223.91877591 (c13,
    /// 4.1e-11). HiGHS's last basis on the first node misses c21, the other row of that pair, by
    /// 1.4e-9 and is worth 185.32783814838075.
    @Test(arguments: NodeBoundFlaggedNode.all) func aPointBelowTheBoundOfAFlaggedNodeIsOutsideTheNode(_ node: NodeBoundFlaggedNode) async throws {
        let lp = node.lp
        for method in [Simplex.Method.primal, .dual] {
            let alone = try await Simplex(method, maxIterations: 3000, presolve: false).solve(lp, context: SolveContext())
            #expect(alone.status == .optimal, "\(method): \(alone.status)")
            let x = try #require(alone.primal)
            let cost = lp.internalObjective(at: x), miss = NodeBoundProof.miss(of: x, on: lp)
            print("NodeBoundExact: \(node.testDescription) alone by \(method): \(cost), exact optimum \(node.optimum.below), misses \(miss.at) by \(miss.by)")
            if cost < node.handedOver - 1e-9 { #expect(miss.by > 0, "\(method): \(cost)") }
        }
    }

    /// The node engine by itself on each flagged node, from the all-logical basis and without a
    /// search: whichever vertex it stops on, the bound it hands over is not above the optimum.
    @Test(arguments: NodeBoundFlaggedNode.all) func aNodeEngineAloneHandsOverNoMoreThanTheOptimum(_ node: NodeBoundFlaggedNode) async throws {
        let lp = node.lp
        for method in [Simplex.Method.primal, .dual] {
            var worker = Simplex(method).makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let result = try await Simplex(method).solveRoot(&worker, gate: &gate)
            guard case .optimal(let objective, _, _) = result.outcome else {
                Issue.record("\(method): \(result.outcome)")
                continue
            }
            let last = worker.lastOutcome
            let bound = try #require(result.dualBound)
            let y = try #require(last).y
            print("NodeBoundExact: \(node.testDescription) as a root by \(method): optimum \(objective), bound \(bound), exact optimum \(node.optimum.below)")
            #expect(bound <= node.optimum.above, "\(method): \(bound)")
            let excess = try #require(NodeBoundProof.excess(of: bound, on: lp, y: y))
            #expect(excess <= bound.ulp, "\(method): \(excess)")
        }
    }

    /// A node that is stopped early hands over what its multipliers prove, and not the cost of the
    /// point it stands on, which is above the optimum as soon as the point is feasible. Each
    /// flagged node is stopped after 1, 2, 3, … iterations by both methods, and as a branching
    /// probe, until it ends by itself.
    @Test(arguments: NodeBoundFlaggedNode.all) func aNodeThatIsStoppedEarlyHandsOverNoMoreThanTheOptimum(_ node: NodeBoundFlaggedNode) async throws {
        let lp = node.lp, start = Basis.allLogical(for: lp)
        for method in [Simplex.Method.primal, .dual] {
            let engine = Simplex(method)
            var bounds = 0, costsAbove = 0
            var highest = -Double.infinity
            for limit in 1...100 {
                var worker = engine.makeWorker(lp: lp, context: SolveContext())
                var gate = WorkGate(deadline: .none)
                let result = try await engine.solveNode(
                    &worker, changes: [], parent: start, cutoff: nil, iterationLimit: limit, gate: &gate)
                let last = worker.lastOutcome
                if let bound = result.dualBound {
                    #expect(bound <= node.optimum.above, "\(method), stopped after \(limit): \(bound)")
                    bounds += 1
                    highest = Swift.max(highest, bound)
                    if let last, last.objective > node.optimum.above { costsAbove += 1 }
                }
                let probe = try await engine.countedProbe(
                    &worker, changes: [], parent: start, iterationLimit: limit, gate: &gate)
                if let bound = probe.bound { #expect(bound <= node.optimum.above, "probe, stopped after \(limit): \(bound)") }
                guard case .limit = result.outcome else { break }
            }
            print("NodeBoundExact: \(node.testDescription) stopped early by \(method): \(bounds) bounds, the highest \(highest), \(costsAbove) at points that cost more than the optimum \(node.optimum.below)")
            #expect(bounds >= 5, "\(method): \(bounds)")
            // The primal method walks down to the optimum: this is where the two differ.
            if method == .primal { #expect(costsAbove >= 1, "\(method): \(costsAbove)") }
        }
    }

    /// The corrected twin of the finding's test: its own search and the one of the second node it
    /// names, every bound against what the engine's multipliers prove of the node without rounding.
    @Test(arguments: [("parallel", Simplex.Method.primal), ("both8Parallel", .dual)])
    func noBoundOfAnOptimalNodeIsAboveTheNodesExactOptimum(kind: String, method: Simplex.Method) async throws {
        let search = S.Search(kind: kind, seed: 35, hard: true, method: method, cuts: false, threads: 1)
        let record = NodeBoundRecord()
        let analysis = try await Self.run(search, record)
        print("NodeBoundExact: \(search.tag): \(analysis.status), judged \(record.counts), largest excess \(record.largest) relative")
        #expect(record.above.isEmpty, "\(record.above.prefix(6).map(\.line))")
        #expect(record.unjudged.isEmpty, "\(record.unjudged.prefix(6).map(\.line))")
        #expect(record.counts["node optimal", default: 0] >= 10, "\(record.counts)")
    }

    /// Over all 640 searches of the review (496 on ill-conditioned models and 144 on healthy mixed
    /// ones; both node engines, with and without the default cuts, 1 and 3 workers): how many
    /// bounds are above what the engine's multipliers prove. None of 54,866 on 2026-12-24.
    /// The roots, the nodes that ended optimal or at the cutoff, the branching probes and the
    /// nodes solved whole are judged, every one. The bounds of the cut loop's rounds are not: no
    /// node engine makes them.
    ///
    /// The 13,689 bounds of the 160 searches with one worker and without cuts were compared that
    /// day with the exact optimum of their LPs as well, by the solver in fractions: none is above.
    @Test(arguments: 0..<8) func noBoundOfTheReviewsSearchesIsAboveWhatItsMultipliersProve(chunk: Int) async throws {
        var searches = 0
        var counts: [String: Int] = [:]
        var above: [String] = [], unjudged: [String] = []
        var largest = -Double.infinity
        let started = DispatchTime.now().uptimeNanoseconds
        let all = S.all
        for index in stride(from: chunk, to: all.count, by: 8) {
            let record = NodeBoundRecord()
            _ = try await Self.run(all[index], record)
            searches += 1
            counts.merge(record.counts, uniquingKeysWith: +)
            largest = Swift.max(largest, record.largest)
            above += record.above.map { "\(all[index].tag): \($0.line)" }
            unjudged += record.unjudged.map { "\(all[index].tag): \($0.line)" }
        }
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) * 1e-9
        print("NodeBoundExact: chunk \(chunk): \(searches) searches, \(counts.values.reduce(0, +)) bounds judged \(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }), above \(above.count), without a proof either way \(unjudged.count), largest excess \(largest) relative; \(seconds) s")
        for line in above.prefix(20) { print("NodeBoundExact: chunk \(chunk) ABOVE: \(line)") }
        for line in unjudged.prefix(5) { print("NodeBoundExact: chunk \(chunk) UNJUDGED: \(line)") }
        #expect(above.isEmpty, "\(above.count): \(above.prefix(6))")
        #expect(unjudged.isEmpty, "\(unjudged.count): \(unjudged.prefix(6))")
        #expect(searches == 80)
        #expect(counts["node optimal", default: 0] >= 500 && counts["node cutoff", default: 0] >= 50, "\(counts)")
    }

    static func run(_ search: S.Search, _ record: NodeBoundRecord) async throws -> BranchAndBoundAnalysis<SimplexAnalysis> {
        var context = SolveContext()
        context.threads = search.threads
        context.timeLimit = 60
        return try await BranchAndBound(
            engine: NodeBoundJudgedSimplex(inner: Simplex(search.method), record: record),
            cuts: search.cuts ? .default : .none, nodeLimit: 60, deterministic: true
        ).solve(search.lp, context: context)
    }
}
