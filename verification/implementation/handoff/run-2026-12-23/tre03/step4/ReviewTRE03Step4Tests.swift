import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// The code review of step TRE-03.4 (specification v0.2 §8.9: the rows of the pool that read
/// the cutoff are read at the cutoff of the moment, and a node such a row closes or tightens
/// hands the tree that cutoff), 2026-12-23. What the two suites share.
enum ReviewTRE03Step4 {
    static let inf = Double.infinity
    static let alone = SearchOptions(dualProofs: true)
    static let both = SearchOptions(nodePropagation: true, dualProofs: true)
    typealias Rig = NodePropagationTests.Rig

    /// `NodePropagationTests.rig` with the gap and the feasibility tolerance as parameters.
    static func rig(
        _ lp: CompiledLP, options: SearchOptions, gap: Gap, objectiveStep: Double = 0
    ) async throws -> Rig<Simplex> {
        let engine = Simplex(.dual)
        var worker = engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let root = try await engine.solveRoot(&worker, gate: &gate)
        guard case .optimal(let objective, let x, let d) = root.outcome else { throw NodePropagationTests.RootNotOptimal() }
        let state = NodeState(
            state: root.state, objective: objective, reducedCosts: Array(d.prefix(lp.n)),
            values: Array(x.prefix(lp.n)), checkedBound: root.dualBound.map { Swift.min(objective, $0) })
        let tree = SearchTree<Basis>(
            columns: lp.n, selection: .bestBound, deterministic: true, gap: gap, nodeLimit: nil,
            memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now, lower: lp.xl, upper: lp.xu)
        let search = TreeSearch(
            engine: engine, lp: lp, isInteger: lp.integerMask(), branching: .mostFractional, heuristics: .none,
            gap: gap, objectiveStep: objectiveStep, integrality: 1e-6, feasibility: 1e-7,
            nodeIterationLimit: 1_000, tree: tree, sink: EventSink(nil), deadline: .none, rootState: state,
            budget: ConcurrencyBudget(threads: 1), context: SolveContext(), evaluator: nil, seed: 0, flip: 1,
            options: options)
        return Rig(lp: lp, tree: tree, search: search, root: root, objective: objective)
    }

    /// `DualProofTests.searched` on that rig: a whole search with one worker.
    static func searched(
        _ lp: CompiledLP, options: SearchOptions, gap: Gap, objectiveStep: Double = 0, prefilled seed: Int? = nil
    ) async throws -> TreeSummary {
        let rig = try await rig(lp, options: options, gap: gap, objectiveStep: objectiveStep)
        if let seed { for row in rows(of: rig, seed: seed) { _ = await rig.tree.addProof(row, node: 0) } }
        guard case .optimal(let objective, let x, let d) = rig.root.outcome else { throw NodePropagationTests.RootNotOptimal() }
        let bound = rig.root.dualBound.map { min(objective, $0) } ?? objective
        let root = Node<Basis>(
            id: 0, changes: [], bound: bound, depth: 0, estimate: objective, parentState: nil, branch: nil, attempt: 0)
        var worker = rig.search.engine.makeWorker(lp: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.expand(
            node: root, changes: [], objective: objective, bound: bound, x: Array(x.prefix(lp.n)),
            reducedCosts: Array(d.prefix(lp.n)), state: rig.root.state, worker: &worker, gate: &gate, scratch: &scratch)
        let first = await rig.tree.begin(
            root: root, children: expansion.children, iterations: expansion.iterations, pruned: expansion.pruned)
        await rig.search.workerLoop(&worker, first: first)
        return await rig.tree.summary()
    }

    /// Eight rows that read the cutoff, valid by `R6_weak_duality`: of the root's multipliers,
    /// of half and three quarters of them, and of random ones.
    static func rows(of rig: Rig<Simplex>, seed: Int) -> [DualProofRow] {
        let lp = rig.lp
        guard case .optimal(_, _, let d) = rig.root.outcome, d.count == lp.n + lp.m else { return [] }
        var rng = SeededGenerator(seed: UInt64(78_000 + seed))
        return (0..<8).compactMap { k in
            let y: [Double] =
                k < 3 ? d[lp.n...].map { $0 * [1, 0.5, 0.75][k] } : (0..<lp.m).map { _ in Double(rng.integer(in: -8...8)) / 8 }
            return DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp, feasibility: 1e-7)?
                .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
        }
    }

    /// The pure integer models: name and problem.
    static func pure(_ seeds: ClosedRange<Int>) -> [(String, CompiledLP)] {
        seeds.flatMap { k in
            [
                ("model \(k)", DualProofTests.model(k)), ("packing \(k)", DualProofTests.packing(k)),
                ("covers \(k)", ReviewTRE02Step7.covers(k)), ("knapsacks \(2 * k - 1)", ReviewTRE02Step7.knapsacks(2 * k - 1)),
            ]
        }
    }

    /// min x + z over whole x, z in [0, 10] and a free-of-cost whole w in [0, 10], x ≥ w a row.
    static func threeColumns() -> CompiledLP {
        NodePropagationTests.problem(
            c: [1, 1, 0], xl: [0, 0, 0], xu: [10, 10, 10], integers: [0, 1, 2], rows: [([(0, 1), (2, -1)], 0, inf)])
    }

    /// The row of the multiplier 0 on `threeColumns`: x + z ≤ U.
    static let objectiveRow = DualProofRow(
        columns: [0, 1], coefficients: [1, 1], constant: 0, usesCutoff: true, lastActive: 0)
    /// x ≥ 8, as a row that does not read the cutoff.
    static let xIsEight = DualProofRow(columns: [0], coefficients: [1], constant: 8, usesCutoff: false, lastActive: 0)

    static func changes(_ bounds: [(Double, Double)]) -> [BoundChange] {
        bounds.enumerated().map { BoundChange(column: Int32($0), lower: $1.0, upper: $1.1) }
    }

    static func offer(_ value: Double, to rig: Rig<Simplex>) async {
        _ = await rig.tree.offerIncumbent(
            objective: value, x: [Double](repeating: 0, count: rig.lp.n), node: 0, source: "test", reportedObjective: value)
    }
}

/// What should hold and does not (red).
@Suite struct ReviewTRE03Step4FindingTests {
    typealias R = ReviewTRE03Step4

    /// The step let the rows that read the cutoff into the pass, and left the sentence that
    /// explained it for the others: "A pooled row holds at every feasible point of the
    /// search, so what it excludes of the node's box holds no feasible point". A row that
    /// reads the cutoff holds at the points worth at most the cutoff only
    /// (`R6a_row_at_any_cutoff`), and what it excludes can hold feasible points: the
    /// next paragraph of the same comment says so, and
    /// `whatACutoffRowTakesLiesAtOrAboveTheCutoffHandedOver` finds them.
    @Test func theCommentOfThePassDoesNotSayThatEveryPooledRowHoldsAtEveryFeasiblePoint() throws {
        let text = try ReviewTRE02Step7.source("Sources/ZTronLPBranchAndBound/TreeSearch.swift")
        #expect(!text.contains("A pooled row holds at every feasible point of the search, so what it"))
    }

    /// `solveAndExpand` says of a node the pass closes that it hands the tree "the cutoff under
    /// which the global bounds were written", and `propagateNode` "`boundsCutoff` like any
    /// other". Since the step it is the lower of that and of the cutoff the pool's rows were
    /// read at.
    @Test func theCommentsOfAClosedNodeNameBothCutoffs() throws {
        let text = try ReviewTRE02Step7.source("Sources/ZTronLPBranchAndBound/TreeSearch.swift")
        #expect(!text.contains("it is read on is the node's inside the base level, so a node it closes hands over\n    /// `boundsCutoff` like any other"))
        #expect(!text.contains("closes costs no LP; it hands the tree the cutoff under which the global bounds were\n        // written, as a node cut off by its LP bound does"))
    }

    /// `WorkerScratch.proofCutoff` and `propagateNode` say that the node "hands the tree this
    /// cutoff". Under an objective step it hands over nothing (`TreeSearch.handedOver`), as
    /// the author's own test expects; neither comment says so.
    @Test func theCommentsOfTheHandOverNameTheObjectiveStep() throws {
        let text = try ReviewTRE02Step7.source("Sources/ZTronLPBranchAndBound/TreeSearch.swift")
        func passage(from start: String, to end: String) -> String {
            guard let a = text.range(of: start), let b = text.range(of: end, range: a.upperBound..<text.endIndex) else { return "" }
            return String(text[a.lowerBound..<b.lowerBound])
        }
        let field = passage(from: "/// The lowest cutoff at which a row of the pool", to: "var proofCutoff")
        let pass = passage(from: "/// **A row that reads the cutoff** (row TRE-03.4", to: "/// **With `dualProofs` and without")
        #expect(field.contains("step"))
        #expect(pass.contains("objective step"))
    }

    /// `searchesThatReadCutoffRowsReachTheOptimum` prints how many nodes a cutoff row closed and
    /// asserts nothing of it, nor of the bound the search claims. It stays green with the
    /// rows never read and with `+∞` handed over (mutants 4 and 1 of the review).
    @Test func theSearchesOfTheStepAssertThatACutoffRowClosedANode() throws {
        let text = try ReviewTRE02Step7.source("Tests/ZTronLPBranchAndBoundTests/DualProofCutoffTests.swift")
        let start = text.range(of: "func searchesThatReadCutoffRowsReachTheOptimum()")?.upperBound ?? text.endIndex
        let body = text[start...].prefix(1_800)
        #expect(body.contains("#expect(closed > 0"))
        #expect(body.contains("provenBound"))
    }

    /// Seen beside the step, in older code (`solveAndExpand`, the case `.cutoff`): with the
    /// option off as with it on, `knapsacks(17)` at a gap of 0.5 (absolute 1) ends complete with
    /// its optimum −2 and the bound −3.0000000000000018 where the cutoff is −3: a node the
    /// engine cut off hands over its checked bound, a few units in the last place below the
    /// cutoff, and `BranchAndBound` would answer `.feasible(.searchExhausted)`.
    @Test func aSearchAtAWideGapEndsWithAProof() async throws {
        let summary = try await R.searched(ReviewTRE02Step7.knapsacks(17), options: .none, gap: Gap(relative: 0.5, absolute: 1))
        #expect(summary.boundWithinGap, "bound \(summary.provenBound), incumbent \(summary.incumbent.objective), \(summary.closeReason)")
    }
}

/// What was attacked and holds (green).
@Suite struct ReviewTRE03Step4ConfirmationTests {
    typealias R = ReviewTRE03Step4
    static let inf = Double.infinity

    /// The step's invariant (`R4e_close`, `R4e_tighten`), by enumeration. Pools of rows of
    /// random multipliers and of the root's own, random boxes, a falling sequence of incumbents
    /// at values of feasible points, gaps from 1e-9 to a quarter: every feasible point that the
    /// pass takes from the node (the node closed, or a bound handed back) is worth at least
    /// the cutoff it writes to `proofCutoff`, which is the current one; when it writes none, no
    /// point is taken. Teeth: some of the points taken are better than the incumbent, so `+∞`
    /// would be a false claim for them.
    @Test func whatACutoffRowTakesLiesAtOrAboveTheCutoffHandedOver() async throws {
        var (closed, tightened, taken, better, skipped) = (0, 0, 0, 0, 0)
        for (name, lp) in R.pure(1...6) {
            guard let points = IntegerEnumeration.feasiblePoints(of: lp), !points.isEmpty else { continue }
            let values = points.map { lp.internalObjective(at: $0) }
            for (k, options) in [R.alone, R.both].enumerated() {
                for (g, gap) in [Gap(relative: 1e-9, absolute: 1e-9), Gap(), Gap(relative: 0.25, absolute: 0.25)].enumerated() {
                    guard let rig = try? await R.rig(lp, options: options, gap: gap) else { continue }
                    var rng = SeededGenerator(seed: UInt64(77_000 + 10 * name.count + 3 * k + g))
                    var added = 0
                    guard case .optimal(_, _, let d) = rig.root.outcome else { continue }
                    for r in 0..<6 {
                        let y: [Double] =
                            r == 0 && d.count == lp.n + lp.m
                            ? Array(d[lp.n...]) : (0..<lp.m).map { _ in Double(rng.integer(in: -20...20)) / 8 }
                        guard
                            let row = DualProofRow.fromCutoff(y: y, reducedCosts: [], lp: lp, feasibility: 1e-7)?
                                .cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n)
                        else { continue }
                        if await rig.tree.addProof(row, node: 0) { added += 1 }
                    }
                    guard added > 0 else { continue }
                    var scratch = WorkerScratch()
                    let worst = values.max() ?? 0
                    var level = worst
                    for step in 0..<12 {
                        if step > 1 {
                            // A falling incumbent: the value of a point at or below the last one.
                            level = values.filter { $0 <= level }[rng.integer(in: 0...(values.filter { $0 <= level }.count - 1))]
                            await R.offer(level, to: rig)
                        }
                        let box = (0..<lp.n).map { j -> (Double, Double) in
                            guard rng.chance(0.4) else { return (lp.xl[j], lp.xu[j]) }
                            let a = Double(rng.integer(in: Int(lp.xl[j])...Int(lp.xu[j])))
                            return rng.chance(0.5) ? (a, lp.xu[j]) : (lp.xl[j], a)
                        }
                        let changes = R.changes(box)
                        scratch.proofCutoff = Self.inf
                        let result = await rig.search.propagateNode(changes, node: step + 1, scratch: &scratch)
                        let cutoff = rig.search.currentCutoff()
                        #expect(scratch.proofCutoff == Self.inf || scratch.proofCutoff == cutoff, "\(name)")
                        if cutoff == Self.inf { skipped += 1 }
                        if result == nil { closed += 1 } else if scratch.proofCutoff < Self.inf { tightened += 1 }
                        let left = result.map { found in
                            (0..<lp.n).map { j -> (Double, Double) in
                                found.integer.first { Int($0.column) == j }.map { ($0.lower, $0.upper) } ?? box[j]
                            }
                        }
                        for (p, value) in zip(points, values) where (0..<lp.n).allSatisfy({ box[$0].0 <= p[$0] && p[$0] <= box[$0].1 }) {
                            if let left, (0..<lp.n).allSatisfy({ left[$0].0 <= p[$0] && p[$0] <= left[$0].1 }) { continue }
                            taken += 1
                            if value < level { better += 1 }
                            // `boundsCutoff` is +∞ here: nothing was written into the global bounds.
                            #expect(value >= scratch.proofCutoff, "\(name), \(options), \(gap): \(p) worth \(value), handed over \(scratch.proofCutoff)")
                        }
                    }
                }
            }
        }
        print("TRE-03.4 review|pass: \(closed) closed, \(tightened) tightened, \(taken) points taken, \(better) better than the incumbent, \(skipped) without one")
        #expect(closed > 0 && tightened > 0 && taken > 0 && better > 0 && skipped > 0)
    }

    /// The false claim `+∞` would be, through the tree: the incumbent 10, a gap of a half (the
    /// cutoff 5) and one node, x ≥ 3 and z ≥ 4, whose best point is worth 7. The row x + z ≤ U
    /// closes it, and the tree ends with the bound 5 and not with "10 is optimal".
    @Test func aBetterPointInANodeACutoffRowClosedStaysUnderTheBoundOfTheTree() async throws {
        for options in [R.alone, R.both] {
            let rig = try await R.rig(R.threeColumns(), options: options, gap: Gap(relative: 0.5, absolute: 0.5))
            #expect(await rig.tree.addProof(R.objectiveRow, node: 0))
            await R.offer(10, to: rig)
            let child = NodeDraft<Basis>(changes: R.changes([(3, 10), (4, 10), (0, 10)]), bound: 0, depth: 1, estimate: 0)
            let first = await rig.tree.begin(root: NodePropagationTests.node([], id: 0), children: [child], iterations: 0)
            var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
            await rig.search.workerLoop(&worker, first: first)
            let summary = await rig.tree.summary()
            #expect(summary.nodesClosedByCutoffProofs == 1 && summary.lpIterations == 0, "\(options)")
            #expect(summary.provenBound == 5 && summary.boundWithinGap, "\(options): \(summary.provenBound)")
        }
    }

    /// Whole searches at wide and narrow gaps, without an objective step, the pool filled with
    /// eight valid rows before the first node: the bound a search
    /// claims is never above the optimum of the enumeration, and an incumbent it calls optimal
    /// is within the gap of it. With a gap of a quarter a node closed by a cutoff row can hold
    /// the optimum, and only the cutoff handed over keeps the claim right.
    @Test func aSearchNeverClaimsABoundAboveTheOptimum() async throws {
        var (closed, below, searches) = (0, 0, 0)
        for (index, (name, lp)) in R.pure(1...12).enumerated() {
            guard let optimum = IntegerEnumeration.optimum(of: lp)?.objective else { continue }
            for options in [R.alone, R.both] {
                for gap in [Gap(relative: 1e-9, absolute: 1e-9), Gap(), Gap(relative: 0.25, absolute: 0.25), Gap(relative: 0.5, absolute: 1)] {
                    guard let summary = try? await R.searched(lp, options: options, gap: gap, prefilled: index) else { continue }
                    searches += 1
                    closed += summary.nodesClosedByCutoffProofs
                    let incumbent = summary.incumbent.objective
                    #expect(DualProofTests.ended(summary), "\(name): \(summary.closeReason)")
                    if !summary.boundWithinGap {
                        // Not the pool's doing where the search without any option says the same
                        // (`aSearchAtAWideGapEndsWithAProof` of the findings).
                        let plain = try await R.searched(lp, options: .none, gap: gap)
                        #expect(!plain.boundWithinGap, "\(name), \(options), \(gap): bound \(summary.provenBound), incumbent \(incumbent)")
                    }
                    #expect(summary.provenBound <= optimum + 1e-7, "\(name), \(options), \(gap): bound \(summary.provenBound), optimum \(optimum)")
                    #expect(incumbent >= optimum - 1e-7 && incumbent <= optimum + gap.slack(for: incumbent) + 1e-7, "\(name): \(incumbent), \(optimum)")
                    if incumbent > optimum + 1e-7 { below += 1 }
                }
            }
        }
        print("TRE-03.4 review|searches: \(searches), \(closed) nodes closed with a cutoff row, \(below) ended above the optimum within the gap")
        #expect(closed > 0 && below > 0)
    }

    /// The same under an objective step of 1 (whole costs), where nothing is handed over: the
    /// answer is the optimum itself.
    @Test func underAnObjectiveStepTheAnswerIsTheOptimum() async throws {
        var closed = 0
        for (index, (name, lp)) in R.pure(1...12).enumerated() {
            guard let optimum = IntegerEnumeration.optimum(of: lp)?.objective else { continue }
            for options in [R.alone, R.both] {
                guard let summary = try? await R.searched(lp, options: options, gap: Gap(), objectiveStep: 1, prefilled: index) else { continue }
                closed += summary.nodesClosedByCutoffProofs
                #expect(DualProofTests.ended(summary) && summary.boundWithinGap, "\(name): \(summary.closeReason)")
                #expect(abs(summary.incumbent.objective - optimum) <= 1e-7, "\(name): \(summary.incumbent.objective), \(optimum)")
                #expect(summary.provenBound <= optimum + 1e-7, "\(name): \(summary.provenBound)")
            }
        }
        print("TRE-03.4 review|step 1: \(closed) nodes closed with a cutoff row")
        #expect(closed > 0)
    }

    /// Mixed models through `BranchAndBound`: both node engines, one deterministic worker and
    /// three free ones, narrow and wide gaps; the reference solves an LP for each assignment.
    @Test func mixedModelsAreAnsweredWithinTheGapByOneAndByThreeWorkers() async throws {
        var refused: [String] = []
        for k in 1...10 {
            for (name, lp) in [("planted \(k)", ReviewTRE02Step7.planted(k)), ("mixedCycles \(k)", ReviewTRE02Step7.mixedCycles(k))] {
                let optimum = try await ReviewTRE02Step7.reference(lp)
                for options in [R.alone, R.both] {
                    for gap in [Gap(relative: 1e-9, absolute: 1e-9), Gap(relative: 0.25, absolute: 0.25)] {
                        for (engine, free) in [(Simplex(.dual), false), (Simplex(.dual), true), (Simplex(.primal), false)] {
                            let answer = try await ReviewTRE02Step7.solve(
                                lp, options, engine: engine, deterministic: !free, threads: free ? 3 : nil, gap: gap)
                            let label = "\(name), \(options.nodePropagation ? "both" : "alone"), \(gap.relative), \(free ? "three workers" : "one"), \(engine.method)"
                            guard answer.status == .optimal, let value = answer.objectiveValue, let bound = answer.bound else {
                                var without = options
                                without.dualProofs = false
                                let plain = try await ReviewTRE02Step7.solve(
                                    lp, without, engine: engine, deterministic: !free, threads: free ? 3 : nil, gap: gap)
                                if plain.status != answer.status { refused.append("\(label): \(answer.status), without \(plain.status)") }
                                continue
                            }
                            #expect(value >= optimum - 1e-5 && value <= optimum + gap.slack(for: value) + 1e-5, "\(label): \(value), \(optimum)")
                            #expect(bound <= optimum + 1e-5, "\(label): bound \(bound), \(optimum)")
                        }
                    }
                }
            }
        }
        #expect(refused.isEmpty, "\(refused)")
    }

    /// A maximization, through `BranchAndBound`: the row lives in the minimization form.
    @Test func aMaximizationReachesItsOptimum() async throws {
        for k in 1...8 {
            let lp = InstanceGenerator.randomMILP(rows: 4, columns: 8, seed: UInt64(300 + k), upper: 2)
            guard let optimum = IntegerEnumeration.optimum(of: lp)?.objective else { continue }
            for options in [R.alone, R.both] {
                let answer = try await ReviewTRE02Step7.solve(lp, options)
                #expect(answer.status == .optimal && abs((answer.objectiveValue ?? .nan) - optimum) <= 1e-4 * max(1, abs(optimum)), "\(k): \(answer.status)")
            }
        }
    }

    /// Who closes the node does not matter, only what it stood on. At the cutoff 12.0001 the
    /// row x + z ≤ U moves x ≤ 7 on the node x ≥ 6, z ≥ 5, and the row x ≥ 8 closes it on
    /// that bound; in the other order x ≥ 8 comes first and the cutoff row closes it: the
    /// cutoff is handed over both times. The row x ≥ 8 alone on x ≤ 7 closes a node and hands
    /// over nothing, the cutoff row behind it unread. No author's test has the first.
    @Test func aRowThatClosesOnABoundACutoffRowMovedHandsOverTheCutoff() async throws {
        let node = R.changes([(6, 10), (5, 10), (0, 10)])
        for options in [R.alone, R.both] {
            for pool in [[R.objectiveRow, R.xIsEight], [R.xIsEight, R.objectiveRow]] {
                let rig = try await R.rig(R.threeColumns(), options: options, gap: Gap())
                for row in pool { #expect(await rig.tree.addProof(row, node: 0)) }
                await R.offer(12.0013, to: rig)
                let twelve = rig.search.currentCutoff()
                var scratch = WorkerScratch()
                #expect(await rig.search.propagateNode(node, node: 1, scratch: &scratch) == nil)
                #expect(scratch.proofCutoff == twelve, "\(options): \(scratch.proofCutoff)")
                #expect(await rig.tree.nodesClosedByCutoffProofs == 1)

                scratch.proofCutoff = Self.inf
                let low = R.changes([(0, 7), (0, 0), (0, 0)])
                #expect(await rig.search.propagateNode(low, node: 2, scratch: &scratch) == nil)
                #expect(scratch.proofCutoff == Self.inf, "\(options): \(scratch.proofCutoff)")
                #expect(await rig.tree.nodesClosedByCutoffProofs == 1)
            }
        }
    }

    /// The same with a row of the matrix, x ≥ w, on the node w ≥ 8: with `nodePropagation` it
    /// closes the node on x ≤ 7 and the cutoff is handed over; with `dualProofs` alone the rows
    /// of the matrix are not read, the node stays open and hands over nothing.
    @Test func aMatrixRowThatClosesOnABoundACutoffRowMovedHandsOverTheCutoff() async throws {
        let node = R.changes([(0, 10), (5, 10), (8, 10)])
        for options in [R.alone, R.both] {
            let rig = try await R.rig(R.threeColumns(), options: options, gap: Gap())
            #expect(await rig.tree.addProof(R.objectiveRow, node: 0))
            await R.offer(12.0013, to: rig)
            var scratch = WorkerScratch()
            let result = await rig.search.propagateNode(node, node: 1, scratch: &scratch)
            #expect((result == nil) == options.nodePropagation)
            #expect(scratch.proofCutoff == (options.nodePropagation ? rig.search.currentCutoff() : Self.inf))
        }
    }

    /// What one node hands over is its own: after a node that a cutoff row closed, a node that
    /// is empty by its own bounds hands over nothing (`process` resets `proofCutoff`).
    @Test func theHandOverOfOneNodeDoesNotReachTheNext() async throws {
        for options in [R.alone, R.both] {
            let rig = try await R.rig(R.threeColumns(), options: options, gap: Gap())
            #expect(await rig.tree.addProof(R.objectiveRow, node: 0))
            await R.offer(10, to: rig)
            var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let first = try await rig.search.process(
                NodePropagationTests.node(R.changes([(6, 10), (5, 10), (0, 10)]), id: 1), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(first.closedByPropagation && first.pruned == rig.search.currentCutoff())
            let empty = try await rig.search.process(
                NodePropagationTests.node(R.changes([(3, 2), (0, 10), (0, 10)]), id: 2), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(empty.closedByPropagation && empty.pruned == Self.inf, "\(options): \(empty.pruned)")
        }
    }

    /// A node that stays open but keeps a bound a cutoff row moved hands over the cutoff beside
    /// its children or its answer (`R4e_tighten`), through `process`: the node x ≤ 10, z ≥ 3 at
    /// the incumbent 10 loses the points with x > 6.
    @Test func anOpenNodeThatKeepsAMovedBoundHandsOverTheCutoffThroughProcess() async throws {
        let rig = try await R.rig(R.threeColumns(), options: R.both, gap: Gap())
        #expect(await rig.tree.addProof(R.objectiveRow, node: 0))
        await R.offer(10, to: rig)
        let cutoff = rig.search.currentCutoff()
        var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        var scratch = WorkerScratch()
        let expansion = try await rig.search.process(
            NodePropagationTests.node(R.changes([(0, 10), (3, 10), (0, 10)]), id: 1), worker: &worker, gate: &gate, scratch: &scratch)
        #expect(!expansion.closedByPropagation && scratch.proofCutoff == cutoff && expansion.pruned <= cutoff)
    }

    /// A measurement, no limit asserted: the pass over 1,000 rows of 40 columns that do nothing,
    /// read as rows that do and do not read the cutoff.
    @Test func whatReadingAThousandCutoffRowsCosts() async throws {
        let n = 200
        let lp = NodePropagationTests.problem(
            c: [Double](repeating: 1, count: n), xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            integers: (0..<n).map { Int32($0) }, rows: (0..<200).map { i in ((0..<n).map { ($0, Double(1 + (i + $0) % 3)) }, 0, Self.inf) })
        var seconds: [Double] = []
        for uses in [false, true] {
            let rig = try await R.rig(lp, options: R.alone, gap: Gap())
            for r in 0..<1_000 {
                let columns = (0..<40).map { Int32(($0 * 5 + r) % n) }.sorted()
                let sign = uses ? 1.0 : -1.0
                _ = await rig.tree.addProof(
                    DualProofRow(columns: columns, coefficients: columns.map { sign * (1 + Double((Int($0) * 7 + r) % 1_009) / 97) },
                        constant: uses ? 0 : -1e6, usesCutoff: uses, lastActive: 0), node: 0)
            }
            await R.offer(1e6, to: rig)
            var scratch = WorkerScratch()
            _ = await rig.search.propagateNode([], scratch: &scratch)
            let count = scratch.proofs.rows.count
            let clock = ContinuousClock()
            let time = await clock.measure { for _ in 0..<10 { _ = await rig.search.propagateNode([], scratch: &scratch) } }
            seconds.append(Double(time.components.seconds) + Double(time.components.attoseconds) * 1e-18)
            print("TRE-03.4 review|cost: usesCutoff \(uses), \(count) rows, \(seconds.last! / 10) s a pass")
        }
        #expect(seconds.count == 2)
    }
}
