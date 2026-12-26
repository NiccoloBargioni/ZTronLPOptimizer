// MARK: - Confirmations

/// What the review of group SPX-01 found to hold in the search, each green on the tree after
/// step 7. The literals are those of the sources before the group (`group/tree-base`, the
/// same models and searches run there).
@Suite(.serialized) struct ReviewSPX01GroupSearchConfirmationTests {
    typealias M = ReviewSPX01GroupSearchModel

    static func digest(_ lines: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in lines.joined(separator: "\n").utf8 { h = (h ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return h
    }

    /// The ten searches of the 2,640 that do not end optimal, before the group and after it:
    /// a numerical failure with the default cuts (the cuts' own open findings).
    static let knownFailures: Set<String> = [
        "mixed 22 dual cuts", "mixed 22 primal cuts", "mixed 23 dual cuts", "mixed 23 primal cuts", "mixed 45 dual cuts",
        "mixed 45 primal cuts", "mixed 51 dual cuts", "mixed 51 primal cuts", "fixedCharge 35 dual cuts", "fixedCharge 47 dual cuts",
    ]

    /// Before against after, the whole of it: 660 seeded small models (360 pure integer, 120
    /// mixed, 180 with big-M rows, rows over 8 decades or near-parallel rows), each searched
    /// four times, deterministic: dual and primal node engine, cuts off and on. The digest of
    /// status, the bits of the objective and the number of nodes of the 2,640 searches is the
    /// one of the sources before the group: no status, no objective and no node count moved.
    /// The LP iterations are 125,047 where they were 125,045: two searches with the dual
    /// engine take one iteration more.
    @Test func theSearchesOfTheSmallModelsAreThoseBeforeTheGroup() async throws {
        var lines: [String] = []
        var nodes = 0, iterations = 0
        var notOptimal: Set<String> = []
        for (kind, seed) in M.all {
            let lp = M.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                for cuts in [false, true] {
                    let r = try await M.search(lp, method, cuts: cuts)
                    let key = "\(kind) \(seed) \(method) \(cuts ? "cuts" : "nocuts")"
                    lines.append("\(key) \(r.status) o\(r.objective.map { String($0.bitPattern, radix: 16) } ?? "-") n\(r.nodes)")
                    nodes += r.nodes
                    iterations += r.iterations
                    if r.status != "optimal" { notOptimal.insert(key) }
                }
            }
        }
        let record: Comment =
            "\(lines.count) searches, \(nodes) nodes, \(iterations) LP iterations, digest 0x\(String(Self.digest(lines), radix: 16)); not optimal: \(notOptimal.sorted())"
        print("REVIEW SPX-01 group, searches: \(record)")
        #expect(lines.count == 2_640 && nodes == 15_826, record)
        #expect(Self.digest(lines) == 0x2865_cb53_4d52_75e4, record)
        #expect(notOptimal == Self.knownFailures, record)
        #expect(iterations == 125_047, record)
    }

    /// The answers are right, not only unchanged: on the first 20 seeds of each kind (180
    /// models, 720 searches) every search that ends optimal ends on the optimum found by
    /// listing the integer points (for a mixed model, by solving the LP of every integer
    /// assignment), within the gap of the search (1e-4 relative), and no model is answered
    /// infeasible. Over all 660 models the count was 2,630 of 2,640 (`report.md`).
    @Test func theSearchesOfTheSmallModelsEndOnTheListedOptimum() async throws {
        var searches = 0, optimal = 0
        var wrong: [String] = []
        for (name, _) in M.kinds {
            for seed in 0..<20 {
                let lp = M.model(name, seed)
                let listed = try await M.listed(lp)
                for method in [Simplex.Method.dual, .primal] {
                    for cuts in [false, true] {
                        let r = try await M.search(lp, method, cuts: cuts)
                        let key = "\(name) \(seed) \(method) \(cuts ? "cuts" : "nocuts")"
                        searches += 1
                        guard r.status == "optimal", let value = r.objective else {
                            if !Self.knownFailures.contains(key) { wrong.append("\(key): \(r.status)") }
                            continue
                        }
                        optimal += 1
                        guard let listed else {
                            wrong.append("\(key): optimal \(value), no point listed")
                            continue
                        }
                        if abs(value - listed) > 1.01e-4 * Swift.max(1, abs(listed)) { wrong.append("\(key): \(value), listed \(listed)") }
                    }
                }
            }
        }
        let record: Comment = "\(searches) searches, \(optimal) optimal; wrong: \(wrong.prefix(6))"
        print("REVIEW SPX-01 group, searches against the listed optimum: \(record)")
        #expect(wrong.isEmpty, record)
        #expect(searches == 720 && optimal >= 715, record)
    }

    /// No node of these searches is cut off wrongly, and no node's answer is off its LP. The
    /// node engine is `Simplex` with every call forwarded; after each node the audit solves
    /// the node's LP by itself (the primal method, no cutoff, a new engine) when the node was
    /// ended by its cutoff, and measures an optimal point on the node's LP. 660 models, dual
    /// and primal node engine, no cuts: 1,058 nodes ended by the cutoff, none with an LP
    /// optimum below the cutoff by more than 1e-6 relative; 9,977 optimal node answers, none
    /// that misses a row or a bound by more than 1e-6 of the row's largest term. The same
    /// counts on the sources before the group.
    @Test func noNodeOfTheSmallModelsIsCutOffBelowItsCutoff() async throws {
        var cutoffs = 0, falseCutoffs = 0, optimal = 0, beyond = 0, nodes = 0
        var notes: [String] = []
        for (kind, seed) in M.all {
            let lp = M.model(kind, seed)
            for method in [Simplex.Method.dual, .primal] {
                let audit = ReviewSPX01GroupAudit()
                _ = try await BranchAndBound(
                    engine: ReviewSPX01GroupAuditedSimplex(inner: Simplex(method), audit: audit), deterministic: true
                ).solve(lp, context: SolveContext())
                cutoffs += audit.cutoffs
                falseCutoffs += audit.falseCutoffs
                optimal += audit.optimal
                beyond += audit.beyond
                nodes += audit.nodes
                notes += audit.notes.prefix(2).map { "\(kind) \(seed) \(method): \($0)" }
            }
        }
        let record: Comment =
            "\(nodes) node LPs: \(cutoffs) ended by the cutoff, \(falseCutoffs) of them wrongly; \(optimal) optimal, \(beyond) beyond 1e-6; \(notes.prefix(4))"
        print("REVIEW SPX-01 group, audited searches: \(record)")
        #expect(falseCutoffs == 0 && beyond == 0, record)
        #expect(cutoffs == 1_058 && optimal == 9_977 && nodes == 12_113, record)
    }

    /// Looking for a node cut off wrongly without planting one: larger mixed models with the
    /// defects that make an LP ill-conditioned (rows and columns over 8 decades with rows
    /// parallel to 1e-4 … 1e-9, parallel rows alone, big-M rows of 1e4 to 1e6, pairs of rows
    /// 1e-7 apart), 14 to 25 rows, a limit of 250 nodes, each node audited as above. Here the
    /// first six seeds of four kinds, dual and primal node engine (48 searches): status, the
    /// bits of the objective, nodes and LP iterations of every search are those of the sources
    /// before the group, and so are the audit's counts. Among them are the nodes the audit
    /// calls cut off wrongly (an LP optimum below the cutoff by more than 1e-6 when the node's
    /// LP is solved by itself): they are as many before the group, and every search that has
    /// one ends `.feasible(stoppedBy: .searchExhausted)` or in a numerical failure, never
    /// `.optimal` (`report.md`: 33 of 14,624 cutoffs over all 840 searches, before and after).
    @Test func theLargerIllConditionedSearchesAreThoseBeforeTheGroup() async throws {
        var lines: [String] = []
        var cutoffs = 0, falseCutoffs = 0, nodes = 0, falseInfeasible = 0
        var optimalWithAFalseCutoff: [String] = []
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
                    if audit.falseCutoffs > 0, a.status == .optimal { optimalWithAFalseCutoff.append("\(kind) \(seed) \(method)") }
                }
            }
        }
        let record: Comment =
            "\(lines.count) searches, \(nodes) node LPs, \(cutoffs) ended by the cutoff, \(falseCutoffs) of them wrongly by the audit, \(falseInfeasible) nodes wrongly infeasible, digest 0x\(String(Self.digest(lines), radix: 16)); optimal with a node cut off wrongly: \(optimalWithAFalseCutoff)"
        print("REVIEW SPX-01 group, larger ill-conditioned searches: \(record)")
        #expect(Self.digest(lines) == 0x66cb_0855_87d2_9cf2, record)
        #expect(cutoffs == 402 && falseCutoffs == 2 && nodes == 2_679 && falseInfeasible == 0, record)
        #expect(optimalWithAFalseCutoff.isEmpty, record)
    }
}
