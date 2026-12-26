import Testing
import ZTronLPCore
import ZTronLPInteriorPoint
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// Review of step TRE-03.2 (`NodeLPStrategy.lastDuals`): what both suites share.
enum ReviewTRE03Step2 {
    static let inf = Double.infinity
    typealias Pair = (y: [Double], reducedCosts: [Double])

    /// Three blocks with no row and no column in common, each min x_k over x_k in [0, 10] and
    /// z_k in [0, 2] with x_k + z_k at least 1: block 0 as a ≥ row times 1024, block 1 as a ≤
    /// row times −1/1024, block 2 as an equation. The root is worth 0, with z between its
    /// bounds, so its multipliers are 0. Under z_k = 0 the LP is worth 1 and has one dual
    /// solution: 1/1024, −1024 or 1 on the row of block k, and 0 on the other two rows.
    static func blocks() -> CompiledLP {
        NodePropagationTests.problem(
            c: [1, 0, 1, 0, 1, 0], xl: [0, 0, 0, 0, 0, 0], xu: [10, 2, 10, 2, 10, 2], integers: [1, 3, 5],
            rows: [
                ([(0, 1024), (1, 1024)], 1024, inf), ([(2, -1.0 / 1024), (3, -1.0 / 1024)], -inf, -1.0 / 1024),
                ([(4, 1), (5, 1)], 1, 1),
            ])
    }
    static let multipliers = [1.0 / 1024, -1024, 1]
    static func without(_ block: Int) -> [BoundChange] { [BoundChange(column: Int32(2 * block + 1), lower: 0, upper: 0)] }

    /// The largest |d_j − (c − Aᵀy)_j| over the structural columns, absolute and against
    /// |c_j| + Σ|a_ij·y_i|.
    static func mismatch(_ pair: Pair, _ lp: CompiledLP) -> (absolute: Double, relative: Double) {
        var worst = (absolute: 0.0, relative: 0.0)
        for j in 0..<lp.n {
            var sum = CompensatedSum()
            sum.add(lp.c[j])
            var size = abs(lp.c[j])
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                let i = Int(lp.a.rowIndex[p])
                sum.addProduct(-lp.a.values[p], pair.y[i])
                size += abs(lp.a.values[p] * pair.y[i])
            }
            let gap = abs(sum.value - pair.reducedCosts[j])
            worst.absolute = max(worst.absolute, gap)
            if size > 0 { worst.relative = max(worst.relative, gap / size) }
        }
        return worst
    }

    struct Tally: Sendable, CustomStringConvertible {
        var (nodes, cutoffs, optima, others, hot) = (0, 0, 0, 0, 0)
        /// No pair after an optimum or a cutoff, or a pair after another end.
        var (missing, stray, wrongSize) = (0, 0, 0)
        var (absolute, relative) = (0.0, 0.0)
        /// Nodes whose checked bound is not, bit for bit, that of the pair's multipliers.
        var otherBound = 0
        /// Nonbasic logicals whose reduced cost is not the multiplier, to 1e-9 of the largest.
        var otherLogical = 0
        /// Optimal nodes whose result has other reduced costs than the pair, in any bit.
        var otherThanResult = 0
        /// Nodes ended `.cutoff` whose checked bound is below the cutoff by more than 1e-6.
        var short = 0
        var description: String {
            "nodes \(nodes) cutoffs \(cutoffs) optima \(optima) others \(others) hot \(hot) | missing \(missing) stray \(stray) "
                + "size \(wrongSize) bound \(otherBound) logical \(otherLogical) result \(otherThanResult) short \(short) | "
                + "absolute \(absolute) relative \(relative)"
        }
        static func + (a: Tally, b: Tally) -> Tally {
            var t = a
            t.nodes += b.nodes; t.cutoffs += b.cutoffs; t.optima += b.optima; t.others += b.others; t.hot += b.hot
            t.missing += b.missing; t.stray += b.stray; t.wrongSize += b.wrongSize
            t.absolute = max(a.absolute, b.absolute); t.relative = max(a.relative, b.relative)
            t.otherBound += b.otherBound; t.otherLogical += b.otherLogical; t.otherThanResult += b.otherThanResult
            t.short += b.short
            return t
        }
        var clean: Bool { missing + stray + wrongSize + otherBound + otherLogical + otherThanResult == 0 }
    }

    /// Random node LPs of `lp` on one worker, from the root's basis or that of the last optimal
    /// node, under one to four bound changes; two thirds with a cutoff above the root, some
    /// with an iteration limit of 1 or 3, and `perturbed` makes the dual loop perturb its costs
    /// after one pivot of every other node.
    static func walk(
        _ engine: Simplex, _ lp: CompiledLP, seed: UInt64, nodes: Int, perturbed: Bool = false
    ) async throws -> Tally {
        var tally = Tally()
        var rng = SeededGenerator(seed: seed)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let best, _, _) = root.outcome else { return tally }
        let zero = [Double](repeating: 0, count: lp.n)
        var parent = root.state
        for k in 0..<nodes {
            var changes: [BoundChange] = []
            for _ in 0..<rng.integer(in: 1...4) {
                let j = rng.integer(in: 0...(lp.n - 1))
                if changes.contains(where: { $0.column == Int32(j) }) { continue }
                let middle = lp.xl[j] + (lp.xu[j] - lp.xl[j]) * Double(rng.integer(in: 0...3)) / 3
                let up = rng.chance(0.5)
                changes.append(BoundChange(column: Int32(j), lower: up ? middle : lp.xl[j], upper: up ? lp.xu[j] : middle))
            }
            let cutoff = rng.chance(0.67) ? best + (1 + abs(best)) * rng.uniform(in: 0...0.3) : nil
            let limit = rng.chance(0.1) ? (rng.chance(0.5) ? 1 : 3) : 10_000
            if perturbed && k % 2 == 0 { worker.faults.costPerturbationAfter = 1 }
            let result = try await engine.solveNode(
                &worker, changes: changes, parent: parent, cutoff: cutoff, iterationLimit: limit, gate: &gate)
            worker.faults.costPerturbationAfter = nil
            tally.nodes += 1
            let pair = engine.lastDuals(worker)
            switch result.outcome {
            case .cutoff:
                tally.cutoffs += 1
                if let cutoff, (result.dualBound ?? -inf) < cutoff - 1e-6 * (1 + abs(cutoff)) { tally.short += 1 }
            case .optimal(_, _, let d):
                tally.optima += 1
                if let pair, pair.reducedCosts != d { tally.otherThanResult += 1 }
                parent = rng.chance(0.5) ? result.state : root.state
            default:
                tally.others += 1
                if pair != nil { tally.stray += 1 }
                continue
            }
            guard let pair else { tally.missing += 1; continue }
            guard pair.y.count == lp.m, pair.reducedCosts.count == lp.n + lp.m else { tally.wrongSize += 1; continue }
            let gap = mismatch(pair, lp)
            tally.absolute = max(tally.absolute, gap.absolute)
            tally.relative = max(tally.relative, gap.relative)
            let bound = lp.applying(changes).dualBound(y: pair.y, near: zero, missing: lp.missingBoundsInSearch)
            if bound != result.dualBound { tally.otherBound += 1 }
            let largest = pair.y.map(abs).max() ?? 0
            for i in 0..<lp.m where result.state.status[lp.n + i] != .basic {
                if abs(pair.reducedCosts[lp.n + i] - pair.y[i]) > 1e-9 * largest { tally.otherLogical += 1; break }
            }
        }
        tally.hot = worker.hotStarts
        return tally
    }

    // MARK: The step's own test, with another pair put in the place of the engine's

    enum Substitute: String, CaseIterable, Sendable { case own, root, previous, negated, engineSpace, logicals }

    /// The loop of `theSimplexReportsItsDualsAfterACutoff` with its own models, cutoffs and
    /// limits: the nodes with a pair, the nodes cut off, and how many of the first the test
    /// would record an issue on were `substitute` what the engine reports. `margin` is what the
    /// pair may prove less than the cutoff, 1e-6 in the step's test.
    static func nodesTheStepsTestRejects(_ substitute: Substitute, margin: Double = 1e-6) async throws -> (pairs: Int, cutoffs: Int, rejected: Int) {
        typealias T = DualProofTests.DualProofCutoffTests
        let engine = Simplex(.dual)
        var (pairs, cutoffs, rejected) = (0, 0, 0)
        for lp in [NodePropagationTests.knapsack()] + (1...10).map({ DualProofTests.packing($0) }) {
            var worker = engine.makeWorker(lp: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let root = try await engine.solveRoot(&worker, gate: &gate)
            guard case .optimal(let objective, _, _) = root.outcome, let first = engine.lastDuals(worker) else { continue }
            let cutoff = objective + 1e-6
            var previous = first
            for j in 0..<lp.n {
                for value in [0.0, 1.0] {
                    let changes = [DualProofTests.fix(Int32(j), value)]
                    let result = try await engine.solveNode(
                        &worker, changes: changes, parent: root.state, cutoff: cutoff, iterationLimit: 1_000, gate: &gate)
                    guard let own = engine.lastDuals(worker) else { continue }
                    let pair: Pair
                    switch substitute {
                    case .own: pair = own
                    case .root: pair = first
                    case .previous: pair = previous
                    case .negated: pair = (own.y.map { -$0 }, own.reducedCosts)
                    case .engineSpace: pair = (Array(worker.y), Array(worker.d))
                    case .logicals: pair = (Array(own.reducedCosts[lp.n...]), own.reducedCosts)
                    }
                    previous = own
                    pairs += 1
                    var issue = false
                    let d = T.reducedCosts(of: lp, y: pair.y)
                    if (0..<lp.n).contains(where: { abs(d[$0] - pair.reducedCosts[$0]) > 1e-9 }) { issue = true }
                    if case .cutoff = result.outcome {
                        cutoffs += 1
                        let node = lp.applying(changes)
                        if let row = DualProofRow.fromCutoff(y: pair.y, reducedCosts: pair.reducedCosts, lp: lp) {
                            let proven = row.constant + T.leastActivity(of: row, lower: node.xl, upper: node.xu)
                            if !(proven >= cutoff - margin) { issue = true }
                        } else {
                            issue = true
                        }
                    }
                    if issue { rejected += 1 }
                }
            }
        }
        return (pairs, cutoffs, rejected)
    }
}

// MARK: - Findings: red on the tree as it stands

@Suite struct ReviewTRE03Step2FindingTests {
    typealias R = ReviewTRE03Step2

    /// Finding 1. `InteriorPoint` solves its nodes with a dual simplex engine that stops at the
    /// cutoff with multipliers in hand (`theEngineUnderInteriorPointHasThePair`), and reports
    /// none: under `dualProofs` a node its engine cuts off leaves no row. The requirement's
    /// documentation gives `nil` to "an engine that has none to give".
    @Test func interiorPointReportsTheDualsItsNodeEngineHas() async throws {
        let lp = R.blocks()
        let engine = InteriorPoint()
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await engine.solveNode(
            &worker, changes: R.without(0), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
        let pair = engine.lastDuals(worker)
        #expect(pair?.y == [1.0 / 1024, 0, 0])
    }

    /// Finding 2. "In that problem's own units": a problem that arrives with scale factors gets
    /// the multipliers in the units it had before them, and d = c − Aᵀy does not hold on the
    /// problem handed over.
    @Test func thePairIsInTheUnitsOfTheProblemHandedOver() async throws {
        let lp = Scaler.apply(
            Scaling(rows: [1024, 1, 1.0 / 1024], columns: [1, 1, 1, 1, 1, 1]), to: R.blocks())
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await engine.solveNode(
            &worker, changes: R.without(2), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
        let pair = engine.lastDuals(worker)
        #expect(pair.map { R.mismatch($0, lp).absolute <= 1e-9 } == true, "\(String(describing: pair))")
    }

    /// Finding 3. The step's test must tell the multipliers of a node from those of the root.
    /// Its cutoff lies 1e-6 above the root's value and it lets the pair prove 1e-6 less, which
    /// is the root's value: the root's own pair passes at every node cut off, but for rounding
    /// (17 of 146 fail, none once 1e-12 is given for the rounding).
    @Test func theStepsTestTellsTheRootsPairFromTheNodes() async throws {
        let seen = try await R.nodesTheStepsTestRejects(.root)
        let beyondRounding = try await R.nodesTheStepsTestRejects(.root, margin: 1e-6 + 1e-12)
        print("REVIEW32|the root's pair at every node: \(seen), beyond rounding \(beyondRounding)")
        #expect(beyondRounding.rejected > 0, "\(beyondRounding)")
    }
}

// MARK: - Confirmations: green on the tree as it stands

@Suite struct ReviewTRE03Step2ConfirmationTests {
    typealias R = ReviewTRE03Step2

    /// The three nodes turn by turn on one worker, three times each: the multipliers are the
    /// node's own dual solution, exactly, in the problem's units and with the sign of the side
    /// the row has; nothing of the node before is left in them.
    @Test(arguments: [Simplex.Method.dual, .primal], [ScalingMode.none, .geometricEquilibration])
    func thePairIsOfTheLastNodeInTheProblemsUnits(_ method: Simplex.Method, _ scaling: ScalingMode) async throws {
        let lp = R.blocks()
        let engine = Simplex(method, scaling: scaling)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        #expect(engine.lastDuals(worker) == nil)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        for turn in 0..<9 {
            let block = turn % 3
            let result = try await engine.solveNode(
                &worker, changes: R.without(block), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
            switch (method, result.outcome) {
            case (.dual, .cutoff), (.primal, .optimal): break
            default: Issue.record("\(method), turn \(turn): \(result.outcome)")
            }
            var expected = [0.0, 0, 0]
            expected[block] = R.multipliers[block]
            let pair = engine.lastDuals(worker)
            #expect(pair?.y == expected, "turn \(turn)")
            var d = [1.0, 0, 1, 0, 1, 0]
            d[2 * block] = 0
            d[2 * block + 1] = -1
            #expect(pair.map { Array($0.reducedCosts.prefix(6)) } == d, "turn \(turn)")
        }
    }

    /// After a node cut off, with its pair, a run that ends any other way leaves none: an
    /// infeasible node, crossed bounds, the iteration limit, a stop, a numerical failure.
    @Test func noOtherEndLeavesAPair() async throws {
        let lp = R.blocks()
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        // x_0 and z_0 both at 0: no point.
        let empty = [BoundChange(column: 0, lower: 0, upper: 0), BoundChange(column: 1, lower: 0, upper: 0)]
        var seen: [String] = []
        for end in ["infeasible", "crossed", "limit", "stopped", "failure"] {
            let before = try await engine.solveNode(
                &worker, changes: R.without(1), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
            guard case .cutoff = before.outcome else { Issue.record("\(before.outcome)"); return }
            #expect(engine.lastDuals(worker) != nil)
            var own = WorkGate(deadline: .none)
            var (changes, limit) = (R.without(0), 1_000)
            switch end {
            case "infeasible": changes = empty
            case "crossed": changes = [BoundChange(column: 0, lower: 5, upper: 4)]
            case "limit": limit = 0
            case "stopped":
                let flag = StopFlag()
                flag.set()
                own.stopFlag = flag
            default:
                changes = empty
                worker.faults.rejectedCertificates = 2
            }
            do {
                let result = try await engine.solveNode(
                    &worker, changes: changes, parent: root.state, cutoff: nil, iterationLimit: limit, gate: &own)
                switch (end, result.outcome) {
                case ("infeasible", .infeasible), ("crossed", .infeasible), ("limit", .limit), ("failure", .limit): seen.append(end)
                default: Issue.record("\(end): \(result.outcome)")
                }
            } catch is StopSignal {
                seen.append(end)
            }
            // The outcome is there with its multipliers: it is the end that withholds them.
            #expect(worker.lastOutcome?.y.count == lp.m)
            #expect(engine.lastDuals(worker) == nil, "a pair after \(end)")
        }
        #expect(seen == ["infeasible", "crossed", "limit", "stopped", "failure"])
        // An unbounded problem has none either.
        let free = NodePropagationTests.problem(
            c: [-1], xl: [0], xu: [R.inf], integers: [], rows: [([(0, 1)], 0, R.inf)])
        var second = engine.makeWorker(lp: free, context: SolveContext())
        let unbounded = try await engine.solveRoot(&second, gate: &gate)
        guard case .unbounded = unbounded.outcome else { Issue.record("\(unbounded.outcome)"); return }
        #expect(engine.lastDuals(second) == nil)
    }

    /// A probe is a run of the worker like any other: the pair after it is the probe's.
    @Test func aProbesPairReplacesTheNodes() async throws {
        let lp = R.blocks()
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        _ = try await engine.solveNode(
            &worker, changes: R.without(0), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
        _ = try await engine.countedProbe(&worker, changes: R.without(2), parent: root.state, iterationLimit: 1_000, gate: &gate)
        #expect(engine.lastDuals(worker)?.y == [0, 0, 1])
    }

    /// Node LPs on one kept worker, hot and cold starts, cutoffs, iteration limits, both
    /// methods, with and without scaling, with costs perturbed at every start and in the middle
    /// of a run: a pair exactly after an optimum and after a cutoff, of the right sizes, with
    /// the true costs' d = c − Aᵀy to the row's 1e-9, and the node's checked bound is, bit for
    /// bit, the bound of these multipliers on the node's problem.
    @Test(arguments: [
        Simplex(.dual), Simplex(.primal), Simplex(.dual, scaling: .none), Simplex(.dual, perturbation: .always),
        Simplex(.primal, perturbation: .always), Simplex(.dual, perturbation: .off),
    ])
    func thePairIsTheOneTheNodesBoundWasMadeOf(_ engine: Simplex) async throws {
        var tally = R.Tally()
        for seed in 1...20 {
            tally = tally + (try await R.walk(engine, DualProofTests.model(seed), seed: UInt64(seed), nodes: 40))
            tally = tally + (try await R.walk(engine, DualProofTests.packing(seed), seed: UInt64(seed), nodes: 40, perturbed: true))
        }
        print("REVIEW32|\(engine.engineName) \(engine.scaling) \(engine.perturbation): \(tally)")
        #expect(tally.clean, "\(tally)")
        #expect(tally.absolute <= 1e-9, "\(tally)")
        #expect(tally.optima > 100 && tally.others > 20 && tally.hot > 50, "\(tally)")
        // With its costs perturbed from the start the dual loop never tests the cutoff.
        if engine.method == .dual, engine.perturbation != .always { #expect(tally.cutoffs > 50, "\(tally)") }
        if engine.perturbation == .always { #expect(tally.cutoffs == 0, "\(tally)") }
    }

    /// The same on 30 rows and 40 columns with real coefficients, as they are and with rows and
    /// columns up to 10^6 apart either way: the identity holds relative to the terms' sizes.
    @Test func thePairHoldsOnLargerAndOnStretchedModels() async throws {
        for (spread, columns) in [(0, false), (3, true), (6, false)] {
            var tally = R.Tally()
            for seed in 1...8 {
                let lp = ReviewTRE02Step1.stretched(seed, spread: spread, columns: columns, size: (30, 40))
                tally = tally + (try await R.walk(Simplex(.dual), lp, seed: UInt64(seed), nodes: 30, perturbed: seed % 2 == 0))
            }
            print("REVIEW32|stretched \(spread) columns \(columns): \(tally)")
            #expect(tally.missing + tally.stray + tally.wrongSize + tally.otherThanResult + tally.otherBound == 0, "\(tally)")
            #expect(tally.relative <= 1e-9, "\(tally)")
            #expect(tally.cutoffs > 20, "\(tally)")
        }
    }

    /// The engine under `InteriorPoint` ends the node of finding 1 at the cutoff with its pair.
    @Test func theEngineUnderInteriorPointHasThePair() async throws {
        let lp = R.blocks()
        let engine = InteriorPoint()
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        let result = try await engine.solveNode(
            &worker, changes: R.without(0), parent: root.state, cutoff: 0.5, iterationLimit: 1_000, gate: &gate)
        guard case .cutoff = result.outcome else { Issue.record("\(result.outcome)"); return }
        #expect(Simplex(.dual).lastDuals(worker.engine)?.y == [1.0 / 1024, 0, 0])
    }

    /// What finding 1 costs: the same searches with the two node engines. The answers agree;
    /// the rows that read the cutoff are the ones the interior point goes without.
    @Test func searchesWithTheInteriorPointKeepTheirAnswer() async throws {
        var rows = (simplex: 0, interiorPoint: 0)
        for lp in [NodePropagationTests.knapsack()] + (1...10).map({ DualProofTests.packing($0) }) {
            let options = SearchOptions(dualProofs: true)
            let a = try await DualProofTests.searched(lp, engine: Simplex(.dual), options: options)
            let b = try await DualProofTests.searched(lp, engine: InteriorPoint(), options: options)
            #expect(abs(a.summary.incumbent.objective - b.summary.incumbent.objective) <= 1e-9)
            rows.simplex += a.summary.cutoffProofsAdded
            rows.interiorPoint += b.summary.cutoffProofsAdded
        }
        print("REVIEW32|rows that read the cutoff, 11 searches: \(rows)")
        #expect(rows.simplex > 0)
    }

    /// The mutants of `Simplex.lastDuals` as pairs put into the step's own test: the engine's
    /// pair passes it at every node, the pair of the node before, the multipliers of the
    /// opposite sign and those of the engine's scaled space do not.
    @Test func theStepsTestRejectsTheseMutants() async throws {
        for substitute in R.Substitute.allCases where substitute != .root {
            let seen = try await R.nodesTheStepsTestRejects(substitute)
            print("REVIEW32|\(substitute.rawValue): \(seen)")
            switch substitute {
            case .own, .logicals: #expect(seen.rejected == 0 && seen.cutoffs == 146, "\(substitute): \(seen)")
            default: #expect(seen.rejected > 0, "\(substitute): \(seen)")
            }
        }
    }

    /// The repair of finding 3 as a measurement: with 1e-9 in the place of the 1e-6 the
    /// engine's pair still passes at every node and the root's is told from it.
    @Test func aMarginBelowTheCutoffsDistanceTellsTheRootsPair() async throws {
        let own = try await R.nodesTheStepsTestRejects(.own, margin: 1e-9)
        let root = try await R.nodesTheStepsTestRejects(.root, margin: 1e-9)
        print("REVIEW32|margin 1e-9: own \(own), root \(root)")
        #expect(own.rejected == 0, "\(own)")
        #expect(root.rejected > 40, "\(root)")
    }
}
