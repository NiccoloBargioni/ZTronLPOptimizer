// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103), on the answers that the choice was about: those of the family of
// `ReviewMPR03GroupTests` that `PlainJudgeFindingTests` and `BeyondTheLimitTests` have. Asked
// for a status of its own (`SolveContext.beyondTheCheck == .statusOfItsOwn`), the search, the LP
// solve, the facade, a portfolio and a conditioned solve answer
// `.feasible(stoppedBy: .pointBeyondTheCheck)` where they answer ".optimal" by default, and
// nothing else of the answer differs. The default is what `BeyondTheLimitTests` has, and stays.
//
// With the switch the sentence of the bare finding holds (`PlainJudgeFindingTests`, red by
// default on purpose): no ".optimal" comes with a point that the checker's rule refuses.

import Foundation
import Testing
@testable import ZTronLPBranchAndBound
@testable import ZTronLPCore
import ZTronLPCPSAT
import ZTronLPInteriorPoint
import ZTronLPOptimizer
@testable import ZTronLPSimplex
import ZTronLPTestSupport

@Suite struct BeyondTheCheckSwitchFacadeTests {
    typealias Support = ReviewMPR03Group
    typealias Judge = PlainJudgeFindingTests
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    static func asked(_ name: BeyondTheCheck) -> SolveContext {
        var context = Support.context()
        context.beyondTheCheck = name
        return context
    }

    /// The search of `BeyondTheLimitTests`: one thread, exact gap, deterministic.
    static func search(_ reduced: Bool) -> BranchAndBound<Simplex> {
        BranchAndBound(
            engine: Simplex(.dual), presolve: reduced ? .reduce : .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9),
            deterministic: true)
    }

    /// The statuses a listener heard as `.finished`, in order, once the solve has returned.
    static func finished(_ stream: AsyncStream<SolverEvent>) async -> [SolveStatus] {
        var heard: [SolveStatus] = []
        for await event in stream {
            if case .finished(let status, _) = event { heard.append(status) }
        }
        return heard
    }

    /// What two answers of a search differ in beside their status and their time.
    static func differences(
        _ a: BranchAndBoundAnalysis<SimplexAnalysis>, _ b: BranchAndBoundAnalysis<SimplexAnalysis>
    ) -> [String] {
        var found: [String] = []
        if a.primal != b.primal { found.append("point") }
        if a.objectiveValue != b.objectiveValue { found.append("objective") }
        if a.bound != b.bound { found.append("bound") }
        if a.gap != b.gap { found.append("gap") }
        if a.warnings != b.warnings { found.append("warnings") }
        if a.violation != b.violation { found.append("violation") }
        if a.defenses != b.defenses { found.append("defenses") }
        if a.nodesProcessed != b.nodesProcessed || a.nodesOpen != b.nodesOpen { found.append("nodes") }
        if a.lpIterations != b.lpIterations { found.append("iterations") }
        if a.incumbents != b.incumbents || a.finalChecks != b.finalChecks { found.append("incumbents") }
        if a.root.status != b.root.status { found.append("the root's status") }
        if a.root.primal != b.root.primal || a.root.objectiveValue != b.root.objectiveValue { found.append("the root's point") }
        if a.root.warnings != b.root.warnings { found.append("the root's warnings") }
        return found
    }

    /// The six searches of the bare finding. By default each is ".optimal" at a point that the
    /// checker refuses and says so (`BeyondTheLimitTests`). Asked for a status of its own each
    /// has it, with the same point, value, bound, gap, warnings and work; the record of the root
    /// LP is the same too, and keeps its own status: the LP solve inside was not renamed, so the
    /// search read it as it does by default. The sentence of the finding holds.
    @Test(
        arguments: [
            (2_260, false), (4_804, false), (112_720, false), (2_260, true), (4_804, true), (122_116, true),
        ] as [(UInt64, Bool)])
    func aSearchBeyondTheCheckHasAStatusOfItsOwn(_ seed: UInt64, _ reduced: Bool) async throws {
        let model = Support.model(seed)
        let usual = try await Self.search(reduced).solve(model.lp, context: Support.context())
        let asked = try await Self.search(reduced).solve(model.lp, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(Self.differences(usual, asked).isEmpty, "\(Self.differences(usual, asked))")
        let miss = asked.primal.map { Judge.miss($0, model) } ?? .nan
        #expect(asked.status != .optimal || miss <= 1, "\(asked.status): \(miss)")
        #expect(miss > 1, "\(miss)")
        #expect(
            asked.warnings.contains { $0.contains("passes by the rule for incumbents alone") }, "\(asked.warnings)")
        #expect(asked.objectiveValue != nil && asked.bound != nil && asked.gap != nil)
    }

    /// The LP solve on the relaxations of the same models: ".optimal" beyond the limit by
    /// default, with the warning of `Simplex.withinTheCheck`; the status of its own when asked,
    /// and the same answer in everything else.
    @Test(arguments: [2_260, 4_804, 112_720] as [UInt64])
    func anLPSolveBeyondTheCheckHasAStatusOfItsOwn(_ seed: UInt64) async throws {
        let lp = Support.model(seed).relaxed.lp
        let usual = try await Simplex(.dual).solve(lp, context: Support.context())
        let asked = try await Simplex(.dual).solve(lp, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(asked.primal == usual.primal && asked.objectiveValue == usual.objectiveValue && asked.bound == usual.bound)
        #expect(asked.dual == usual.dual && asked.reducedCosts == usual.reducedCosts && asked.basis == usual.basis)
        #expect(asked.warnings == usual.warnings && asked.iterations == usual.iterations, "\(asked.warnings)")
        #expect(Simplex.missByTheCheck(asked.primal ?? [], on: lp) > 1)
        #expect(
            asked.warnings.contains { $0.hasPrefix("the optimal point misses a bound or a row by") }, "\(asked.warnings)")
    }

    /// The facade on model 97348, 108.27 times the limit: ".optimal" by default, the status of
    /// its own when asked, at the same point and value. The facade hands the name to the search
    /// that it chooses, which is the solve the listener hears.
    @Test func theFacadeBeyondTheCheckHasAStatusOfItsOwn() async throws {
        let model = Support.model(97_348)
        let usual = try await Automatic().solve(model.lp, context: Support.context())
        var context = Self.asked(.statusOfItsOwn)
        let stream = context.makeEventStream()
        let asked = try await Automatic().solve(model.lp, context: context)
        let heard = await Self.finished(stream)
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(heard == [Self.own], "\(heard)")
        #expect(asked.primal == usual.primal && asked.objectiveValue == usual.objectiveValue && asked.bound == usual.bound)
        #expect(asked.warnings == usual.warnings, "\(asked.warnings)")
        let miss = asked.primal.map { Judge.miss($0, model) } ?? .nan
        #expect(asked.status != .optimal || miss <= 1, "\(asked.status): \(miss)")
        #expect(miss > 1, "\(miss)")
    }

    /// Asked for the default by its name, a solve answers what it answers when it is asked
    /// nothing: ".optimal", with its warning.
    @Test func theDefaultByNameIsTheDefault() async throws {
        let model = Support.model(2_260)
        let search = try await Self.search(false).solve(model.lp, context: Self.asked(.optimalWithWarning))
        let usual = try await Self.search(false).solve(model.lp, context: Support.context())
        #expect(search.status == .optimal && Self.differences(usual, search).isEmpty, "\(search.status)")
        #expect(search.warnings.contains { $0.contains("passes by the rule for incumbents alone") })
        let lp = try await Simplex(.dual).solve(model.relaxed.lp, context: Self.asked(.optimalWithWarning))
        #expect(lp.status == .optimal, "\(lp.status)")
        #expect(lp.warnings.contains { $0.hasPrefix("the optimal point misses a bound or a row by") })
        let facade = try await Automatic().solve(Support.model(97_348).lp, context: Self.asked(.optimalWithWarning))
        #expect(facade.status == .optimal, "\(facade.status)")
    }

    /// The one answer of the 89 that is not ".optimal" by default (model 26452,
    /// `BeyondTheLimitTests`): ".feasible", because the search ended without a proof. Its point is
    /// beyond the limit too, and it keeps the reason it has: the status of its own is the name of
    /// an optimum, and this is none.
    @Test func anAnswerThatIsNotCalledOptimalKeepsItsReason() async throws {
        let model = Support.model(26_452)
        let usual = try await Self.search(false).solve(model.lp, context: Support.context())
        let asked = try await Self.search(false).solve(model.lp, context: Self.asked(.statusOfItsOwn))
        #expect(usual.status == .feasible(stoppedBy: .searchExhausted), "\(usual.status)")
        #expect(asked.status == usual.status && Self.differences(usual, asked).isEmpty, "\(asked.status)")
        #expect(Judge.miss(asked.primal ?? [], model) > 1)
    }

    /// The first 300 models of the family and ten of the 89 whose answers are beyond the limit,
    /// by the default search: the answer that is asked for a status of its own has it exactly
    /// where the default's is ".optimal" at a point that the checker's rule refuses, and is the
    /// default's answer in everything else. No ".optimal" that is left is refused by the rule.
    @Test func onlyTheWordDiffersAndOnlyBeyondTheCheck() async throws {
        let known: [UInt64] = [2_260, 4_804, 26_452, 42_820, 64_024, 65_188, 97_348, 100_504, 112_720, 122_116]
        var optimal = 0, renamed = 0
        for seed in (0..<300).map({ UInt64($0) }) + known {
            let model = Support.model(seed)
            let usual = try await Self.search(false).solve(model.lp, context: Support.context())
            let asked = try await Self.search(false).solve(model.lp, context: Self.asked(.statusOfItsOwn))
            let beyond = usual.status == .optimal && Judge.miss(usual.primal ?? [], model) > 1
            #expect(asked.status == (beyond ? Self.own : usual.status), "\(seed): \(usual.status), asked \(asked.status)")
            #expect(Self.differences(usual, asked).isEmpty, "\(seed): \(Self.differences(usual, asked))")
            if beyond { renamed += 1 }
            if asked.status == .optimal {
                optimal += 1
                #expect(Judge.miss(asked.primal ?? [], model) <= 1, "\(seed)")
            }
        }
        // As measured on 2026-12-24: nine of the ten known models are renamed (26452 is not called
        // optimal) and none of the first 300; 243 answers are still ".optimal" when asked.
        #expect(optimal == 243 && renamed == 9, "\(optimal) optimal when asked, \(renamed) renamed")
    }

    /// A portfolio is asked as one solve. Its member runs by the default, so the member's
    /// optimum is the conclusion it was and its own record keeps the word; the portfolio's
    /// answer has the status of its own, and that is what the listener hears.
    @Test func aPortfolioNamesItsWinnersAnswer() async throws {
        let model = Support.model(2_260)
        let usual = try await Portfolio([Self.search(false)]).solve(model.lp, context: Support.context())
        var context = Self.asked(.statusOfItsOwn)
        let stream = context.makeEventStream()
        let asked = try await Portfolio([Self.search(false)]).solve(model.lp, context: context)
        let heard = await Self.finished(stream)
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(heard == [Self.own], "\(heard)")
        #expect(asked.base.status == .optimal && asked.winner == usual.winner && asked.others.isEmpty)
        #expect(asked.primal == usual.primal && asked.objectiveValue == usual.objectiveValue && asked.bound == usual.bound)
        #expect(asked.warnings == usual.warnings && asked.defenses == usual.defenses, "\(asked.warnings)")
        #expect(Judge.miss(asked.primal ?? [], model) > 1)
    }

    /// A conditioned solve hands the name to the strategy it wraps: the answer and its inner
    /// record have the status of its own, and the listener hears it.
    @Test func aConditionedSolveNamesItsAnswer() async throws {
        let lp = Support.model(2_260).relaxed.lp
        let usual = try await Conditioned(Simplex(.dual)).solve(lp, context: Support.context())
        var context = Self.asked(.statusOfItsOwn)
        let stream = context.makeEventStream()
        let asked = try await Conditioned(Simplex(.dual)).solve(lp, context: context)
        let heard = await Self.finished(stream)
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        #expect(asked.base.status == Self.own && heard == [Self.own], "\(heard)")
        #expect(asked.primal == usual.primal && asked.objectiveValue == usual.objectiveValue)
    }

    /// The listener of a search and of an LP solve hears the status that is returned, once.
    @Test func theListenerHearsTheReturnedStatus() async throws {
        let model = Support.model(2_260)
        var first = Self.asked(.statusOfItsOwn)
        let searchStream = first.makeEventStream()
        let search = try await Self.search(false).solve(model.lp, context: first)
        let heardOfTheSearch = await Self.finished(searchStream)
        #expect(search.status == Self.own && heardOfTheSearch == [Self.own], "\(search.status) \(heardOfTheSearch)")
        var second = Self.asked(.statusOfItsOwn)
        let lpStream = second.makeEventStream()
        let lp = try await Simplex(.dual).solve(model.relaxed.lp, context: second)
        let heardOfTheLP = await Self.finished(lpStream)
        #expect(lp.status == Self.own && heardOfTheLP == [Self.own], "\(lp.status) \(heardOfTheLP)")
    }

    /// The interior point on the relaxations of the three models: asked for a status of its own
    /// it has it exactly where its default answer is ".optimal" at a point that the simplex's
    /// measure refuses, which is on all three, and no ".optimal" that is left is refused.
    @Test(arguments: [2_260, 4_804, 112_720] as [UInt64])
    func theInteriorPointIsNamedByTheSameMeasure(_ seed: UInt64) async throws {
        let lp = Support.model(seed).relaxed.lp
        let usual = try await InteriorPoint().solve(lp, context: Support.context())
        let asked = try await InteriorPoint().solve(lp, context: Self.asked(.statusOfItsOwn))
        let beyond = usual.status == .optimal && Simplex.missByTheCheck(usual.primal ?? [], on: lp) > 1
        // The premise, as measured on 2026-12-24: ".optimal" at 31.0, 28.4 and 63.7 times the limit.
        #expect(beyond, "\(usual.status) at \(Simplex.missByTheCheck(usual.primal ?? [], on: lp)) times the limit")
        print("BEYONDTHECHECK interior point, model \(seed): \(usual.status) at "
            + "\(Simplex.missByTheCheck(usual.primal ?? [], on: lp)) times the limit; asked \(asked.status)")
        #expect(asked.status == (beyond ? Self.own : usual.status), "\(usual.status), asked \(asked.status)")
        #expect(asked.status != .optimal || Simplex.missByTheCheck(asked.primal ?? [], on: lp) <= 1)
    }

    /// What runs inside a search is asked for the default (`SolveContext.takingTheName()`). A
    /// search with the interior point as its engine solves its root by the interior point's own
    /// `solve`, the entry that names an answer, and its record of the root is that run's while
    /// that run is ".optimal"; of a run that ended otherwise the search takes the dual simplex's
    /// record and says so in a warning (`InteriorPoint.rootAnalysis`). On the relaxations of the
    /// three models that run ends ".optimal" at a point 31.0, 28.4 and 63.7 times the limit out
    /// (measured on 2026-12-24), so a name that reached it would show in that warning; the status
    /// of the root's record alone would not, it is ".optimal" either way. Asked for a status of
    /// its own, the search's record of its root is the interior point's, as by default, and the
    /// search's own answer has the status of its own exactly where the default's is an optimum
    /// that the final check's measure refuses, which is on all three. (Two runs of the interior
    /// point are not compared value for value: the factorizations are Accelerate's.)
    @Test(arguments: [2_260, 4_804, 112_720] as [UInt64])
    func theRootOfASearchIsARunInsideAndKeepsItsWord(_ seed: UInt64) async throws {
        let lp = Support.model(seed).relaxed.lp
        let search = BranchAndBound(
            engine: InteriorPoint(), presolve: .boundsOnly, gap: Gap(relative: 1e-9, absolute: 1e-9), deterministic: true)
        let usual = try await search.solve(lp, context: Support.context())
        let asked = try await search.solve(lp, context: Self.asked(.statusOfItsOwn))
        let rootMiss = usual.root.primal.map { Simplex.missByTheCheck($0, on: lp) } ?? 0
        let miss = usual.primal.map { Simplex.missByTheCheck($0, on: lp) } ?? 0
        print("BEYONDTHECHECK root of a search, model \(seed): root \(usual.root.status) at \(rootMiss) times the limit, "
            + "search \(usual.status) at \(miss); asked: root \(asked.root.status), search \(asked.status)")
        // The premise: the run inside is an optimum beyond the limit, which a name would rename.
        #expect(usual.root.status == .optimal && rootMiss > 1, "\(usual.root.status) at \(rootMiss) times the limit")
        #expect(asked.root.status == usual.root.status, "the root, asked: \(asked.root.status)")
        // The record of the root is the interior point's own, by either name: a run inside that
        // came back under another word is set aside for the dual simplex's record, which says so.
        for root in [usual.root, asked.root] {
            #expect(!root.warnings.contains { $0.contains("the root was solved by the dual simplex") }, "\(root.warnings)")
        }
        #expect(usual.status == .optimal && asked.status == Self.own, "\(usual.status), asked \(asked.status)")
        let beyond = usual.status == .optimal && (usual.primal.map { FinalCheck.isBeyondTheCheck($0, on: lp) } ?? false)
        #expect(asked.status == (beyond ? Self.own : usual.status), "\(usual.status), asked \(asked.status)")
        #expect(asked.status != .optimal || !(asked.primal.map { FinalCheck.isBeyondTheCheck($0, on: lp) } ?? true))
    }

    /// x + y <= 5 - 4e-9 over whole x, y in [0, 5], with -x - y to be minimised: the model of
    /// §13.17 item 62, a side that the package reads as 5 (`CPSAT.withWholeSides`), which the
    /// facade hands to its members in place of the side as given.
    static let nearlyWhole = CompiledLP(
        a: SparseCSC.fromTriplets(rows: 1, cols: 2, [(row: 0, col: 0, value: 1.0), (row: 0, col: 1, value: 1.0)]),
        c: [-1, -1], xl: [0, 0], xu: [5, 5], rl: [-.infinity], ru: [5 - 4e-9], integerColumns: [0, 1])

    /// The facade names on the model that its caller has, with one thread (the search alone,
    /// on the model with whole sides) and with a thread for each member of its portfolio. The
    /// optimum, x + y = 5, misses the side as given by 4e-9, a thousandth of what the checker
    /// allows there: it is ".optimal" either way, on both paths, and the listener hears that. A
    /// side that was moved to a whole number is no reason for a status of its own.
    ///
    /// No answer tells the two models apart here, and none can as long as a side is read as the
    /// package proves it is (`verification/lean/SideReading.lean`,
    /// `what_is_read_passes_the_final_check`: a whole point within a side as read passes the
    /// final check on the side as given). That the search is handed the model as given for the
    /// name is shown on the search itself
    /// (`BeyondTheCheckSwitchSearchTests.theNameIsMeasuredOnTheModelTheSearchStandsFor`) and, for
    /// the one line of the facade, by reading it (`theOneThreadPathHandsTheModelAsGivenOn`).
    @Test(arguments: [1, 2])
    func theFacadeNamesOnTheModelAsGiven(threads: Int) async throws {
        let given = Self.nearlyWhole
        let whole = try #require(CPSAT.withWholeSides(given))
        #expect(whole.ru == [5] && whole.xl == given.xl && whole.xu == given.xu)
        try #require(Automatic.choice(for: given) == .integerPortfolio)
        var plain = SolveContext()
        plain.threads = threads
        plain.timeLimit = 60
        let usual = try await Automatic().solve(given, context: plain)
        var context = plain
        context.beyondTheCheck = .statusOfItsOwn
        let stream = context.makeEventStream()
        let asked = try await Automatic().solve(given, context: context)
        let heard = await Self.finished(stream)
        #expect(usual.status == .optimal && asked.status == .optimal, "\(usual.status), asked \(asked.status)")
        #expect(heard == [.optimal], "\(heard)")
        #expect(usual.objectiveValue == -5 && asked.objectiveValue == -5, "\(String(describing: asked.objectiveValue))")
        let point = try #require(asked.primal)
        #expect(!FinalCheck.isBeyondTheCheck(point, on: given) && !FinalCheck.isBeyondTheCheck(point, on: whole))
        #expect(Simplex.missByTheCheck(point, on: given) > 0 && Simplex.missByTheCheck(point, on: given) < 0.001)
    }

    /// With one thread the facade runs its search alone on the model with whole sides, and
    /// hands it the model as given for the name. No behaviour reaches that line (see
    /// `theFacadeNamesOnTheModelAsGiven`), so the test reads it.
    @Test func theOneThreadPathHandsTheModelAsGivenOn() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let text = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPOptimizer/Automatic.swift"), encoding: .utf8)
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(flat.contains("strategy.solve( whole ?? problem, standingFor: given, context: Self.announcing("))
        #expect(flat.contains("portfolio.solve(whole ?? problem, standingFor: given, context: context)"))
    }

    /// The integer portfolio of the facade, on healthy input: 12 seeded knapsack models in whole
    /// numbers with two threads, so that branch and bound and CP-SAT race. Either way the answer
    /// is ".optimal" at the same value, and the listener hears ".optimal".
    @Test func theIntegerPortfolioOfTheFacadeAnswersTheSameEitherWay() async throws {
        for seed in 0..<12 {
            let lp = InstanceGenerator.randomMILP(rows: 4 + seed % 3, columns: 9 + seed % 4, seed: UInt64(7_700 + seed))
            try #require(Automatic.choice(for: lp) == .integerPortfolio)
            var plain = SolveContext()
            plain.threads = 2
            plain.timeLimit = 60
            let usual = try await Automatic().solve(lp, context: plain)
            var context = plain
            context.beyondTheCheck = .statusOfItsOwn
            let stream = context.makeEventStream()
            let asked = try await Automatic().solve(lp, context: context)
            let heard = await Self.finished(stream)
            #expect(usual.status == .optimal && asked.status == .optimal, "\(seed): \(usual.status), asked \(asked.status)")
            #expect(heard == [.optimal], "\(seed): \(heard)")
            let apart = abs((usual.objectiveValue ?? .nan) - (asked.objectiveValue ?? .nan))
            #expect(apart <= 1e-9, "\(seed): \(apart)")
        }
    }
}
