import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// What the engine's `.unbounded` answers are worth to `CompiledLP.rayCheck` (§4.1), the
// engine's own check of them, `SimplexEngine.unboundedIsVerified` (STB-01.3), what a run does
// with a claim that fails it (STB-01.4), and what the caller of `Simplex.solve` receives
// (STB-01.5).
//
// A finding is a test that fails on the rule as §4.1 writes it: its assertion is in a function
// of its own, which a repair of the rule leaves as it is, and the test runs it under
// `withKnownIssue`, which fails in turn once it passes. The run without it is in
// `verification/implementation/handoff/redgreen-stb01/`.
//
// The exact mathematics is in `verification/lean/RayCheck.lean` (the engine's check in
// sections H and I, the retry in K and L, presolve and the family of unbounded models in M);
// a test names the theorems it rests on.

@Suite struct UnboundedClaimTests {
    /// `min −c·x` with `y = k·x` (or `y ≥ k·x`) and x, y ≥ 0: unbounded along (1, k), where the
    /// objective falls by c for each unit of x. Scaled to a largest entry of 1 the fall is c/k.
    static func tied(cost c: Double, ratio k: Double, equality: Bool = true) -> CompiledLP {
        denseLP(c: [-c, 0], rows: [[-k, 1]], rl: [0], ru: [equality ? 0 : .infinity])
    }

    /// Unbounded models whose fall is at least a hundred dual tolerances for each unit of x,
    /// and below one tolerance for each unit of y, each with its exact ray (1, k).
    static let thinFalls: [(name: String, lp: CompiledLP, ray: [Double])] = [
        ("cost 1e-5, ratio 1e3", tied(cost: 1e-5, ratio: 1e3), [1, 1e3]),
        ("cost 1e-5, ratio 1e3, as an inequality", tied(cost: 1e-5, ratio: 1e3, equality: false), [1, 1e3]),
        ("cost 1e-3, ratio 1e5", tied(cost: 1e-3, ratio: 1e5), [1, 1e5]),
        ("cost 0.05, ratio 1e6", tied(cost: 0.05, ratio: 1e6), [1, 1e6]),
    ]

    /// Whether `ray` is a ray of `lp` with no tolerance: no column crosses a bound it has, no
    /// row leaves a side it has by more than the rounding of its own sum, and the objective
    /// falls, by however little. A ray of another length or with an entry that is not finite
    /// is none, and a bound other than the missing one counts as present, as in `rayCheck`.
    static func isATrueRay(_ lp: CompiledLP, _ ray: [Double]) -> Bool {
        guard ray.count == lp.n, ray.allSatisfy(\.isFinite) else { return false }
        var terms = [Double](repeating: 0, count: lp.m)
        var slope = 0.0
        for j in 0..<lp.n {
            if lp.xl[j] != -.infinity && ray[j] < 0 { return false }
            if lp.xu[j] != .infinity && ray[j] > 0 { return false }
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                terms[Int(lp.a.rowIndex[p])] += abs(lp.a.values[p] * ray[j])
            }
            slope += lp.c[j] * ray[j]
        }
        let activity = lp.a.multiply(ray)
        for i in 0..<lp.m {
            let rounding = 1e-12 * terms[i]
            // Negated, so that a sum that is not a number is on neither side.
            if lp.rl[i] != -.infinity && !(activity[i] >= -rounding) { return false }
            if lp.ru[i] != .infinity && !(activity[i] <= rounding) { return false }
        }
        return slope < 0
    }

    static func theRayHolds(_ lp: CompiledLP, _ ray: [Double], _ label: String) {
        #expect(lp.rayCheck(ray) == nil, "\(label): ray \(ray)")
    }

    /// The same family where the fall for each unit of the largest entry is 0.1: the engine's
    /// ray holds.
    @Test(arguments: bothMethods)
    func theRayOfAnOrdinaryModelHolds(_ method: Simplex.Method) async throws {
        let lp = Self.tied(cost: 1, ratio: 10)
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .unbounded)
            let ray = try #require(analysis.primalRay)
            #expect(Self.isATrueRay(lp, ray), "ray \(ray)")
            Self.theRayHolds(lp, ray, "presolve \(presolve)")
        }
    }

    /// The two answers §4.1 allows for a model that is unbounded: the claim, or the failure
    /// that withdraws a claim whose ray could not be verified. Any other is a wrong answer.
    static func isTheClaimOrItsWithdrawal(_ status: SolveStatus) -> Bool {
        status == .unbounded || status == .numericalFailure("an unbounded ray could not be verified")
    }

    static func theAnswerIsUnboundedWithARayThatHolds(_ analysis: SimplexAnalysis, _ lp: CompiledLP, _ label: String) {
        #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
        guard let ray = analysis.primalRay else {
            Issue.record("\(label): no ray")
            return
        }
        #expect(isATrueRay(lp, ray), "\(label): ray \(ray)")
        theRayHolds(lp, ray, label)
    }

    /// Finding F1 of STB-01 at the public answer (`c3_incomplete` in
    /// `verification/lean/RayCheck.lean`). The models are unbounded by construction: (0, 0) is
    /// feasible and (1, k) is an exact ray. The objective test of §4.1 refuses that ray,
    /// because the fall is measured for each unit of the ray's largest entry and compared
    /// with a limit that is never below τ.
    ///
    /// Until STB-01.4 the engine answered `.unbounded` with a true ray that the rule refused
    /// (`handoff/redgreen-stb01/red-run-engine.txt`). Since STB-01.4 the engine acts on the
    /// check: the claim is withdrawn, and all 16 answers (four models, both methods, presolve
    /// on and off) are `numericalFailure("an unbounded ray could not be verified")`
    /// (`handoff/redgreen-stb01/stb01.4-red-run-f1.txt`).
    @Test(arguments: bothMethods)
    func findingF1TheEnginesTrueRaysAreRefused(_ method: Simplex.Method) async throws {
        for (name, lp, exact) in Self.thinFalls {
            #expect(Self.isFeasible(lp, [0, 0]), "\(name)")
            #expect(Self.isATrueRay(lp, exact), "\(name)")
            for presolve in [true, false] {
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(Self.isTheClaimOrItsWithdrawal(analysis.status), "\(name): \(analysis.status)")
                withKnownIssue("STB-01 finding F1 (c3_incomplete): §4.1 refuses a true ray of the engine, and the claim is withdrawn") {
                    Self.theAnswerIsUnboundedWithARayThatHolds(analysis, lp, "\(name), presolve \(presolve)")
                }
            }
        }
    }

    // MARK: - The engine's check (STB-01.3)

    /// A feasible model with a known optimum made unbounded: one more column, `z ≥ 0` with a
    /// cost of −1 in the minimization form, that enters only the rows bounded on one side and
    /// pushes away from that side. From the model's optimal point every `z ≥ 0` is feasible,
    /// so the last unit vector is an exact ray whatever the model
    /// (`unbounded_of_appended_column`). The construction is the test support's, so that the
    /// other callers of the engine are tested on the same models (STB-01.5).
    static func unbounded(from instance: ConstructedInstance) -> (lp: CompiledLP, point: [Double]) {
        InstanceGenerator.unbounded(from: instance)
    }

    /// The 20 generated unbounded models of STB-01.3 to 01.5: the oracle-1 mix of the
    /// generator (two degenerate, two with free columns, two with range rows, two
    /// maximizations), up to 30 rows and 61 columns, each with a feasible point.
    static let family: [(lp: CompiledLP, point: [Double])] =
        InstanceGenerator.unboundedSuite(count: 20, seed: 1301, maxSize: (30, 60))

    /// Whether `point` is within the bounds and the rows of `lp`, to nine digits of the
    /// numbers each is measured against (`relative`: 1e-9; an engine's own point is asked for
    /// its primal tolerance, 1e-7).
    static func isFeasible(_ lp: CompiledLP, _ point: [Double], within relative: Double = 1e-9) -> Bool {
        guard point.count == lp.n, point.allSatisfy(\.isFinite) else { return false }
        var terms = [Double](repeating: 0, count: lp.m)
        for j in 0..<lp.n {
            let slack = relative * (1 + abs(point[j]))
            if point[j] < lp.xl[j] - slack || point[j] > lp.xu[j] + slack { return false }
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                terms[Int(lp.a.rowIndex[p])] += abs(lp.a.values[p] * point[j])
            }
        }
        let activity = lp.a.multiply(point)
        for i in 0..<lp.m {
            let slack = relative * (1 + terms[i])
            if activity[i] < lp.rl[i] - slack || activity[i] > lp.ru[i] + slack { return false }
        }
        return true
    }

    /// Whether `ray` is a ray of `lp` up to the rounding of its entries: an entry may cross a
    /// bound by 1e-12 of the ray's largest entry, a row's sum may leave a side by that much
    /// for each unit of the row's coefficients, and the objective falls by more than that
    /// for each unit of the costs. `isATrueRay` allows an entry nothing, which the rays of a
    /// basis of 30 rows do not meet: their zeros come out as 1e-16.
    static func isARayUpToRounding(_ lp: CompiledLP, _ ray: [Double]) -> Bool {
        guard ray.count == lp.n, ray.allSatisfy(\.isFinite) else { return false }
        let largest = ray.map { abs($0) }.max() ?? 0
        guard largest > 0 else { return false }
        let rounding = 1e-12 * largest
        var weight = [Double](repeating: 0, count: lp.m)
        var slope = 0.0
        var costs = 0.0
        for j in 0..<lp.n {
            if lp.xl[j] != -.infinity && ray[j] < -rounding { return false }
            if lp.xu[j] != .infinity && ray[j] > rounding { return false }
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] {
                weight[Int(lp.a.rowIndex[p])] += abs(lp.a.values[p])
            }
            slope += lp.c[j] * ray[j]
            costs += abs(lp.c[j])
        }
        let activity = lp.a.multiply(ray)
        for i in 0..<lp.m {
            if lp.rl[i] != -.infinity && !(activity[i] >= -rounding * weight[i]) { return false }
            if lp.ru[i] != .infinity && !(activity[i] <= rounding * weight[i]) { return false }
        }
        return slope < -rounding * costs
    }

    /// One run of `engine` with no cutoff and no limit.
    static func run(
        _ engine: inout SimplexEngine, _ method: Simplex.Method, from start: WarmStart = .none
    ) async throws -> SimplexOutcome {
        var gate = WorkGate(deadline: .none)
        return try await engine.run(method: method, warmStart: start, cutoff: nil, iterationLimit: nil, gate: &gate)
    }

    /// An engine on a scaled copy of `lp` with no problem before scaling, as the public
    /// initializer leaves it.
    static func engineAlone(on working: CompiledLP, _ method: Simplex.Method) -> SimplexEngine {
        let strategy = Simplex(method)
        return SimplexEngine(lp: working, strategy: strategy, factorization: strategy.makeFactorization(rows: working.m))
    }

    /// x ≥ 0, y free, min −y, with the row y ≥ −5: unbounded along (0, 1).
    static func oneFreeColumn() -> CompiledLP {
        denseLP(c: [0, -1], rows: [[0, 1]], rl: [-5], ru: [inf], xl: [0, -inf], xu: [inf, inf])
    }

    /// The family is what its name says, by construction and with no engine: each model has
    /// a feasible point and an exact ray, its last unit vector, which is the certificate of
    /// §4.1 (`unbounded_of_ray_rows`).
    @Test func theFamilyIsUnboundedByConstruction() {
        #expect(Self.family.count == 20)
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            #expect(Self.isFeasible(lp, member.point), "model \(k)")
            var last = [Double](repeating: 0, count: lp.n)
            last[lp.n - 1] = 1
            #expect(Self.isATrueRay(lp, last), "model \(k)")
            #expect(lp.rayCheck(last) == nil, "model \(k)")
        }
        // The generator's mix is in it.
        #expect(Self.family.contains { $0.lp.sense == .maximize })
        #expect(Self.family.contains { member in
            (0..<member.lp.n).contains { member.lp.xl[$0] == -.infinity && member.lp.xu[$0] == .infinity }
        })
        #expect(Self.family.contains { member in
            (0..<member.lp.m).contains { member.lp.rl[$0] > -.infinity && member.lp.rl[$0] < member.lp.ru[$0] && member.lp.ru[$0] < .infinity }
        })
    }

    /// The step's check: on the 20 generated models the engine ends `.unbounded`, its ray is
    /// a ray up to rounding, and the engine's check verifies it; with `faults.rejectedRays`
    /// at 1 the first check answers false, and only the first.
    @Test(arguments: bothMethods)
    func aTrueRayIsVerified(_ method: Simplex.Method) async throws {
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            let outcome = try await Self.run(&engine, method)
            #expect(outcome.status == .unbounded, "model \(k): \(outcome.status)")
            let ray = try #require(outcome.primalRay, "model \(k)")
            #expect(Self.isARayUpToRounding(lp, ray), "model \(k): ray \(ray)")
            let verified = engine.unboundedIsVerified(outcome)
            #expect(verified, "model \(k): excess \(String(describing: lp.rayCheck(ray)))")

            engine.faults.rejectedRays = 1
            let rejected = engine.unboundedIsVerified(outcome)
            #expect(!rejected, "model \(k)")
            #expect(engine.faults.rejectedRays == 0)
            let after = engine.unboundedIsVerified(outcome)
            #expect(after, "model \(k)")
        }
    }

    /// The hook counts checks, whatever they are asked: two rejections are two answers of
    /// false, and a check that is rejected does not read the outcome.
    @Test func theHookRejectsTheNextChecksAndNoMore() async throws {
        let lp = Self.family[0].lp
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let outcome = try await Self.run(&engine, .primal)
        engine.faults.rejectedRays = 2
        var answers: [Bool] = []
        for _ in 0..<4 { answers.append(engine.unboundedIsVerified(outcome)) }
        #expect(answers == [false, false, true, true])
        #expect(engine.faults.rejectedRays == 0)
    }

    /// An outcome with no ray proves nothing: the bounded variant of the two-row model ends
    /// optimal, and its outcome is not verified.
    @Test func anOutcomeWithoutARayIsNotVerified() async throws {
        let lp = UnboundedObjectiveTests.twoRows(upper: 3)
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let outcome = try await Self.run(&engine, .primal)
        #expect(outcome.status == .optimal)
        #expect(outcome.primalRay == nil)
        let verified = engine.unboundedIsVerified(outcome)
        #expect(!verified)
    }

    /// `makeEngine` keeps the problem before scaling, as a relaxation; a problem that
    /// arrives scaled brings no such copy.
    @Test func makeEngineKeepsTheProblemBeforeScaling() {
        let plain = Self.tied(cost: 1, ratio: 1024)
        let lp = CompiledLP(
            a: plain.a, c: plain.c, xl: plain.xl, xu: plain.xu, rl: plain.rl, ru: plain.ru, integerColumns: [1])
        for strategy in [Simplex(.dual), Simplex(.primal, scaling: .none)] {
            let engine = strategy.makeEngine(for: lp, context: SolveContext())
            let (given, working) = (engine.given, engine.lp)
            #expect(given == lp.relaxed())
            #expect(given?.scaling == nil)
            if strategy.scaling != .none { #expect(working.a != lp.a) }
        }
        let scaled = Scaler.scale(plain, mode: .geometricEquilibration)
        let engine = Simplex(.dual).makeEngine(for: scaled, context: SolveContext())
        let (given, working) = (engine.given, engine.lp)
        #expect(given == nil)
        #expect(working == scaled)
    }

    /// The engines of a whole solve (`Simplex.solveReduced`) are made by
    /// `Simplex.engine(on:given:context:sink:)`, which keeps the presolved problem before
    /// scaling.
    @Test func theEngineOfAWholeSolveKeepsTheProblemBeforeScaling() {
        let reduced = Self.tied(cost: 1, ratio: 1024)
        let strategy = Simplex(.dual)
        let scaled = Scaler.scale(reduced, mode: strategy.scaling)
        var context = SolveContext()
        context.threads = 3
        context.metal = .forced
        context.accelerator = StubProvider(honest: true, log: ScanLog())
        let sink = EventSink(nil)
        let engine = strategy.engine(on: scaled, given: reduced, context: context, sink: sink)
        let (given, working) = (engine.given, engine.lp)
        #expect(given == reduced)
        #expect(working == scaled)
        #expect(working != reduced)
        // The run-level resources, as `solveReduced` set them before it used this function.
        let (threads, metal, kernels, budget, events) =
            (engine.threads, engine.metalPolicy, engine.kernelProvider, engine.budget, engine.eventSink)
        #expect(threads == 3)
        #expect(metal == .forced)
        #expect(kernels is StubProvider)
        #expect(budget?.capacity == 3)
        #expect(events === sink)
    }

    /// Review finding 1. A problem that carries scale factors of its own is not a problem
    /// before scaling: the engine's copy composes the factors and an outcome's ray is in the
    /// space before all of them, which is not that problem's. `Simplex.solve` reaches this
    /// with a problem that arrives scaled and the presolve off (a presolve that runs hands on
    /// a problem without factors, whatever it removes:
    /// `aPresolveThatRunsHandsOnAProblemWithoutFactors`). Such a `given` counts as none, as in
    /// `makeEngine`, and the check is made on the engine's copy: a true ray is verified, and
    /// the bounds the engine holds are read in its space.
    @Test(arguments: bothMethods)
    func aProblemThatArrivesScaledIsCheckedInTheEnginesSpace(_ method: Simplex.Method) async throws {
        let plain = Self.tied(cost: 1, ratio: 1024)
        let arrived = Scaler.scale(plain, mode: .geometricEquilibration)
        let strategy = Simplex(method)
        let working = Scaler.scale(arrived, mode: strategy.scaling)
        var engine = strategy.engine(on: working, given: arrived, context: SolveContext(), sink: nil)
        let kept = engine.given
        #expect(kept == nil)
        let outcome = try await Self.run(&engine, method)
        #expect(outcome.status == .unbounded)
        let ray = try #require(outcome.primalRay)
        // The ray is one of the problem before every scaling, and none of the one that arrived.
        #expect(Self.isATrueRay(plain, ray), "ray \(ray)")
        #expect(arrived.rayCheck(ray) != nil)
        let verified = engine.unboundedIsVerified(outcome)
        #expect(verified, "ray \(ray)")

        // Set by hand, such a problem is not read either.
        engine.given = arrived
        let byHand = engine.unboundedIsVerified(outcome)
        #expect(byHand, "ray \(ray)")
        let change = [BoundChange(column: 1, lower: 0.3, upper: 3000.7)]
        engine.applyBoundChanges(change)
        let held = engine.problemAsGiven()
        #expect(held == Scaler.apply(working.scaling!, to: plain.applying(change)))
    }

    /// Review finding 4. A rejected check reads nothing: the hook is used up by a check of an
    /// outcome with no ray, and by one against a problem of another shape, and the check that
    /// follows is an ordinary one.
    @Test func aRejectedCheckReadsNothing() async throws {
        let lp = UnboundedObjectiveTests.twoRows()
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let claim = try await Self.run(&engine, .primal)
        var bounded = Simplex(.primal).makeEngine(for: UnboundedObjectiveTests.twoRows(upper: 3), context: SolveContext())
        let noRay = try await Self.run(&bounded, .primal)
        #expect(noRay.primalRay == nil)

        engine.faults.rejectedRays = 1
        let first = engine.unboundedIsVerified(noRay)
        #expect(!first)
        #expect(engine.faults.rejectedRays == 0)
        let second = engine.unboundedIsVerified(claim)
        #expect(second)

        let asMade = engine.given
        engine.given = denseLP(c: [-1, -1, 0], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2])
        engine.faults.rejectedRays = 1
        let third = engine.unboundedIsVerified(claim)
        #expect(!third)
        #expect(engine.faults.rejectedRays == 0)
        engine.given = asMade
        let fourth = engine.unboundedIsVerified(claim)
        #expect(fourth)
    }

    /// Review finding 6. The check is of a claim: an outcome whose status is not `.unbounded`
    /// claims nothing, whatever ray it carries.
    @Test func anOutcomeThatDoesNotClaimUnboundedIsNotVerified() async throws {
        let lp = UnboundedObjectiveTests.twoRows()
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let claim = try await Self.run(&engine, .primal)
        #expect(claim.status == .unbounded)
        let asClaimed = engine.unboundedIsVerified(claim)
        #expect(asClaimed)
        let others: [SimplexOutcome.Status] = [
            .optimal, .infeasible, .cutoff, .iterationLimit, .stopped(.cancelled), .numericalFailure("a failure"),
        ]
        for status in others {
            var other = claim
            other.status = status
            let verified = engine.unboundedIsVerified(other)
            #expect(!verified, "\(status)")
        }
    }

    /// Review finding 6, at its source. A primal ray is the proof of "unbounded" and belongs
    /// to no other status, as a dual ray belongs to "infeasible" alone. A run whose first
    /// pass, on bounds of its own (`face`), ends unbounded and whose pass on the problem's
    /// bounds ends optimal left the first pass's ray in its outcome and in the analysis.
    @Test func onlyAnUnboundedOutcomeCarriesAPrimalRay() async throws {
        // min −x − y, x − y ≤ 1, −x + y ≤ 2, x, y ≤ 3: the optimum is −6. Without the upper
        // bounds, as the first pass is given them, it is unbounded along (1, 1).
        let lp = UnboundedObjectiveTests.twoRows(upper: 3)
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate,
            face: [BoundChange(column: 0, lower: 0, upper: .infinity), BoundChange(column: 1, lower: 0, upper: .infinity)])
        #expect(outcome.status == .optimal)
        #expect(abs(outcome.objective + 6) < 1e-9, "objective \(outcome.objective)")
        #expect(outcome.primalRay == nil, "ray \(String(describing: outcome.primalRay))")
        let analysis = engine.analysis(from: outcome, seconds: 0)
        #expect(analysis.primalRay == nil)
    }

    /// x free, z ≥ 0, min −z, with the rows 1e6·x ≥ 1e6, 1e6·x ≤ 1e6 − 0.05 and z ≥ 0: no x
    /// meets the first two rows, which are 0.05 apart. Scaled by the engine's 2⁻²⁰ they are
    /// 4.8e-8 apart, inside its primal tolerance of 1e-7.
    static func rowsThatCross() -> CompiledLP {
        denseLP(
            c: [0, -1], rows: [[1e6, 0], [1e6, 0], [0, 1]], rl: [1e6, -inf, 0], ru: [inf, 1e6 - 0.05, inf],
            xl: [-inf, 0], xu: [inf, inf])
    }

    /// How far `point` is outside the bounds and the rows of `lp`, at most.
    static func worstViolation(_ lp: CompiledLP, _ point: [Double]) -> Double {
        var worst = 0.0
        for j in 0..<lp.n { worst = max(worst, lp.xl[j] - point[j], point[j] - lp.xu[j]) }
        let activity = lp.a.multiply(point)
        for i in 0..<lp.m { worst = max(worst, lp.rl[i] - activity[i], activity[i] - lp.ru[i]) }
        return worst
    }

    static func theClaimIsNotVerified(_ verified: Bool, _ label: String) {
        #expect(!verified, "\(label)")
    }

    static func theAnswerIsNotUnbounded(_ status: SolveStatus, _ label: String) {
        #expect(status != .unbounded, "\(label)")
    }

    /// Finding F4 of STB-01 (review of STB-01.3, finding 3; `j3_the_ray_alone_proves_nothing`
    /// in `verification/lean/RayCheck.lean`): the certificate of "unbounded" is a feasible
    /// point and a ray, and §4.1 checks the ray alone. On `rowsThatCross` the engine ends
    /// `.unbounded` on a point that leaves a row of the problem as given by 0.05, its ray is a
    /// true one, and the claim is verified; the public answer is `.unbounded`, presolve on and
    /// off, for a problem that has no feasible point.
    @Test(arguments: bothMethods)
    func findingF4AnUnboundedClaimIsVerifiedWithoutItsPoint(_ method: Simplex.Method) async throws {
        let lp = Self.rowsThatCross()
        var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let outcome = try await Self.run(&engine, method)
        #expect(outcome.status == .unbounded)
        let ray = try #require(outcome.primalRay)
        #expect(Self.isATrueRay(lp, ray), "ray \(ray)")
        #expect(Self.worstViolation(lp, outcome.x) > 0.04, "point \(outcome.x)")
        let verified = engine.unboundedIsVerified(outcome)
        withKnownIssue("STB-01 finding F4 (j3_the_ray_alone_proves_nothing): the point of an unbounded claim is not checked") {
            Self.theClaimIsNotVerified(verified, "\(method)")
        }
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            withKnownIssue("STB-01 finding F4 (j3_the_ray_alone_proves_nothing): the point of an unbounded claim is not checked") {
                Self.theAnswerIsNotUnbounded(analysis.status, "\(method), presolve \(presolve)")
            }
        }
    }

    /// "On `given`, else on `lp`": the rule of §4.1 has a tolerance, and what passes it
    /// depends on the space it is asked in (`h7a_passes_scaled_fails_given`,
    /// `h7b_fails_scaled_passes_given`). With the problem before scaling the engine answers
    /// as that problem does; without it, as its own scaled copy does.
    @Test func theClaimIsCheckedOnTheProblemAsGiven() async throws {
        let lp = Self.oneFreeColumn()
        let cases: [(factor: Double, ray: [Double], asGiven: Bool, scaled: Bool)] = [
            // x crosses its bound by 10 for each unit of y; scaled by 2³⁰ that is 9.3e-9.
            (0x1p30, [-10, 1], false, true),
            // x crosses by 1e-8, within the tolerance; scaled by 2⁻³⁰ that is 10.7.
            (0x1p-30, [-1e-8, 1], true, false),
        ]
        for (factor, ray, asGiven, scaled) in cases {
            let working = Scaler.apply(Scaling(rows: [1], columns: [factor, 1]), to: lp)
            #expect((lp.rayCheck(ray) == nil) == asGiven, "factor \(factor)")
            #expect((working.rayCheck(working.scaling!.scalePrimal(ray)) == nil) == scaled, "factor \(factor)")

            var engine = Self.engineAlone(on: working, .primal)
            var outcome = try await Self.run(&engine, .primal)
            #expect(outcome.status == .unbounded)
            outcome.primalRay = ray
            engine.given = lp
            let onTheGiven = engine.unboundedIsVerified(outcome)
            #expect(onTheGiven == asGiven, "factor \(factor)")
            engine.given = nil
            let onItsOwn = engine.unboundedIsVerified(outcome)
            #expect(onItsOwn == scaled, "factor \(factor)")
        }
    }

    /// An outcome's ray is unscaled. An engine with no problem before scaling checks on its
    /// own scaled copy, where the same direction is `r / s` (`exactRay_unscale_iff`): read
    /// there as it stands, the true ray (1, 1024) breaks the row by 0.999.
    @Test(arguments: bothMethods)
    func withoutTheProblemBeforeScalingTheRayIsTakenIntoTheEnginesSpace(_ method: Simplex.Method) async throws {
        let lp = Self.tied(cost: 1, ratio: 1024)
        let working = Scaler.scale(lp, mode: .geometricEquilibration)
        var engine = Self.engineAlone(on: working, method)
        let outcome = try await Self.run(&engine, method)
        #expect(outcome.status == .unbounded)
        let ray = try #require(outcome.primalRay)
        #expect(Self.isATrueRay(lp, ray), "ray \(ray)")
        #expect(lp.rayCheck(ray) == nil)
        // What makes the test say something: the copy's columns are scaled apart, so the
        // unscaled ray is no ray of it.
        #expect(working.rayCheck(ray) != nil)
        let verified = engine.unboundedIsVerified(outcome)
        #expect(verified, "ray \(ray)")
    }

    /// The bounds an engine holds are part of its problem (`i2_ray_of_the_root_not_of_the_node`):
    /// min −x − y, x − y ≤ 1, −x + y ≤ 2 is unbounded along (1, 1); with x ≤ 5, as a
    /// branch-and-bound node sets it, the optimum is −12 at (5, 7), and the root's ray is no
    /// ray of it. Back on the root's bounds the ray holds again.
    @Test(arguments: bothMethods)
    func aNodesBoundsArePartOfTheProblem(_ method: Simplex.Method) async throws {
        let root = UnboundedObjectiveTests.twoRows()
        var engine = Simplex(method).makeEngine(for: root, context: SolveContext())
        let claim = try await Self.run(&engine, method)
        #expect(claim.status == .unbounded)
        let atTheRoot = engine.unboundedIsVerified(claim)
        #expect(atTheRoot)

        engine.applyBoundChanges([BoundChange(column: 0, lower: 0, upper: 5)])
        let atTheNode = engine.unboundedIsVerified(claim)
        #expect(!atTheNode, "ray \(String(describing: claim.primalRay))")
        let node = try await Self.run(&engine, method, from: .basis(claim.basis))
        #expect(node.status == .optimal)
        #expect(abs(node.objective + 12) < 1e-9, "objective \(node.objective)")

        engine.resetBoundsToProblem()
        let again = engine.unboundedIsVerified(claim)
        #expect(again)
    }

    /// The problem the check is made on: the one before scaling under the bounds the engine
    /// holds, columns and rows, unscaled exactly; without it, the engine's own under them.
    @Test func theProblemAsGivenCarriesTheBoundsTheEngineHolds() throws {
        let lp = Self.tied(cost: 1, ratio: 1024)
        let columns = [
            BoundChange(column: 1, lower: 0.3, upper: 3000.7), BoundChange(column: 0, lower: -.infinity, upper: 2.9),
        ]
        // The logical column of row 0, as a crossover's face names it.
        let row = [BoundChange(column: 2, lower: -1.5, upper: 0.7)]
        let changed = lp.applying(columns)
        let both = changed.withRowBounds(rl: [-1.5], ru: [0.7])

        var engine = Simplex(.dual).makeEngine(for: lp, context: SolveContext())
        // What makes the test say something: no factor of the engine's copy is 1.
        let factors = try #require(engine.lp.scaling)
        #expect(!factors.columns.contains(1) && !factors.rows.contains(1))
        var held = engine.problemAsGiven()
        #expect(held == lp)
        engine.applyBoundChanges(columns)
        held = engine.problemAsGiven()
        #expect(held == changed)
        engine.applyFace(row)
        held = engine.problemAsGiven()
        #expect(held == both)
        engine.resetBoundsToProblem()
        held = engine.problemAsGiven()
        #expect(held == lp)

        let working = Scaler.scale(lp, mode: .geometricEquilibration)
        var alone = Self.engineAlone(on: working, .dual)
        held = alone.problemAsGiven()
        #expect(held == working)
        alone.applyBoundChanges(columns)
        alone.applyFace(row)
        held = alone.problemAsGiven()
        #expect(held == Scaler.apply(working.scaling!, to: both))
    }

    /// τ is the strategy's dual feasibility tolerance (§4.1): a direction along which y
    /// crosses its bound by 1e-4 for each unit of x is refused at the default 1e-7 and
    /// passes at 1e-3; the primal tolerance is not read.
    @Test func theToleranceIsTheStrategysDualOne() async throws {
        // min −x with x free, y ≥ 0 and the row y ≤ 10.
        let lp = denseLP(c: [-1, 0], rows: [[0, 1]], rl: [-inf], ru: [10], xl: [-inf, 0], xu: [inf, inf])
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        var outcome = try await Self.run(&engine, .primal)
        #expect(outcome.status == .unbounded)
        outcome.primalRay = [1, -1e-4]
        let strict = engine.unboundedIsVerified(outcome)
        #expect(!strict)

        var dual = Tolerances()
        dual.dualFeasibility = 1e-3
        var lenient = Simplex(.primal, tolerances: dual).makeEngine(for: lp, context: SolveContext())
        let passes = lenient.unboundedIsVerified(outcome)
        #expect(passes)

        var primal = Tolerances()
        primal.primalFeasibility = 1e-3
        var other = Simplex(.primal, tolerances: primal).makeEngine(for: lp, context: SolveContext())
        let stillRefused = other.unboundedIsVerified(outcome)
        #expect(!stillRefused)
    }

    /// A problem of another shape is not the engine's: nothing is verified against it, with
    /// or without bound changes to carry over.
    @Test func aProblemOfAnotherShapeVerifiesNothing() async throws {
        let lp = UnboundedObjectiveTests.twoRows()
        var engine = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
        let outcome = try await Self.run(&engine, .primal)
        let asMade = engine.unboundedIsVerified(outcome)
        #expect(asMade)
        // Three columns: the ray has two entries. One row: the engine has two.
        let wider = denseLP(c: [-1, -1, 0], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2])
        let shorter = denseLP(c: [-1, -1], rows: [[1, -1]], rl: [-inf], ru: [1])
        #expect(shorter.rayCheck(try #require(outcome.primalRay)) == nil)
        for other in [wider, shorter] {
            engine.given = other
            let plain = engine.unboundedIsVerified(outcome)
            #expect(!plain, "rows \(other.m), columns \(other.n)")
            engine.applyBoundChanges([BoundChange(column: 1, lower: 0, upper: .infinity)])
            engine.applyFace([BoundChange(column: 3, lower: -.infinity, upper: 2)])
            let changed = engine.unboundedIsVerified(outcome)
            #expect(!changed, "rows \(other.m), columns \(other.n)")
            engine.resetBoundsToProblem()
        }
        // Nor does a ray of that other problem's own length make it the engine's.
        var foreign = outcome
        foreign.primalRay = [1, 1, 0]
        #expect(wider.rayCheck([1, 1, 0]) == nil)
        engine.given = wider
        let fitted = engine.unboundedIsVerified(foreign)
        #expect(!fitted)
    }

    static func theClaimIsVerified(_ verified: Bool, _ label: String) {
        #expect(verified, "\(label)")
    }

    static func theRunEndsUnbounded(_ status: SimplexOutcome.Status, _ label: String) {
        #expect(status == .unbounded, "\(label): \(status)")
    }

    /// Finding F1 of STB-01 at the engine's own check (`c3_incomplete`). On the thin-fall
    /// models an engine that is handed its scaled copy alone ends `.unbounded` with a true ray,
    /// which that copy accepts (`h7c_true_ray_passes_scaled`). The check on the problem as
    /// given refuses the same ray, so the engine that `makeEngine` builds, which asks the
    /// problem, withdraws the claim: since STB-01.4 its run on these four models ends as
    /// `numericalFailure("an unbounded ray could not be verified")`, for as long as the rule of
    /// §4.1 stands as written.
    @Test(arguments: bothMethods)
    func findingF1TheEngineDoesNotVerifyItsOwnTrueRays(_ method: Simplex.Method) async throws {
        for (name, lp, _) in Self.thinFalls {
            let working = Scaler.scale(lp, mode: Simplex(method).scaling)
            var alone = Self.engineAlone(on: working, method)
            let claim = try await Self.run(&alone, method)
            #expect(claim.status == .unbounded, "\(name): \(claim.status)")
            let ray = try #require(claim.primalRay, "\(name)")
            #expect(Self.isATrueRay(lp, ray), "\(name): ray \(ray)")
            #expect(working.rayCheck(working.scaling!.scalePrimal(ray)) == nil, "\(name)")

            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            let copy = engine.lp
            #expect(copy == working, "\(name)")
            let verified = engine.unboundedIsVerified(claim)
            withKnownIssue("STB-01 finding F1 (c3_incomplete): the engine's check refuses a true ray of its own") {
                Self.theClaimIsVerified(verified, name)
            }
            let outcome = try await Self.run(&engine, method)
            #expect(Self.isTheClaimOrItsWithdrawal(outcome.publicStatus), "\(name): \(outcome.status)")
            withKnownIssue("STB-01 finding F1 (c3_incomplete): the engine withdraws a claim it made on a true ray") {
                Self.theRunEndsUnbounded(outcome.status, name)
            }
        }
    }

    // MARK: - The retry (STB-01.4)

    /// The reason of the numerical failure a run ends with when its second ray fails the check
    /// (§4.1, row STB-01.4).
    static let unverified = "an unbounded ray could not be verified"

    /// How many warnings of `outcome` say that a claim was repeated with the pivot tolerance
    /// `pivot` and, when `method` is given, by that method: the only place where the tolerance
    /// and the method of the second pass can be read.
    static func retries(_ outcome: SimplexOutcome, pivot: Double, by method: Simplex.Method? = nil) -> Int {
        outcome.warnings.filter { warning in
            warning.contains("pivot tolerance") && warning.contains("\(pivot)")
                && (method == nil || warning.hasPrefix("the \(method!) method"))
        }.count
    }

    /// The step's check: on the 20 generated models, with the first check of a ray rejected the
    /// run is repeated once and still ends `.unbounded`, on a ray that holds; with the first two
    /// rejected it ends as the numerical failure of §4.1, with no ray; no third check is made.
    /// The second run follows a refactorization and has ten times the pivot tolerance.
    @Test(arguments: bothMethods)
    func anUnverifiedRayIsRetriedOnce(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method)
        let raised = 10 * strategy.tolerances.consistent.pivot
        #expect(raised == 1e-6)
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            var plain = strategy.makeEngine(for: lp, context: SolveContext())
            let first = try await Self.run(&plain, method)
            #expect(first.status == .unbounded, "model \(k): \(first.status)")
            #expect(Self.retries(first, pivot: raised) == 0, "model \(k): \(first.warnings)")

            var once = strategy.makeEngine(for: lp, context: SolveContext())
            once.faults.rejectedRays = 1
            let retried = try await Self.run(&once, method)
            #expect(retried.status == .unbounded, "model \(k): \(retried.status)")
            #expect(once.faults.rejectedRays == 0, "model \(k)")
            let ray = try #require(retried.primalRay, "model \(k)")
            #expect(Self.isARayUpToRounding(lp, ray), "model \(k): ray \(ray)")
            #expect(lp.rayCheck(ray) == nil, "model \(k): ray \(ray)")
            #expect(Self.retries(retried, pivot: raised) == 1, "model \(k): \(retried.warnings)")
            // "Same method": the pass is the run's method, for the dual method as well.
            #expect(Self.retries(retried, pivot: raised, by: method) == 1, "model \(k): \(retried.warnings)")
            #expect(retried.refactorizations > first.refactorizations, "model \(k)")

            var twice = strategy.makeEngine(for: lp, context: SolveContext())
            twice.faults.rejectedRays = 2
            let failed = try await Self.run(&twice, method)
            #expect(failed.status == .numericalFailure(Self.unverified), "model \(k): \(failed.status)")
            #expect(failed.primalRay == nil, "model \(k)")
            #expect(failed.dualRay == nil, "model \(k)")
            #expect(twice.faults.rejectedRays == 0, "model \(k)")
            #expect(Self.retries(failed, pivot: raised) == 1, "model \(k): \(failed.warnings)")
            let analysis = twice.analysis(from: failed, seconds: 0)
            #expect(analysis.status == .numericalFailure(Self.unverified), "model \(k)")
            #expect(analysis.primalRay == nil, "model \(k)")
            #expect(analysis.objectiveValue == nil, "model \(k)")

            var thrice = strategy.makeEngine(for: lp, context: SolveContext())
            thrice.faults.rejectedRays = 3
            let again = try await Self.run(&thrice, method)
            #expect(again.status == .numericalFailure(Self.unverified), "model \(k): \(again.status)")
            #expect(thrice.faults.rejectedRays == 1, "model \(k)")
        }
    }

    /// min −10·x − z with z ≤ 1 and the row −x + z ≤ 5: unbounded along x from the first vertex,
    /// where z, which also improves, still rests on its lower bound.
    static func anImprovingBoxedColumn() -> CompiledLP {
        denseLP(c: [-10, -1], rows: [[-1, 1]], rl: [-inf], ru: [5], xu: [inf, 1])
    }

    /// "From the same basis … same method." The primal method, started again on the basis it
    /// ended on, finds the same column unblocked at once: no pivot is taken and the run ends on
    /// the basis and the point of the first claim, on the same ray. On `anImprovingBoxedColumn`
    /// the dual method's start would first move z to its upper bound: the point says which
    /// method ran.
    @Test func theRetryStartsWhereTheClaimWasMadeWithTheSameMethod() async throws {
        let models = Self.family.map(\.lp) + [Self.anImprovingBoxedColumn()]
        for (k, lp) in models.enumerated() {
            var plain = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
            let first = try await Self.run(&plain, .primal)
            #expect(first.status == .unbounded, "model \(k)")
            var once = Simplex(.primal).makeEngine(for: lp, context: SolveContext())
            once.faults.rejectedRays = 1
            let retried = try await Self.run(&once, .primal)
            #expect(retried.status == .unbounded, "model \(k)")
            #expect(Self.retries(retried, pivot: 1e-6) == 1, "model \(k): \(retried.warnings)")
            #expect(retried.basis == first.basis, "model \(k)")
            #expect(retried.iterations == first.iterations, "model \(k)")
            #expect(retried.finalMethod == .primal, "model \(k)")
            let (a, b) = (try #require(first.primalRay), try #require(retried.primalRay))
            for j in 0..<lp.n {
                #expect(abs(retried.x[j] - first.x[j]) <= 1e-9 * (1 + abs(first.x[j])), "model \(k), column \(j)")
                #expect(abs(b[j] - a[j]) <= 1e-9 * (1 + abs(a[j])), "model \(k), column \(j)")
            }
        }
        // What makes the last model say something: the dual method's own start moves z.
        var dual = Simplex(.dual).makeEngine(for: Self.anImprovingBoxedColumn(), context: SolveContext())
        let moved = try await Self.run(&dual, .dual)
        #expect(moved.status == .unbounded)
        #expect(moved.x == [0, 1])
        var primal = Simplex(.primal).makeEngine(for: Self.anImprovingBoxedColumn(), context: SolveContext())
        let rests = try await Self.run(&primal, .primal)
        #expect(rests.x == [0, 0])
    }

    /// The raised pivot tolerance is the second run's alone: after a run that repeated its
    /// claim, and after one that ended as the failure, the engine holds the strategy's
    /// tolerances, and its next run is an ordinary one.
    @Test(arguments: bothMethods)
    func afterARetryTheEngineIsAsItWas(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method)
        for lp in [Self.family[0].lp, Self.family[7].lp, UnboundedObjectiveTests.twoRows()] {
            var engine = strategy.makeEngine(for: lp, context: SolveContext())
            for rejected in [1, 2] {
                engine.faults.rejectedRays = rejected
                let outcome = try await Self.run(&engine, method)
                #expect(outcome.isUnbounded == (rejected == 1), "\(rejected) rejected: \(outcome.status)")
                let held = engine.tol
                #expect(held == strategy.tolerances.consistent, "\(rejected) rejected")
                let next = try await Self.run(&engine, method)
                #expect(next.status == .unbounded, "\(rejected) rejected: \(next.status)")
                #expect(Self.retries(next, pivot: 1e-6) == 0, "\(next.warnings)")
                let verified = engine.unboundedIsVerified(next)
                #expect(verified)
            }
        }
    }

    /// The check is of every `.unbounded` a run returns, also of one with a cutoff and an
    /// iteration limit, as a branch-and-bound node runs its LP: with two rejections it ends as
    /// the failure, with one as `.unbounded`.
    @Test(arguments: bothMethods)
    func aRunWithACutoffAndALimitChecksItsClaimToo(_ method: Simplex.Method) async throws {
        let lp = UnboundedObjectiveTests.twoRows()
        for (rejected, unbounded) in [(0, true), (1, true), (2, false)] {
            var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
            engine.faults.rejectedRays = rejected
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(
                method: method, warmStart: .none, cutoff: 1e30, iterationLimit: 10_000, gate: &gate)
            #expect(outcome.isUnbounded == unbounded, "\(rejected) rejected: \(outcome.status)")
            if !unbounded {
                #expect(outcome.status == .numericalFailure(Self.unverified))
                #expect(outcome.primalRay == nil)
            }
        }
        // The iteration cap is the run's and both passes count against it. A first pass that
        // claims has pivots left by one at least, and the second pass of a healthy model takes
        // none: one iteration above the first pass's count is enough for both.
        var plain = Simplex(method).makeEngine(for: lp, context: SolveContext())
        let first = try await Self.run(&plain, method)
        var capped = Simplex(method).makeEngine(for: lp, context: SolveContext())
        capped.faults.rejectedRays = 1
        var gate = WorkGate(deadline: .none)
        let outcome = try await capped.run(
            method: method, warmStart: .none, cutoff: nil, iterationLimit: first.iterations + 1, gate: &gate)
        #expect(outcome.status == .unbounded, "\(outcome.status)")
        #expect(Self.retries(outcome, pivot: 1e-6) == 1)
    }

    /// A finding on the wording of §4.1, not on the engine: "with `Tolerances.refined` (pivot
    /// tolerance × 10)". `Tolerances.refined` only lowers a tolerance, and `consistent`, which it
    /// ends with, keeps the pivot tolerance at or below the feasibility tolerances: asked for ten
    /// times the pivot tolerance it returns the one it was given. The second run's tolerance is
    /// set beside both (row STB-01.4: "pivot tolerance × 10").
    @Test func tolerancesRefinedCannotRaiseThePivotTolerance() {
        let base = Simplex(.primal).tolerances.consistent
        #expect(base.pivot == 1e-7)
        let asked = Tolerances.refined(
            from: base, primal: base.primalFeasibility, dual: base.dualFeasibility, pivot: 10 * base.pivot)
        #expect(asked.pivot == base.pivot)
        #expect(asked == base)
        var raised = base
        raised.pivot = 10 * base.pivot
        #expect(raised.consistent.pivot == base.pivot)
    }

    // MARK: - The engines of a whole solve (STB-01.4)

    /// P1 of section K of `verification/lean/RayCheck.lean`, in the nearest doubles:
    /// min −1e-4·x with x, y ≥ 0, −x + y = 0 and 1e-8·x + 1e8·y ≥ 0. Unbounded along (1, 1)
    /// from (0, 0) (`k1a_unbounded`). The second row cannot be balanced against the first: the
    /// scaler's copy has the column factors (2¹³, 2⁻¹³), and on it the same direction is
    /// (2⁻²⁶, 1), along which the objective falls by 1.2e-8 for each unit of the largest entry.
    static func k1() -> CompiledLP {
        denseLP(c: [-1e-4, 0], rows: [[-1, 1], [1e-8, 1e8]], rl: [0, 0], ru: [0, inf])
    }

    /// P2 of section K: min −y with x, y, w ≥ 0, x + y/1000 + 2⁴⁰·w = 1 and y ≥ −5. Bounded:
    /// the optimum is −1000 at (0, 1000, 0) (`k2a_bounded`). One equilibration pass scales the
    /// first row by 2⁻⁴⁰ and x by 2⁴⁰, and y's entry in that row becomes 9.1e-16.
    static func k2() -> CompiledLP {
        denseLP(c: [0, -1, 0], rows: [[1, 1e-3, 0x1p40], [0, 1, 0]], rl: [1, -5], ru: [1, inf])
    }

    /// Whether the answer came from the second engine of `Simplex.solveReduced`, the one that
    /// solves the problem again without scaling: its warning says so.
    static func wasSolvedAgainUnscaled(_ analysis: SimplexAnalysis) -> Bool {
        analysis.warnings.contains { $0.contains("is not optimal for the problem as given") }
    }

    /// The step's second check, through `Simplex.solve`: the engines of a whole solve check a
    /// claim on the presolved problem, not on their scaled copy (mutant S7 of STB-01.3, and an
    /// engine with no problem before scaling).
    ///
    /// On `k1`, from the basis in which y is basic, the first engine claims "unbounded" along
    /// the true ray (1, 1). The rule of §4.1 accepts it on the problem as given
    /// (`k1b_passes_given`) and refuses it on the engine's copy (`k1c_fails_scaled`): the answer
    /// is `.unbounded`. On `k2` the engine, working on its copy, does not see x fall and claims
    /// "unbounded" along (0, 1, 0). The rule refuses that direction on the problem as given, by
    /// 1e-3 in the first row (`k2b_fails_given`), and accepts it on the copy
    /// (`k2c_passes_scaled`): the claim is withdrawn, for a problem whose optimum is −1000.
    @Test(arguments: bothMethods)
    func theEnginesOfAWholeSolveCheckOnThePresolvedProblem(_ method: Simplex.Method) async throws {
        // A true ray: verified as given, refused on the copy.
        let first = Self.k1()
        let strategy = Simplex(method, presolve: false)
        let copy = Scaler.scale(first, mode: strategy.scaling)
        #expect(copy.scaling?.columns == [0x1p13, 0x1p-13])
        #expect(copy.scaling?.rows == [0x1p-13, 0x1p-13])
        #expect(Self.isATrueRay(first, [1, 1]))
        #expect(first.rayCheck([1, 1]) == nil)
        #expect(copy.rayCheck(copy.scaling!.scalePrimal([1, 1])) == 0)
        var context = SolveContext()
        // y and the second row's logical are basic, x rests on its bound.
        context.warmStart = .basis(Basis(status: [.atLower, .basic, .fixed, .basic], basic: [1, 3]))
        let claimed = try await strategy.solve(first, context: context)
        #expect(claimed.status == .unbounded, "\(claimed.status)")
        // The claim is the first engine's, made on the scaled copy.
        #expect(!Self.wasSolvedAgainUnscaled(claimed), "\(claimed.warnings)")
        let ray = try #require(claimed.primalRay)
        #expect(Self.isARayUpToRounding(first, ray), "ray \(ray)")
        #expect(first.rayCheck(ray) == nil, "ray \(ray)")
        #expect(copy.rayCheck(copy.scaling!.scalePrimal(ray)) != nil, "ray \(ray)")

        // A direction of a bounded problem: refused as given, accepted on the copy.
        let second = Self.k2()
        let coarse = Simplex(method, presolve: false, scaling: .equilibration)
        let other = Scaler.scale(second, mode: coarse.scaling)
        #expect(other.scaling?.columns == [0x1p40, 1, 1])
        #expect(other.scaling?.rows == [0x1p-40, 1])
        #expect(second.rayCheck([0, 1, 0]) == 1e-3)
        #expect(other.rayCheck(other.scaling!.scalePrimal([0, 1, 0])) == nil)
        // That direction is the engine's claim: handed its copy alone it ends "unbounded" on
        // it, with both logicals basic, so the claim does not rest on which column is basic.
        var alone = Self.engineAlone(on: other, method)
        let claim = try await Self.run(&alone, method)
        #expect(claim.status == .unbounded, "\(claim.status)")
        #expect(claim.primalRay == [0, 1, 0], "\(String(describing: claim.primalRay))")
        #expect(claim.basis.basic == [3, 4], "\(claim.basis.basic)")
        let withdrawn = try await coarse.solve(second)
        #expect(withdrawn.status == .numericalFailure(Self.unverified), "\(withdrawn.status)")
        #expect(withdrawn.primalRay == nil)
        #expect(withdrawn.objectiveValue == nil)
        // What the problem is: with the default scaling the engine solves it.
        let solved = try await Simplex(method, presolve: false).solve(second)
        #expect(solved.status == .optimal)
        #expect(abs((solved.objectiveValue ?? 0) + 1000) < 1e-6, "\(String(describing: solved.objectiveValue))")
    }

    /// A true claim of the second engine of a whole solve stands. On `k1` from the all-logical
    /// basis the first engine ends "optimal" on its copy, where the fall along y is 1.2e-8;
    /// measured on the problem as given that is not optimal, the problem is solved again
    /// without scaling, and that engine's "unbounded", along (1, 1), is the answer. (A healthy
    /// path: the test would pass with no check on that engine, whose claim no test can make
    /// fail, see `aCopyWithFactorsOfOneIsTheProblemItself`.)
    @Test(arguments: bothMethods)
    func aTrueClaimOfTheSecondEngineStands(_ method: Simplex.Method) async throws {
        let lp = Self.k1()
        let analysis = try await Simplex(method, presolve: false).solve(lp)
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        #expect(Self.wasSolvedAgainUnscaled(analysis), "\(analysis.warnings)")
        let ray = try #require(analysis.primalRay)
        #expect(Self.isARayUpToRounding(lp, ray), "ray \(ray)")
        #expect(lp.rayCheck(ray) == nil, "ray \(ray)")
    }

    /// Mutant S8 of STB-01.3 (the second engine of `Simplex.solveReduced` handed its own copy
    /// as the problem before scaling) changes nothing that can be seen: that copy is made with
    /// no scaling, its factors are all 1, and a copy with factors of 1 is the problem itself
    /// (`k5_unit_factors`). Such a copy counts as none, and the check on it, of the ray divided
    /// by factors of 1, is the check on the problem: the same verdict on every ray, at and
    /// around the tolerance, with and without bounds of a node.
    @Test func aCopyWithFactorsOfOneIsTheProblemItself() async throws {
        let lp = Self.oneFreeColumn()
        let strategy = Simplex(.primal)
        let unscaled = Scaler.scale(lp, mode: .none)
        #expect(unscaled.scaling == Scaling(rows: [1], columns: [1, 1]))
        #expect(unscaled.a == lp.a && unscaled.c == lp.c)
        #expect(unscaled.xl == lp.xl && unscaled.xu == lp.xu && unscaled.rl == lp.rl && unscaled.ru == lp.ru)

        var asBuilt = strategy.engine(on: unscaled, given: lp, context: SolveContext(), sink: nil)
        var mutant = strategy.engine(on: unscaled, given: unscaled, context: SolveContext(), sink: nil)
        let (kept, dropped) = (asBuilt.given, mutant.given)
        #expect(kept == lp)
        #expect(dropped == nil)
        var outcome = try await Self.run(&asBuilt, .primal)
        #expect(outcome.status == .unbounded)
        let rays: [[Double]] = [
            [0, 1], [-10, 1], [-1e-8, 1], [-1e-7, 1], [(-1e-7).nextDown, 1], [-2e-7, 1], [1, 1], [0, -1], [0, 0],
        ]
        for bounds in [[], [BoundChange(column: 1, lower: -3, upper: 40)], [BoundChange(column: 0, lower: -2, upper: 9)]] {
            asBuilt.applyBoundChanges(bounds)
            mutant.applyBoundChanges(bounds)
            let (a, b) = (asBuilt.problemAsGiven(), mutant.problemAsGiven())
            #expect(a.xl == b.xl && a.xu == b.xu && a.rl == b.rl && a.ru == b.ru && a.a == b.a && a.c == b.c)
            for ray in rays {
                outcome.primalRay = ray
                let one = asBuilt.unboundedIsVerified(outcome)
                let two = mutant.unboundedIsVerified(outcome)
                #expect(one == two, "ray \(ray), bounds \(bounds)")
                #expect(one == (a.rayCheck(ray) == nil), "ray \(ray), bounds \(bounds)")
            }
            asBuilt.resetBoundsToProblem()
            mutant.resetBoundsToProblem()
        }
    }

    // MARK: - After the review of STB-01.4

    /// min −x − y with x − y + z ≤ 4, −x + y ≤ 2 and z fixed at 3 (cost 2): presolve removes z,
    /// and what is left is unbounded along (1, 1) from (0, 0).
    static func withAFixedColumn() -> CompiledLP {
        denseLP(
            c: [-1, -1, 2], rows: [[1, -1, 1], [-1, 1, 0]], rl: [-inf, -inf], ru: [4, 2], xl: [0, 0, 3],
            xu: [inf, inf, 3])
    }

    /// min −x − y with x − y ≤ 1, −x + y ≤ 2 and the row x ≥ −7, which presolve turns into a
    /// bound and removes: unbounded along (1, 1) from (0, 0).
    static func withASingletonRow() -> CompiledLP {
        denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1], [1, 0]], rl: [-inf, -inf, -7], ru: [1, 2, inf])
    }

    /// Review finding 1. "The presolved problem" is not the original one: where presolve removes
    /// a column or a row the two have other shapes, and an engine that asked the original would
    /// verify nothing and withdraw every claim (mutant S10: `given: original` in
    /// `solveReduced`). The engine's ray, mapped back, is a ray of the original problem.
    @Test(arguments: bothMethods)
    func aClaimIsCheckedOnWhatPresolveLeft(_ method: Simplex.Method) async throws {
        let models: [(lp: CompiledLP, point: [Double], ray: [Double])] = [
            (Self.withAFixedColumn(), [0, 0, 3], [1, 1, 0]), (Self.withASingletonRow(), [0, 0], [1, 1]),
        ]
        for (k, (lp, point, exact)) in models.enumerated() {
            let reduced = Presolve.run(lp, mode: .full).reduced
            #expect(reduced.n < lp.n || reduced.m < lp.m, "model \(k): \(reduced.m) × \(reduced.n)")
            #expect(Self.isFeasible(lp, point), "model \(k)")
            #expect(Self.isATrueRay(lp, exact), "model \(k)")
            let analysis = try await Simplex(method).solve(lp)
            #expect(analysis.status == .unbounded, "model \(k): \(analysis.status)")
            let ray = try #require(analysis.primalRay, "model \(k)")
            #expect(Self.isATrueRay(lp, ray), "model \(k): ray \(ray)")
            #expect(lp.rayCheck(ray) == nil, "model \(k): ray \(ray)")
        }
    }

    /// A claim made on perturbed bounds is repeated like any other (a question of the review:
    /// the second pass starts on the true bounds, where the vertex of the first may be a little
    /// outside them, and pivots with a pivot tolerance above the feasibility tolerances). On
    /// the 20 models with the perturbation on from the first iteration and the first check
    /// rejected, every run still ends `.unbounded` on a ray that holds.
    @Test(arguments: bothMethods)
    func aClaimMadeOnPerturbedBoundsIsRepeatedToo(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method, perturbation: .always)
        for (k, member) in Self.family.enumerated() {
            var engine = strategy.makeEngine(for: member.lp, context: SolveContext())
            engine.faults.rejectedRays = 1
            let outcome = try await Self.run(&engine, method)
            #expect(outcome.status == .unbounded, "model \(k): \(outcome.status)")
            #expect(Self.retries(outcome, pivot: 1e-6, by: method) == 1, "model \(k): \(outcome.warnings)")
            let ray = try #require(outcome.primalRay, "model \(k)")
            #expect(Self.isARayUpToRounding(member.lp, ray), "model \(k): ray \(ray)")
            #expect(member.lp.rayCheck(ray) == nil, "model \(k)")
            let held = engine.tol
            #expect(held == strategy.tolerances.consistent, "model \(k)")
        }
    }

    /// Review finding 3. The raised pivot tolerance is put back however the second pass ends.
    /// With a cancellation planted at its start the run ends stopped, with no ray, and the
    /// engine holds the strategy's tolerances: a branch-and-bound worker runs its next node on
    /// the same engine (mutant T2: the tolerance put back only when the pass returns).
    @Test(arguments: bothMethods)
    func aSecondPassThatIsStoppedLeavesTheTolerancesAsTheyWere(_ method: Simplex.Method) async throws {
        let strategy = Simplex(method)
        var engine = strategy.makeEngine(for: Self.family[0].lp, context: SolveContext())
        engine.faults.rejectedRays = 1
        engine.faults.stopInsideUnboundedRetry = true
        let stopped = try await Self.run(&engine, method)
        #expect(stopped.status == .stopped(.cancelled), "\(stopped.status)")
        #expect(stopped.primalRay == nil)
        #expect(Self.retries(stopped, pivot: 1e-6, by: method) == 1, "\(stopped.warnings)")
        let held = engine.tol
        #expect(held == strategy.tolerances.consistent)

        engine.faults.stopInsideUnboundedRetry = false
        let next = try await Self.run(&engine, method)
        #expect(next.status == .unbounded, "\(next.status)")
        #expect(Self.retries(next, pivot: 1e-6) == 0, "\(next.warnings)")
        // Without a failed ray there is no second pass, and the hook raises nothing.
        engine.faults.stopInsideUnboundedRetry = true
        let plain = try await Self.run(&engine, method)
        #expect(plain.status == .unbounded, "\(plain.status)")
    }

    /// Review finding 5. An "unbounded" that follows a second opinion is a claim like any
    /// other. With the first pass's "unbounded" read as an "infeasible" that has no proof, the
    /// other method decides from the all-logical basis; its "unbounded" is checked, a ray that
    /// fails is repeated once by that method, and a second one ends the run (mutants U1: such
    /// a claim is not checked; R7: the first method repeats it).
    @Test(arguments: bothMethods)
    func anUnboundedThatFollowsASecondOpinionIsCheckedToo(_ method: Simplex.Method) async throws {
        let other: Simplex.Method = method == .primal ? .dual : .primal
        for lp in [UnboundedObjectiveTests.twoRows(), Self.family[0].lp, Self.family[7].lp] {
            for rejected in 0...2 {
                var engine = Simplex(method).makeEngine(for: lp, context: SolveContext())
                engine.faults.unboundedReadAsInfeasible = 1
                engine.faults.rejectedRays = rejected
                let outcome = try await Self.run(&engine, method)
                let label = "\(rejected) rejected: \(outcome.status)"
                #expect(engine.faults.unboundedReadAsInfeasible == 0, "\(label)")
                #expect(engine.faults.rejectedRays == 0, "\(label)")
                // The other method was asked.
                #expect(
                    outcome.warnings.contains { $0.contains("the \(other) method decides, from the all-logical basis") },
                    "\(outcome.warnings)")
                #expect(Self.retries(outcome, pivot: 1e-6, by: other) == min(rejected, 1), "\(outcome.warnings)")
                #expect(Self.retries(outcome, pivot: 1e-6, by: method) == 0, "\(outcome.warnings)")
                if rejected < 2 {
                    #expect(outcome.status == .unbounded, "\(label)")
                    let ray = try #require(outcome.primalRay, "\(label)")
                    #expect(Self.isARayUpToRounding(lp, ray), "\(label): ray \(ray)")
                    #expect(lp.rayCheck(ray) == nil, "\(label)")
                } else {
                    #expect(outcome.status == .numericalFailure(Self.unverified), "\(label)")
                    #expect(outcome.primalRay == nil, "\(label)")
                }
            }
        }
        // The hook reads a pass's "unbounded" and nothing else: an optimal run is as it was.
        var bounded = Simplex(method).makeEngine(for: UnboundedObjectiveTests.twoRows(upper: 3), context: SolveContext())
        bounded.faults.unboundedReadAsInfeasible = 1
        let optimal = try await Self.run(&bounded, method)
        #expect(optimal.status == .optimal)
        #expect(bounded.faults.unboundedReadAsInfeasible == 1)
    }

    /// min −x − y − z with x − y ≤ 1, −x + y ≤ 2 and x, y, z ≥ 0, where z is in no row: presolve
    /// removes z and remembers that it improves forever.
    static func twoRowsAndAnEmptyImprovingColumn() -> CompiledLP {
        denseLP(c: [-1, -1, -1], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2])
    }

    /// P5 of section L of `verification/lean/RayCheck.lean`: min −1e-5·x − z with x, y, z ≥ 0
    /// and −1000·x + y = 0, where z is in no row. Unbounded along (0, 0, 1) from (0, 0, 0)
    /// (`l2a_unbounded_along_the_empty_column`), a ray the rule of §4.1 accepts
    /// (`l2b_the_empty_column_passes`); what presolve leaves is a thin-fall model, whose own
    /// ray, (1, 1000), the rule refuses (`l2c_the_other_ray_fails`, finding F1).
    static func thinWithAnEmptyImprovingColumn() -> CompiledLP {
        denseLP(c: [-1e-5, 0, -1], rows: [[-1e3, 1, 0]], rl: [0], ru: [0])
    }

    /// Review finding 2. An empty column that improves forever makes a problem unbounded as
    /// soon as the rest of it has a feasible point (`unbounded_of_empty_falling_column`), and
    /// presolve holds that proof by itself. A run that withdraws its own "unbounded" made the
    /// claim, twice, from a primal feasible vertex: the rest has a feasible point, and the
    /// answer is `.unbounded` along the column, as it was before the step, with that vertex
    /// as its point. Another numerical failure shows no feasible point and stays what it is.
    @Test(arguments: bothMethods)
    func aWithdrawnClaimLeavesPresolvesOwnProof(_ method: Simplex.Method) async throws {
        // The engine's claim withdrawn by the hook, on a model the rule has nothing against.
        let lp = Self.twoRowsAndAnEmptyImprovingColumn()
        let pre = Presolve.run(lp, mode: .full)
        #expect(pre.unboundedColumn == 2)
        // (Since PRE-14.6 the two rows, x − y ≤ 1 and −x + y ≤ 2, are one range row: rule P7.
        // Before it the reduced problem had both.)
        #expect(pre.reduced.n == 2 && pre.reduced.m == 1)
        #expect(lp.rayCheck([0, 0, 1]) == nil)
        var engine = Simplex(method).makeEngine(for: pre.reduced, context: SolveContext())
        engine.faults.rejectedRays = 2
        let failed = try await Self.run(&engine, method)
        #expect(failed.status == .numericalFailure(Self.unverified), "\(failed.status)")
        let analysis = Simplex.postsolved(failed, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(analysis.status == .unbounded, "\(analysis.status)")
        #expect(analysis.primalRay == [0, 0, 1], "\(String(describing: analysis.primalRay))")
        #expect(analysis.objectiveValue == nil && analysis.bound == nil)
        if let point = analysis.primal {
            #expect(Self.isFeasible(lp, point), "point \(point)")
        } else {
            Issue.record("an unbounded answer without its feasible point")
        }

        // A failure of another kind proves nothing about the rest of the problem.
        var broken = failed
        broken.status = .numericalFailure("the basis could not be factored")
        let kept = Simplex.postsolved(broken, presolve: pre, original: lp, seconds: 0, warnings: [])
        #expect(kept.status == .numericalFailure("the basis could not be factored"), "\(kept.status)")
        #expect(kept.primalRay == nil)

        // The whole solve, on the model where the rule itself withdraws the engine's claim.
        let thin = Self.thinWithAnEmptyImprovingColumn()
        #expect(Self.isFeasible(thin, [0, 0, 0]))
        #expect(Self.isATrueRay(thin, [0, 0, 1]))
        #expect(thin.rayCheck([0, 0, 1]) == nil)
        #expect(thin.rayCheck([1, 1000, 0]) == 0)
        for presolve in [true, false] {
            let answer = try await Simplex(method, presolve: presolve).solve(thin)
            if presolve {
                #expect(answer.status == .unbounded, "\(answer.status)")
                #expect(answer.primalRay == [0, 0, 1], "\(String(describing: answer.primalRay))")
            } else {
                // Without presolve the column is the engine's own, and its claim is one of
                // the two answers §4.1 allows.
                #expect(Self.isTheClaimOrItsWithdrawal(answer.status), "\(answer.status)")
            }
        }
    }

    // MARK: - The public answers (STB-01.5)

    /// The step's check (row STB-01.5), at the public answer. The 20 generated models are
    /// unbounded by construction (`unbounded_of_appended_column`, `familyEntry_fits` in
    /// section M6 of `verification/lean/RayCheck.lean`). With either method, and with presolve
    /// on and off, `Simplex.solve` answers `.unbounded` with the certificate of §4.1: a ray
    /// that passes `rayCheck` on the problem as given, the one the caller handed in, before
    /// presolve and before scaling, and a point within that problem's bounds and rows. No
    /// objective, no bound and no dual ray come with it.
    @Test(arguments: bothMethods)
    func publicUnboundedAnswersCarryACheckedRay(_ method: Simplex.Method) async throws {
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            for presolve in [true, false] {
                let label = "model \(k), presolve \(presolve)"
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
                guard let ray = analysis.primalRay else {
                    Issue.record("\(label): no ray")
                    continue
                }
                #expect(lp.rayCheck(ray) == nil, "\(label): excess \(String(describing: lp.rayCheck(ray)))")
                #expect(Self.isARayUpToRounding(lp, ray), "\(label): ray \(ray)")
                if let point = analysis.primal {
                    #expect(Self.isFeasible(lp, point, within: 1e-7), "\(label): point \(point)")
                } else {
                    Issue.record("\(label): no point")
                }
                #expect(analysis.objectiveValue == nil && analysis.bound == nil, "\(label)")
                #expect(analysis.dualRay == nil, "\(label)")
            }
        }
    }

    /// What makes the half of that check with presolve say something. Presolve leaves a
    /// smaller problem of some of the 20 models, whose ray the engine's is mapped back to, and
    /// leaves nothing of one, where the answer's ray is presolve's own, along the appended
    /// column (§4.1: "a proof that presolve holds by itself").
    @Test func presolveChangesSomeOfTheFamily() {
        let runs = Self.family.map { Presolve.run($0.lp, mode: .full) }
        #expect(runs.contains { run in
            if case .reduced = run.outcome { return run.reduced.m < run.original.m || run.reduced.n < run.original.n }
            return false
        })
        #expect(runs.contains { run in
            if case .solved = run.outcome { return run.unboundedColumn == run.original.n - 1 }
            return false
        })
    }

    /// min −x − y with x − y ≤ 1, −x + y ≤ 2 and x, y ≥ 0, unbounded along (1, 1) from (0, 0),
    /// nine times, each with one thing more that one rule of presolve takes away: a column,
    /// a row, or one side of a row (`smaller` false). Each with a feasible point and its
    /// exact ray. In one of them the removed column comes before the two that move, so that
    /// a ray's entries have to be put back in their own columns (mutant P2 of the step:
    /// `handoff/redgreen-stb01/stb01.5-mutants.before.tsv`, where it survives).
    static let reducedByOneRule:
        [(name: String, rule: Presolve.Options.Rules, smaller: Bool, lp: CompiledLP, point: [Double], ray: [Double])] = [
            ("a fixed column", .fixedColumns, true, withAFixedColumn(), [0, 0, 3], [1, 1, 0]),
            // z fixed at 3 (cost 2) as the first column: min 2z − x − y with z + x − y ≤ 4 and
            // −x + y ≤ 2. What is left has x and y as its columns 0 and 1, which are the
            // columns 1 and 2 of the model as given.
            (
                "a fixed column that comes first", .fixedColumns, true,
                denseLP(
                    c: [2, -1, -1], rows: [[1, 1, -1], [0, -1, 1]], rl: [-inf, -inf], ru: [4, 2], xl: [3, 0, 0],
                    xu: [3, inf, inf]), [3, 0, 0], [0, 1, 1]
            ),
            ("a singleton row", .singletonRows, true, withASingletonRow(), [0, 0], [1, 1]),
            // The same with x free as given: the row x ≥ −7 makes the bound that a ray of what
            // is left is judged by (`impliedLower_of_singleton_row`).
            (
                "a singleton row that makes a bound", .singletonRows, true,
                denseLP(
                    c: [-1, -1], rows: [[1, -1], [-1, 1], [1, 0]], rl: [-inf, -inf, -7], ru: [1, 2, inf],
                    xl: [-inf, 0], xu: [inf, inf]), [0, 0], [1, 1]
            ),
            // A row with no entry: −1 ≤ 0 ≤ 5.
            (
                "an empty row", .emptyRows, true,
                denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1], [0, 0]], rl: [-inf, -inf, -1], ru: [1, 2, 5]), [0, 0],
                [1, 1]
            ),
            // w ≥ 0 with a cost of 2, in no row: it goes to its bound and is removed.
            (
                "an empty column", .emptyColumns, true,
                denseLP(c: [-1, -1, 2], rows: [[1, -1, 0], [-1, 1, 0]], rl: [-inf, -inf], ru: [1, 2]), [0, 0, 0],
                [1, 1, 0]
            ),
            // x + y ≥ −3, which the bounds x, y ≥ 0 imply (rule P2).
            (
                "a redundant row", .redundantRows, true,
                denseLP(c: [-1, -1], rows: [[1, -1], [-1, 1], [1, 1]], rl: [-inf, -inf, -3], ru: [1, 2, inf]), [0, 0],
                [1, 1]
            ),
            // −1 ≤ w + v ≤ 5 with w, v in [0, 4]: the lower side is implied and relaxed, the
            // upper side stays (rule P2).
            (
                "a redundant side", .redundantRows, false,
                denseLP(
                    c: [-1, -1, 0, 0], rows: [[1, -1, 0, 0], [-1, 1, 0, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -1],
                    ru: [1, 2, 5], xu: [inf, inf, 4, 4]), [0, 0, 0, 0], [1, 1, 0, 0]
            ),
            // w + v ≤ 0 with w, v ≥ 0: forcing at its upper side, the row goes and w and v with
            // it, fixed at 0 (rule P3).
            (
                "a forcing row", .forcingRows, true,
                denseLP(
                    c: [-1, -1, 0, 0], rows: [[1, -1, 0, 0], [-1, 1, 0, 0], [0, 0, 1, 1]], rl: [-inf, -inf, -inf],
                    ru: [1, 2, 0]), [0, 0, 0, 0], [1, 1, 0, 0]
            ),
        ]

    /// An exact ray of what presolve leaves, with 0 in every removed column, is an exact ray
    /// of the problem as given (`exactRay_of_reduced` in section M of
    /// `verification/lean/RayCheck.lean`), whichever rule made the reduction: a removed column
    /// does not move, and a removed row or side asks nothing that the bounds left do not ask
    /// (`implied_of_empty_row`, `impliedLower_of_singleton_row`, `impliedUpper_of_singleton_row`,
    /// `impliedLower_of_finite_least_activity`, `implied_of_removed_columns`). On a model for
    /// each rule the public answer is `.unbounded` with a ray that is one of the model as
    /// given, presolve on and off.
    @Test(arguments: bothMethods)
    func aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven(_ method: Simplex.Method) async throws {
        for (name, rule, smaller, lp, point, exact) in Self.reducedByOneRule {
            let pre = Presolve.run(lp, mode: .full)
            // What makes the model say something: the rule fires on it.
            #expect(pre.statistics.fired(rule) >= 1, "\(name)")
            #expect(
                (pre.reduced.m < lp.m || pre.reduced.n < lp.n) == smaller,
                "\(name): \(pre.reduced.m) × \(pre.reduced.n)")
            #expect(pre.unboundedColumn == nil, "\(name)")
            #expect(Self.isFeasible(lp, point), "\(name)")
            #expect(Self.isATrueRay(lp, exact), "\(name)")
            let kept = Set(pre.columnOrigin.map { Int($0) })
            // The exact ray, restricted to what presolve leaves and put back, is itself.
            #expect(pre.expandPrimalRay(pre.reducePrimal(exact)) == exact, "\(name)")
            #expect(Self.isATrueRay(pre.reduced, pre.reducePrimal(exact)), "\(name)")
            for presolve in [true, false] {
                let label = "\(name), presolve \(presolve)"
                let analysis = try await Simplex(method, presolve: presolve).solve(lp)
                Self.theAnswerIsUnboundedWithARayThatHolds(analysis, lp, label)
                if presolve, let ray = analysis.primalRay, ray.count == lp.n {
                    for j in 0..<lp.n where !kept.contains(j) { #expect(ray[j] == 0, "\(label): column \(j)") }
                }
            }
        }
    }

    /// A forcing row carries no ray (`forcing_upper_no_ray`): with w, v ≥ 0 and w + v ≤ 0 no
    /// direction that moves w or v is a ray of the problem as given, so that fixing the two
    /// columns and putting 0 back for them loses none. A statement about the model, read by
    /// `rayCheck` and by the test's own measure; presolve and the engine have no part in it
    /// (theirs is `aRayOfWhatPresolveLeavesIsARayOfTheProblemAsGiven`).
    @Test func aForcingRowCarriesNoRay() throws {
        let lp = try #require(Self.reducedByOneRule.first { $0.name == "a forcing row" }).lp
        #expect(Self.isATrueRay(lp, [1, 1, 0, 0]))
        #expect(lp.rayCheck([1, 1, 0, 0]) == nil)
        for moved in [[1, 1, 1, 0], [1, 1, 0, 1], [1, 1, 1, -1], [1, 1, -1, 1], [0, 0, 1, 0]] as [[Double]] {
            #expect(!Self.isATrueRay(lp, moved), "direction \(moved)")
            #expect(lp.rayCheck(moved) != nil, "direction \(moved)")
        }
    }

    /// The model behind a singleton row (section M7 of `verification/lean/RayCheck.lean`):
    /// min −x with x, y ≥ 0, the row `k·y ≥ 0` and the row `e·x + y = 1`. Bounded: the optimum
    /// is −1/e, at (1/e, 0) (`m7a_optimum`). Presolve removes the first row, which says what
    /// the bound of y says already.
    static func behindASingletonRow(_ e: Double, _ k: Double) -> CompiledLP {
        denseLP(c: [-1, 0], rows: [[0, k], [e, 1]], rl: [0, 1], ru: [inf, 1])
    }

    /// The rule of §4.1 has a tolerance, and with it the verdict on what presolve leaves is
    /// not the verdict on the problem as given (`m5e_toleranced_rule_does_not_carry_over`).
    /// P6 of section M5: the direction (1, −5e-8), along which y crosses its bound, is no ray
    /// of either problem (`m5d_hypotheses_of_m2`). On what presolve leaves the crossing is
    /// within the tolerance and the direction passes (`m5b_passes_reduced`); on the problem as
    /// given the removed row `1e4·y ≥ 0` reads it as a fall of 5e-4 and refuses
    /// (`m5c_fails_given`). With no tolerance both refuse it, as `exactRay_of_reduced` says.
    @Test func theRuleDoesNotCarryOverFromWhatPresolveLeaves() throws {
        let lp = Self.behindASingletonRow(5e-8, 1e4)
        let pre = Presolve.run(lp, mode: .full)
        #expect(pre.statistics.fired(.singletonRows) == 1)
        #expect(pre.reduced.m == 1 && pre.reduced.n == 2)
        let direction = [1, -5e-8]
        #expect(!Self.isATrueRay(lp, direction) && !Self.isATrueRay(pre.reduced, direction))
        #expect(pre.reduced.rayCheck(direction) == nil)
        let excess = try #require(lp.rayCheck(pre.expandPrimalRay(direction)))
        #expect(abs(excess - 5e-4) <= 1e-15, "excess \(excess)")
        #expect(pre.reduced.rayCheck(direction, tolerance: 0) != nil)
        #expect(lp.rayCheck(direction, tolerance: 0) != nil)
    }

    /// What the title of §4.1 asks of a public answer: an "unbounded" comes with a ray that
    /// passes `rayCheck` on the problem as given.
    static func anUnboundedAnswerCarriesARayThatHoldsAsGiven(
        _ analysis: SimplexAnalysis, _ lp: CompiledLP, _ label: String
    ) {
        guard analysis.status == .unbounded else { return }
        guard let ray = analysis.primalRay else {
            Issue.record("\(label): unbounded, and no ray")
            return
        }
        #expect(lp.rayCheck(ray) == nil, "\(label): ray \(ray), excess \(String(describing: lp.rayCheck(ray)))")
    }

    static func theAnswerIsTheOptimum(_ analysis: SimplexAnalysis, _ optimum: Double, _ label: String) {
        #expect(analysis.status == .optimal, "\(label): \(analysis.status)")
        let objective = analysis.objectiveValue ?? .nan
        #expect(abs(objective - optimum) <= 1e-6 * abs(optimum), "\(label): objective \(objective)")
    }

    /// Finding F5 of STB-01, found by this step (`m7h_instance_below_the_floor`): a claim is
    /// checked on what presolve leaves (§4.1: "in a whole solve … the presolved problem"),
    /// and the ray the caller receives is not checked on the problem as given.
    ///
    /// `behindASingletonRow(5e-13, 1e8)` has the optimum −2e12. With the default scaling the
    /// engine finds it, presolve on and off. With scaling off and presolve off it finds it as
    /// well: the row `1e8·y ≥ 0` is the engine's own, its entry in the entering column is
    /// 5e-5, and it stops the step. With scaling off and presolve on that row is gone and the
    /// one entry left, 5e-13, is below the floor of 1e-12 under which the ratio test reads no
    /// entry (`max(pivot·‖α‖∞, 1e-12)`; ten times the pivot tolerance, as the second pass of
    /// §4.1 has it, does not move that floor). The engine claims "unbounded" along
    /// (1, −5e-13), and the check on what presolve left passes it: y crosses its bound within
    /// the tolerance (`m7b_passes_reduced`; the blind spot of findings F2 and F3). The answer
    /// is `.unbounded` with a ray that `rayCheck` refuses on the problem as given, by 5e-5 in
    /// the removed row (`m7c_fails_given`): the check the engine would have made with the row
    /// in hand, which no one makes for the caller. The answer was `.unbounded` before STB-01
    /// too; the check does not catch it.
    @Test(arguments: bothMethods)
    func findingF5APublicRayIsNotCheckedOnTheProblemAsGiven(_ method: Simplex.Method) async throws {
        let lp = Self.behindASingletonRow(5e-13, 1e8)
        #expect(Self.isFeasible(lp, [2e12, 0]) && Self.isFeasible(lp, [0, 1]))
        #expect(!Self.isATrueRay(lp, [1, -5e-13]))
        for presolve in [true, false] {
            let solved = try await Simplex(method, presolve: presolve).solve(lp)
            Self.theAnswerIsTheOptimum(solved, -2e12, "default scaling, presolve \(presolve)")
        }
        let whole = try await Simplex(method, presolve: false, scaling: .none).solve(lp)
        Self.theAnswerIsTheOptimum(whole, -2e12, "no scaling, no presolve")

        let answer = try await Simplex(method, presolve: true, scaling: .none).solve(lp)
        // The optimum, the claim or its withdrawal: nothing else is an answer to this model.
        if answer.status == .optimal {
            Self.theAnswerIsTheOptimum(answer, -2e12, "no scaling, presolve")
        } else {
            #expect(Self.isTheClaimOrItsWithdrawal(answer.status), "\(answer.status)")
        }
        withKnownIssue("STB-01 finding F5 (m7h_instance_below_the_floor): the public ray is not checked on the problem as given") {
            Self.anUnboundedAnswerCarriesARayThatHoldsAsGiven(answer, lp, "\(method), no scaling, presolve")
        }
    }

    /// Findings F2 and F3 of STB-01 at the engine (`c2_unsound`, `e1_row_unsound`; here
    /// `m7g_reduced_optimum`, `m7a_optimum` and `m7b_passes_reduced`): until this step they
    /// were shown on directions handed to `rayCheck`. min −x with x, y ≥ 0 and
    /// `5e-13·x + y = 1` has the optimum −2e12. With scaling off the entry is below the floor
    /// of 1e-12 under which the ratio test reads no entry, nothing stops the step, and the
    /// engine claims "unbounded" along (1, −5e-13); y crosses its bound within the tolerance,
    /// the check passes the direction, and the answer is `.unbounded`, presolve on and off.
    /// With the default scaling the answer is the optimum.
    @Test(arguments: bothMethods)
    func findingF2AToleratedCrossingIsAnEnginesOwnClaim(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [-1, 0], rows: [[5e-13, 1]], rl: [1], ru: [1])
        #expect(Self.isFeasible(lp, [2e12, 0]))
        #expect(!Self.isATrueRay(lp, [1, -5e-13]))
        #expect(lp.rayCheck([1, -5e-13]) == nil)
        for presolve in [true, false] {
            let solved = try await Simplex(method, presolve: presolve).solve(lp)
            Self.theAnswerIsTheOptimum(solved, -2e12, "default scaling, presolve \(presolve)")
            let answer = try await Simplex(method, presolve: presolve, scaling: .none).solve(lp)
            withKnownIssue("STB-01 findings F2 and F3 at the engine (m7b_passes_reduced): a direction that crosses a bound within the tolerance is verified") {
                Self.theAnswerIsNotUnbounded(answer.status, "\(method), no scaling, presolve \(presolve)")
            }
        }
    }

    // MARK: - After the closing review of the group

    /// Review finding 7. The measures these tests judge by refuse what is no number and what
    /// has another length, and read a bound as `rayCheck` does: one that is not the missing
    /// one counts as present.
    @Test func theTestsOwnMeasuresRefuseWhatIsNoNumber() {
        // x ≥ 0, y free, min −y with the row y ≥ −5: a ray is (0, 1).
        let lp = Self.oneFreeColumn()
        #expect(Self.isATrueRay(lp, [0, 1]) && Self.isARayUpToRounding(lp, [0, 1]))
        for ray in [[0, .nan], [.nan, 1], [0, .infinity], [0], [0, 1, 0], []] as [[Double]] {
            #expect(!Self.isATrueRay(lp, ray), "ray \(ray)")
            #expect(!Self.isARayUpToRounding(lp, ray), "ray \(ray)")
            #expect(lp.rayCheck(ray) != nil, "ray \(ray)")
        }
        #expect(Self.isFeasible(lp, [0, 0]))
        for point in [[.nan, 0], [0, .nan], [0, .infinity], [0], [0, 0, 0]] as [[Double]] {
            #expect(!Self.isFeasible(lp, point), "point \(point)")
        }
        // A bound that is not a number is a bound: the direction (−1, 1) crosses it.
        let odd = lp.withColumnBounds(xl: [.nan, -.infinity], xu: [.infinity, .infinity])
        #expect(!Self.isATrueRay(odd, [-1, 1]) && !Self.isARayUpToRounding(odd, [-1, 1]))
        #expect(odd.rayCheck([-1, 1]) != nil)
    }

    /// Review finding 2. A presolve that runs hands on a problem that carries no scale
    /// factors, whatever it removes, and also when it removes nothing: the engine of a whole
    /// solve then keeps the problem that arrived as its problem before scaling, and the
    /// answer is in that problem's own space. Only with the presolve off does a problem that
    /// arrived scaled reach the engine with its factors (`ScaledInputTests`).
    @Test func aPresolveThatRunsHandsOnAProblemWithoutFactors() {
        let arrived = Scaler.scale(Self.tied(cost: 1, ratio: 1024), mode: .geometricEquilibration)
        #expect(arrived.scaling != nil)
        let ran = Presolve.run(arrived, mode: .full)
        #expect(ran.isIdentityMapping)
        #expect(ran.reduced.m == arrived.m && ran.reduced.n == arrived.n)
        #expect(ran.reduced.scaling == nil)
        #expect(ran.reduced.a == arrived.a && ran.reduced.c == arrived.c)
        let off = Presolve.run(arrived, mode: .off)
        #expect(off.reduced.scaling != nil)

        let strategy = Simplex(.dual)
        let kept = strategy.engine(
            on: Scaler.scale(ran.reduced, mode: strategy.scaling), given: ran.reduced, context: SolveContext(),
            sink: nil
        ).given
        #expect(kept == ran.reduced)
        let none = strategy.engine(
            on: Scaler.scale(off.reduced, mode: strategy.scaling), given: off.reduced, context: SolveContext(),
            sink: nil
        ).given
        #expect(none == nil)
    }

    /// x free, z ≥ 0, min −z, with the rows x ≥ 1, x ≤ 1 − 1.5e-6 and z ≥ 0 (P8 of section M10
    /// of `verification/lean/RayCheck.lean`): no x meets the first two rows, which are 1.5e-6
    /// apart, fifteen primal tolerances (`m10a_no_feasible_point`).
    static func rowsThatCrossByLittle() -> CompiledLP {
        denseLP(
            c: [0, -1], rows: [[1, 0], [1, 0], [0, 1]], rl: [1, -inf, 0], ru: [inf, 1 - 1.5e-6, inf],
            xl: [-inf, 0], xu: [inf, inf])
    }

    /// Finding F4 of STB-01 by another way, found by the closing review of the group
    /// (finding 1), with the default scaling: a claim made on perturbed bounds. The primal
    /// method relaxes the bounds of its basic variables by up to 1e-6·(1 + |bound|) when the
    /// strategy asks for a perturbation (or after a stall), a claim of "unbounded" leaves the
    /// run without the clean-up that an "optimal" gets, and the run's end puts the true bounds
    /// back and calls the point feasible. On `rowsThatCrossByLittle`, which has no feasible
    /// point (`m10a_no_feasible_point`, `m10d_not_unbounded`), the answer with
    /// `perturbation: .always` is `.unbounded` with the point (1, 0), which leaves the second
    /// row by 1.5e-6 (`m10c_the_point_is_outside`), and a ray that is a true one and passes
    /// (`m10b_the_ray_holds`); without a perturbation the answer is `.infeasible`. Both
    /// methods, presolve on and off. Older than the group; §4.1's "from a primal feasible
    /// vertex" did not hold of such a run. Since the review of STB-07 (finding 1) the engine's
    /// `drive` decides an "unbounded" concluded on perturbed or shifted bounds again on the
    /// true bounds when its point is outside them (`shifted_ray_proves_unbounded_iff_feasible`
    /// in `verification/lean/BoundShiftUnbounded.lean`), and the answer is no longer `.unbounded`:
    /// the known issue is gone and the assertion runs as it is.
    @Test(arguments: bothMethods)
    func findingF4AClaimMadeOnPerturbedBoundsHasNoFeasiblePoint(_ method: Simplex.Method) async throws {
        let lp = Self.rowsThatCrossByLittle()
        #expect(lp.rayCheck([0, 1]) == nil && Self.isATrueRay(lp, [0, 1]))
        #expect(abs(Self.worstViolation(lp, [1, 0]) - 1.5e-6) < 1e-12)
        for presolve in [true, false] {
            for quiet in [Simplex.Perturbation.off, .onStall] {
                let plain = try await Simplex(method, perturbation: quiet, presolve: presolve).solve(lp)
                #expect(plain.status == .infeasible, "\(quiet), presolve \(presolve): \(plain.status)")
            }
            let answer = try await Simplex(method, perturbation: .always, presolve: presolve).solve(lp)
            Self.theAnswerIsNotUnbounded(answer.status, "\(method), perturbation always, presolve \(presolve)")
        }
    }

    /// The other side of that finding: where a model is unbounded, a perturbation costs the
    /// answer nothing. On the 20 models with the perturbation on from the first iteration,
    /// every public answer is `.unbounded` with a ray that passes on the problem as given and
    /// a point within that problem's bounds and rows.
    @Test(arguments: bothMethods)
    func withAPerturbationTheFamilysAnswersKeepTheirPoint(_ method: Simplex.Method) async throws {
        for (k, member) in Self.family.enumerated() {
            let lp = member.lp
            for presolve in [true, false] {
                let label = "model \(k), presolve \(presolve)"
                let analysis = try await Simplex(method, perturbation: .always, presolve: presolve).solve(lp)
                #expect(analysis.status == .unbounded, "\(label): \(analysis.status)")
                let ray = analysis.primalRay ?? []
                #expect(lp.rayCheck(ray) == nil, "\(label): excess \(String(describing: lp.rayCheck(ray)))")
                #expect(Self.isFeasible(lp, analysis.primal ?? [], within: 1e-7), "\(label)")
            }
        }
    }

    static func theTwoAnswersAgree(_ one: SolveStatus, _ other: SolveStatus, _ label: String) {
        #expect(one == other, "\(label): \(one) with presolve, \(other) without")
    }

    /// Finding F1 of STB-01 at presolve's own proof, found by the closing review of the group
    /// (finding 5), with the default settings. An empty column that improves forever makes a
    /// feasible problem unbounded however thin the fall (`unbounded_of_empty_falling_column`),
    /// and presolve compares the cost with 0: on `min −1e-9·z`, z ≥ 0, alone or beside
    /// `min x` with `x + y ≥ 1`, the answer with presolve is `.unbounded` along z, which is
    /// right. Its ray, an exact one, is refused by the rule of §4.1, whose objective test asks
    /// for a fall beyond τ (`thin_empty_column_is_refused`, `m11_thin_empty_column`):
    /// presolve's proof does not pass through `rayCheck`, and this public "unbounded" carries
    /// a ray that fails it. Without presolve the column is the engine's, its reduced cost of
    /// −1e-9 is within the dual tolerance, and the answer is `.optimal` with the objective 0:
    /// presolve on and off give two statuses.
    @Test(arguments: bothMethods)
    func findingF1PresolvesOwnRayIsRefusedAndTheEngineDisagrees(_ method: Simplex.Method) async throws {
        let models: [(name: String, lp: CompiledLP, point: [Double], ray: [Double])] = [
            ("alone", denseLP(c: [-1e-9], rows: [], rl: [], ru: []), [0], [1]),
            (
                "beside a feasible rest", denseLP(c: [1, 0, -1e-9], rows: [[1, 1, 0]], rl: [1], ru: [inf]), [0, 1, 0],
                [0, 0, 1]
            ),
        ]
        for (name, lp, point, exact) in models {
            #expect(Self.isFeasible(lp, point), "\(name)")
            #expect(Self.isATrueRay(lp, exact), "\(name)")
            #expect(lp.rayCheck(exact) == 0, "\(name): \(String(describing: lp.rayCheck(exact)))")
            let with = try await Simplex(method, presolve: true).solve(lp)
            #expect(with.status == .unbounded, "\(name): \(with.status)")
            #expect(with.primalRay == exact, "\(name): \(String(describing: with.primalRay))")
            withKnownIssue("STB-01 finding F1 (thin_empty_column_is_refused): presolve's own ray, an exact one, fails the rule of §4.1") {
                Self.anUnboundedAnswerCarriesARayThatHoldsAsGiven(with, lp, "\(method), \(name)")
            }
            let without = try await Simplex(method, presolve: false).solve(lp)
            withKnownIssue("STB-01 finding F1 at presolve: a fall below the dual tolerance is unbounded to presolve and optimal to the engine") {
                Self.theTwoAnswersAgree(with.status, without.status, "\(method), \(name)")
            }
        }
    }
}
