import Testing
import ZTronLPCore
import ZTronLPSimplex
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

/// What the group review of SPX-01 found that is older than the group and had no test
/// (specification v0.2 §13.17 item 77 (i)), each as a test that failed when it was written; the
/// ones of 77 (i) 2 pass since the repair of item 77 (b). Here the ones that need a search; the
/// ones that show on the simplex alone are in the suite of the same name of
/// `ZTronLPSimplexTests`. The models and the audited node engine are those of the review
/// (`ReviewSPX01GroupSearchTests.swift`). An optimum called exact comes from a branch and bound
/// in rational arithmetic on the model as written to an MPS file.
@Suite(.serialized) struct SimplexOlderFindingTests {
    typealias M = ReviewSPX01GroupSearchModel

    /// Item 77 (i) 1, in a search: `BranchAndBound(deterministic: true)` promises identical
    /// results and events from run to run (rule C9). The unit vertex cover of 22 vertices and 60
    /// edges, dual engine, default cuts, one thread: with the cuts its LPs reach the sizes at
    /// which the dense solve depends on the place of its right-hand side
    /// (`theDenseSolveGivesTheSameBitsWhereverItsRightHandSideLies` in `ZTronLPSimplexTests`).
    /// Between two searches one array of 76 numbers more is kept, as any caller may keep one.
    @Test func aDeterministicSearchIsTheSameEachTimeInOneProcess() async throws {
        let lp = NodeHotStartReviewTests.vertexCover(vertices: 22, edges: 60, seed: 1, unitCosts: true)
        let search = BranchAndBound(engine: Simplex(.dual), cuts: .default, deterministic: true, seed: 7)
        var kept: [[Double]] = []
        var different: [[String]] = []
        var counts: [Int] = []
        for k in 0..<16 {
            let print = try await DeterminismAcrossThreadsTests.fingerprint(search, lp, threads: 1)
            if let at = different.firstIndex(of: print) {
                counts[at] += 1
            } else {
                different.append(print)
                counts.append(1)
            }
            kept.append([Double](repeating: Double(k), count: 76))
        }
        #expect(kept.count == 16)
        let iterations = different.map { $0.first { $0.hasPrefix("LP iterations") } ?? "" }
        #expect(different.count == 1, "16 runs of one deterministic search, \(different.count) fingerprints, \(counts) times: \(iterations)")
    }

    struct Search: CustomTestStringConvertible, Sendable {
        var kind: String
        var seed: Int
        var cuts = false
        var testDescription: String { "\(kind) \(seed), dual\(cuts ? ", default cuts" : "")" }
    }

    /// Item 77 (i) 2: nodes cut off wrongly with nothing planted. The nine searches, of the 840
    /// of the review, that held its 33 cases until the repair of item 77 (b): near-parallel
    /// rows, dual engine, 250 nodes. After each `.cutoff` the audit solves the node's LP by
    /// itself; in the 33 its optimum was below the cutoff by more than 1e-6. The bounds handed
    /// over with those answers were far below the cutoff (down to −2.2e9), and the loop had
    /// stopped at a basis with a reduced cost of the wrong sign (by 0.66 to 1,502), where its
    /// objective is no bound: the LP of two rows in
    /// `theDualMethodDoesNotAnswerCutoffAboveTheOptimum` shows how that comes about.
    @Test(arguments: [
        Search(kind: "both8Parallel", seed: 5), Search(kind: "both8Parallel", seed: 5, cuts: true),
        Search(kind: "both8Parallel", seed: 9, cuts: true), Search(kind: "both8Parallel", seed: 10),
        Search(kind: "both8Parallel", seed: 10, cuts: true), Search(kind: "both8Parallel", seed: 21),
        Search(kind: "both8Parallel", seed: 21, cuts: true), Search(kind: "parallel", seed: 21),
        Search(kind: "parallel", seed: 21, cuts: true),
    ])
    func noNodeIsCutOffBelowItsCutoff(_ search: Search) async throws {
        let audit = ReviewSPX01GroupAudit()
        let analysis = try await BranchAndBound(
            engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(.dual), audit: audit), cuts: search.cuts ? .default : .none,
            nodeLimit: 250, deterministic: true
        ).solve(M.hard(search.kind, search.seed), context: SolveContext())
        #expect(
            audit.falseCutoffs == 0,
            "\(audit.falseCutoffs) of \(audit.cutoffs) cutoffs are above the optimum of the node's LP, by up to \(audit.worstShortfall); the search ends \(M.name(analysis.status)) with \(analysis.objectiveValue ?? .nan)")
    }

    /// What item 77 (i) 2 cost the caller: the search lost the optimum. both8Parallel, seed 5:
    /// until the repair of item 77 (b) the dual engine ended "feasible, search exhausted" on
    /// 82.217368 without cuts and on 82.290345 with them, where the primal engine ends optimal
    /// with 80.978746. That is the optimum within the feasibility tolerance and not the exact
    /// one: see the twin below.
    @Test(arguments: [false, true])
    func aSearchWithTheDualEngineKeepsItsOptimum(cuts: Bool) async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(.dual), cuts: cuts ? .default : .none, nodeLimit: 250, deterministic: true
        ).solve(M.hard("both8Parallel", 5), context: SolveContext())
        let value = analysis.objectiveValue ?? .nan
        #expect(
            analysis.status == .optimal && abs(value - 80.978746) <= 1e-4 * 81,
            "the optimum is 80.978746: \(M.name(analysis.status)) with \(value), bound \(analysis.bound ?? .nan)")
    }

    /// The corrected twin of the test above, whose number is the optimum as the engines see it and
    /// not the exact one. In exact arithmetic the optimum of both8Parallel, seed 5, is 82.121812,
    /// at the integers below; HiGHS 1.16 answers 82.121812 at a feasibility tolerance of 1e-9 and
    /// 80.978746 at its default one, 1e-6. The point both engines of the package end on has the
    /// exact optimum's integers and misses one row by 1.8e-10 of its side, which is worth 1.14.
    @Test(arguments: [false, true])
    func aSearchWithTheDualEngineEndsOnTheIntegersOfTheExactOptimum(cuts: Bool) async throws {
        let lp = M.hard("both8Parallel", 5)
        let analysis = try await BranchAndBound(
            engine: Simplex(.dual), cuts: cuts ? .default : .none, nodeLimit: 250, deterministic: true
        ).solve(lp, context: SolveContext())
        let value = analysis.objectiveValue ?? .nan
        let integers = analysis.primal.map { point in lp.integerColumns.map { point[Int($0)] } } ?? []
        #expect(
            analysis.status == .optimal && integers == [0, 0, 0, 2, 0, 0, 0, 4, 3, 0, 6, 0, 0, 3, 0],
            "\(M.name(analysis.status)) with \(value) at \(integers), bound \(analysis.bound ?? .nan)")
    }

    /// The corrected twin of `ReviewSPX01GroupSearchConfirmationTests`
    /// `.theLargerIllConditionedSearchesAreThoseBeforeTheGroup`, whose digest and counts hold the
    /// 2 false cutoffs of one search, both8Parallel seed 5 with the dual engine. Without them
    /// that search is another one, and the 47 others were bit for bit those of the sources before
    /// the repair: `others` is their digest, measured on both.
    ///
    /// Re-read on 2026-12-23: 43 of the 47 are what they were. Three were numerical failures and
    /// are optimal since a refused leaf is solved once more, whole (§13.17 item 75 (c)):
    /// both8Parallel 2 primal at 95.75884192048557, parallel 3 dual at 144.76295299127995 and
    /// nearContradictory 0 dual at 71.4733400576113. HiGHS 1.16.1 at tolerances of 1e-9 and a gap of
    /// zero answers 95.7588419204856, 144.7629529912781 and 71.4733400576113. The fourth, parallel
    /// 2 primal, has the same objective to the bit and the same nodes, with 184 LP iterations
    /// where it had 182.
    @Test func theLargerIllConditionedSearchesHoldNoFalseCutoff() async throws {
        var lines: [String] = []
        var cutoffs = 0, falseCutoffs = 0, nodes = 0, falseInfeasible = 0
        for kind in ["both8Parallel", "parallel", "bigM", "nearContradictory"] {
            for seed in 0..<6 {
                let lp = M.hard(kind, seed)
                for method in [Simplex.Method.dual, .primal] {
                    let audit = ReviewSPX01GroupAudit()
                    let a = try await BranchAndBound(
                        engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), nodeLimit: 250, deterministic: true
                    ).solve(lp, context: SolveContext())
                    lines.append(
                        "\(kind) \(seed) \(method) \(M.name(a.status)) o\(a.objectiveValue.map { String($0.bitPattern, radix: 16) } ?? "-") n\(a.nodesProcessed) i\(a.lpIterations)")
                    cutoffs += audit.cutoffs
                    falseCutoffs += audit.falseCutoffs
                    falseInfeasible += audit.falseInfeasible
                    nodes += audit.nodes
                }
            }
        }
        typealias Reference = ReviewSPX01GroupSearchConfirmationTests
        let moved = lines.filter { $0.hasPrefix("both8Parallel 5 dual") }
        let others = Reference.digest(lines.filter { !$0.hasPrefix("both8Parallel 5 dual") })
        let record: Comment =
            "\(nodes) node LPs, \(cutoffs) ended by the cutoff, \(falseCutoffs) wrongly, \(falseInfeasible) wrongly infeasible; others 0x\(String(others, radix: 16)), all 0x\(String(Reference.digest(lines), radix: 16)); \(moved)"
        print("ANSWER CHECK larger searches: \(record)")
        // `others` was 0xe08f_54ce_4059_158a before the refused leaves of three searches were solved whole.
        #expect(falseCutoffs == 0 && falseInfeasible == 0 && others == 0x739e_fcb0_f0f7_b8ff, record)
    }

    /// Item 77 (i) 3, settled: on both8Parallel, seed 28, the dual search is right and the primal
    /// one is wrong. The exact optimum is 73.618141, and HiGHS 1.16 answers 73.618139 on the same
    /// model with its rows and columns scaled to entries near 1, at tolerances of 1e-6 to 1e-10.
    /// The dual engine proves 73.618141; the primal engine holds an incumbent of 61.654168, a
    /// value no point of the model has. In exact arithmetic that point breaks one row, by 7.0e-9
    /// of its side: 8.1e-11, where the largest coefficient of the row is 0.0019, and
    /// `IncumbentRule` admits up to 1e-7 of that coefficient. The model is that sensitive: with
    /// every row relaxed by 1e-9 of its own side the exact optimum is 69.757, by 1e-8 it is
    /// 58.293. So the point is one the tolerance allows, and its value is still wrong by 16 %.
    @Test func thePrimalSearchHoldsNoIncumbentBelowTheOptimum() async throws {
        let analysis = try await BranchAndBound(
            engine: Simplex(.primal), nodeLimit: 250, deterministic: true
        ).solve(M.hard("both8Parallel", 28), context: SolveContext())
        let value = analysis.objectiveValue ?? .nan
        #expect(
            value >= 73.618141 - 1e-4 * 74,
            "the optimum is 73.618141: \(M.name(analysis.status)) with an incumbent of \(value), bound \(analysis.bound ?? .nan)")
    }

    struct Small: CustomTestStringConvertible, Sendable {
        var kind: String
        var seed: Int
        var method: Simplex.Method
        var testDescription: String { "\(kind) \(seed), \(method)" }
    }

    /// Item 77 (i) 4: ten searches of six small mixed models end in a numerical failure with the
    /// default cuts, and end on the optimum without them. Every one of the ten says "a node LP
    /// solution is integral within the integrality tolerance, but its integral point violates the
    /// problem as given and no integer column is left to branch on": it is the finding of §13.17
    /// item 48, left for the sweep at the owner's word (2026-12-18), on models of its own. The
    /// reference is the list of every integer assignment with its LP solved.
    @Test(arguments: [
        Small(kind: "mixed", seed: 22, method: .dual), Small(kind: "mixed", seed: 22, method: .primal),
        Small(kind: "mixed", seed: 23, method: .dual), Small(kind: "mixed", seed: 23, method: .primal),
        Small(kind: "mixed", seed: 45, method: .dual), Small(kind: "mixed", seed: 45, method: .primal),
        Small(kind: "mixed", seed: 51, method: .dual), Small(kind: "mixed", seed: 51, method: .primal),
        Small(kind: "fixedCharge", seed: 35, method: .dual), Small(kind: "fixedCharge", seed: 47, method: .dual),
    ])
    func aSmallMixedModelIsSolvedWithTheDefaultCuts(_ small: Small) async throws {
        let lp = M.model(small.kind, small.seed)
        let listed = try #require(try await M.listed(lp))
        let analysis = try await BranchAndBound(engine: Simplex(small.method), cuts: .default, deterministic: true)
            .solve(lp, context: SolveContext())
        let value = analysis.objectiveValue ?? .nan
        #expect(
            analysis.status == .optimal && abs(value - listed) <= 1.01e-4 * Swift.max(1, abs(listed)),
            "the optimum is \(listed): \(analysis.status) with \(value)")
    }
}
