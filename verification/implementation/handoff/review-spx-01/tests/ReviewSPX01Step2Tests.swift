import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Review of step SPX-01.2 (the pin of the pivot sequence on 13 netlib instances).

/// What should hold and does not: one bare failing test for each finding.
@Suite struct ReviewSPX01Step2FindingTests {
    /// Finding 1 (medium). The docs of `strategy` and of `pins` say that everything that
    /// chooses a pivot is named, "so that a later default cannot move a sequence that is
    /// pinned". Two parameters of `Simplex.init` with a default are not: the tolerances and
    /// the solve error up to which a conclusion keeps its factors. Both choose pivots of these
    /// runs (`theOptionsLeftToTheirDefaultsChoosePivotsOfThePinnedRuns`).
    @Test(arguments: ["tolerances:", "rebuildSolveErrorTolerance:"])
    func theStrategyOfThePinsNamesEveryOptionThatChoosesAPivot(_ option: String) throws {
        let source = try Self.groupsTests()
        let from = source.range(of: "static func strategy(")?.lowerBound ?? source.startIndex
        let rest = source[from...]
        let body = rest[..<(rest.range(of: "\n    }")?.upperBound ?? rest.endIndex)]
        #expect(body.contains("Simplex("))
        #expect(body.contains(option), "`strategy` leaves \(option) to its default")
    }

    static func groupsTests() throws -> String {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("DualLoopTests.swift")
        return try String(contentsOf: file, encoding: .utf8)
    }

    /// Finding 3 (low). The literals hold the last bits of Accelerate's `dgetrf`, `dgetrs` and
    /// vDSP on the machine they were read on (`aLastBitMovesThePins`). The doc of the pins
    /// lists what the engine sees and what chooses the pivots, and does not say so: a literal
    /// that moves with another processor or system reads there like a defect of the loop.
    @Test func theDocOfThePinsSaysThatTheyAreOneMachinesRounding() throws {
        let source = try Self.groupsTests()
        let end = source.range(of: "static let pins:")?.lowerBound ?? source.endIndex
        let from = source[..<end].range(of: "/// The trace hashes of the 13 netlib instances", options: .backwards)?.lowerBound
        let doc = String(source[(from ?? source.startIndex)..<end])
        #expect(from != nil)
        #expect(doc.contains("Accelerate"), "the doc of `pins` does not name the library its last bits come from")
    }

    /// Finding 2 (low). A run pinned as `.dual` should make its pivots in the dual loop. On
    /// blend, sc105, sc50a and sc50b the all-logical basis is primal feasible and not dual
    /// feasible, and `runDualFromAnyStart` hands the start to the primal method before the
    /// first pivot. Those four literals are the primal ones a second time.
    @Test(arguments: NetlibFixtures.names)
    func everyRunPinnedAsDualEntersTheDualLoop(_ name: String) async throws {
        let entered = try await ReviewSPX01Step2ConfirmationTests.entersTheDualLoop(NetlibFixtures.load(name))
        #expect(entered, "\(name): the run of `.dual` is a run of the primal loop")
    }
}

/// What was checked and holds.
@Suite struct ReviewSPX01Step2ConfirmationTests {
    /// Whether a run of `.dual` from the all-logical basis enters `runDual`. Without a cutoff a
    /// run waits for the dual method's start (`dualStartPending`) until `runDual` is entered
    /// outside the boxes of phase 1; inside them the run counts phase-1 iterations.
    static func entersTheDualLoop(_ lp: CompiledLP) async throws -> Bool {
        var engine = DualLoopTests.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        return !engine.dualStartPending || outcome.phase1Iterations > 0
    }

    static let primalInDisguise: Set<String> = ["blend", "sc105", "sc50a", "sc50b"]
    static let dualNames = NetlibFixtures.names.filter { !primalInDisguise.contains($0) }

    /// Why four pairs of literals are equal: at the all-logical basis no bound is violated
    /// and a reduced cost is wrong, so the start needs no phase 1 and goes to the primal method. On the
    /// other nine the start is dual feasible or primal infeasible.
    @Test(arguments: NetlibFixtures.names)
    func theStartDecidesWhichLoopADualRunUses(_ name: String) async throws {
        var engine = DualLoopTests.strategy(.dual).makeEngine(for: try NetlibFixtures.load(name), context: SolveContext())
        engine.prepare(.none)
        if !engine.hasFactor { try engine.refactorize() }
        engine.computePrimals()
        await engine.computeDualsAsync()
        let restored = engine.restoreDualFeasibilityByFlipping()
        if restored.flipped { engine.computePrimals() }
        let toThePrimal = restored.remaining > engine.tol.dualFeasibility && engine.primalInfeasibility().max == 0
        #expect(toThePrimal == Self.primalInDisguise.contains(name))
    }

    /// The 26 literals hold 22 sequences: 13 of the primal loop and 9 of the dual loop.
    @Test func thePinsHoldTwentyTwoSequences() {
        #expect(Set(DualLoopTests.pins.map(\.hash)).count == 22)
        let primal = DualLoopTests.pins.filter { $0.method == .primal }.map(\.hash)
        #expect(Set(primal).count == 13)
        let own = DualLoopTests.pins.filter { $0.method == .dual && !primal.contains($0.hash) }.map(\.name)
        #expect(Set(own) == Set(Self.dualNames))
    }

    /// The hash does not depend on the thread count of the context, which `traced` leaves at
    /// the machine's processor count: `makeEngine` gives the engine no concurrency budget, and
    /// without one no loop runs in parallel.
    @Test(arguments: ["afiro", "israel", "share2b"])
    func theThreadCountDoesNotMoveThePins(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        for pin in DualLoopTests.pins where pin.name == name {
            for threads in [1, 2, 16] {
                var context = SolveContext()
                context.threads = threads
                var engine = DualLoopTests.strategy(pin.method).makeEngine(for: lp, context: context)
                #expect(engine.threads == threads && engine.budget == nil && engine.kernelProvider == nil)
                var gate = WorkGate(deadline: .none)
                _ = try await engine.run(method: pin.method, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
                let hash = engine.pivotTraceHash
                #expect(hash == pin.hash, "\(pin.method), \(threads) threads")
            }
        }
    }

    /// Behind finding 1: the two options `strategy` leaves to their defaults are not idle in
    /// these runs. A drop tolerance of 1e-12 in place of 1e-14, and a solve-error tolerance
    /// that keeps no factors, each move the sequence of adlittle and that of israel. (The
    /// feasibility, pivot and Harris tolerances a decade or two away move none of the 26.)
    @Test(arguments: ["adlittle", "israel"])
    func theOptionsLeftToTheirDefaultsChoosePivotsOfThePinnedRuns(_ name: String) async throws {
        let lp = try NetlibFixtures.load(name)
        let pinned = DualLoopTests.pins.first { $0.name == name && $0.method == .dual }?.hash
        var coarse = Tolerances.default
        coarse.dropZero = 1e-12
        let named = DualLoopTests.strategy(.dual)
        for (tolerances, solveError) in [(coarse, named.rebuildSolveErrorTolerance), (named.tolerances, -1.0)] {
            let strategy = Simplex(
                .dual, pricing: named.pricing, factorization: named.factorization, perturbation: named.perturbation,
                scaling: named.scaling, tolerances: tolerances, conclusion: named.conclusion,
                rebuildSolveErrorTolerance: solveError)
            var engine = strategy.makeEngine(for: lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            let outcome = try await engine.run(method: .dual, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
            let hash = engine.pivotTraceHash
            #expect(outcome.status == .optimal && hash != pinned, "drop \(tolerances.dropZero), solve error \(solveError)")
        }
    }

    /// Kills the mutant "the pivot is not folded when the factorization refuses the update",
    /// which the group's tests let through: none of the 26 runs meets a refused update.
    @Test func aRefusedUpdateIsFoldedToo() throws {
        var engine = DualLoopTests.strategy(.dual).makeEngine(for: try NetlibFixtures.load("afiro"), context: SolveContext())
        engine.prepare(.none)
        if !engine.hasFactor { try engine.refactorize() }
        for i in 0..<engine.m { engine.alpha[i] = 0 }
        let leaving = Int(engine.head[0])
        let taken = engine.exchange(q: 0, r: 0, leavingStatus: .atLower)
        let hash = engine.pivotTraceHash
        #expect(!taken && !engine.hasFactor)
        #expect(hash == SimplexEngine.foldPivot(0, entering: 0, leaving: leaving))
    }

    // MARK: - The ties the pins meet

    /// How a replay of the dual loop orders breakpoints of equal ratio, and which of equal
    /// magnitude and ratio the Harris pass takes.
    enum Ties { case lowerColumn, higherColumn, arrival }

    struct Replay {
        var hash: UInt64 = 0
        var tests = 0
        /// Ratio tests with two breakpoints of one ratio.
        var tied = 0
        /// Ratio tests with one more candidate of the entering one's magnitude and ratio.
        var enteringTied = 0
    }

    /// The dual run of step SPX-01.2 from the all-logical basis, transcribed with the order of
    /// ties as a parameter: phase 1 inside its boxes, then phase 2. What no pinned run meets is
    /// left out (Bland's rule, a pivot the two computations disagree on, a row without a usable
    /// pivot, perturbation, the clean-ups); that the hash is the pinned one says so.
    static func replay(_ lp: CompiledLP, _ ties: Ties, lastBits: Bool = false) async throws -> Replay {
        var engine = DualLoopTests.strategy(.dual).makeEngine(for: lp, context: SolveContext())
        var result = Replay()
        engine.prepare(.none)
        if !engine.hasFactor { try engine.refactorize() }
        engine.computePrimals()
        await engine.computeDualsAsync()
        let start = engine.restoreDualFeasibilityByFlipping()
        if start.flipped { engine.computePrimals() }
        if start.remaining > engine.tol.dualFeasibility {
            await engine.computeDualsAsync()
            engine.installPhaseOneBounds()
            try await loop(&engine, ties, lastBits, &result)
            await engine.computeDualsAsync()
            engine.removePhaseOneBounds()
            if engine.restoreDualFeasibilityByFlipping().flipped { engine.computePrimals() }
        }
        try await loop(&engine, ties, lastBits, &result)
        result.hash = engine.pivotTraceHash
        return result
    }

    static func loop(_ e: inout SimplexEngine, _ ties: Ties, _ lastBits: Bool, _ result: inout Replay) async throws {
        typealias Breakpoint = (column: Int32, entry: Double, ratio: Double, arrival: Int)
        let m = e.m
        let feasibility = e.tol.primalFeasibility
        var concluded = false
        var again = true
        var guardCount = 0
        while guardCount < 5_000 {
            guardCount += 1
            if again || e.factor.needsRefactor {
                // The entry of the loop, a full eta file, or the look before a conclusion.
                if e.factor.needsRefactor { try e.refactorize() }
                e.computePrimals()
                await e.computeDualsAsync()
                if e.restoreDualFeasibilityByFlipping().flipped { e.computePrimals() }
                again = false
            }
            var r = -1
            var bestScore = 0.0
            for k in 0..<m {
                let j = Int(e.head[k])
                let violation = max(e.lower[j] - e.x[j], e.x[j] - e.upper[j])
                if violation <= feasibility { continue }
                let score = violation * violation / e.dse[k]
                if score > bestScore {
                    bestScore = score
                    r = k
                }
            }
            if r < 0 {
                if e.factor.updatesSinceRefactor == 0 || concluded { return }
                concluded = true
                again = true
                continue
            }
            concluded = false

            let p = Int(e.head[r])
            let below = e.x[p] < e.lower[p]
            var gap = below ? e.lower[p] - e.x[p] : e.x[p] - e.upper[p]
            let s: Double = below ? -1 : 1
            await e.computePivotRow(r)
            var list: [Breakpoint] = []
            var rowMax = 0.0
            let columns = e.rowIsSparse ? e.rowTouched.map { Int($0) } : Array(0..<e.total)
            for j in columns where e.pos[j] < 0 {
                let entry = s * e.rowAlpha[j]
                rowMax = max(rowMax, abs(entry))
                switch e.status[j] {
                case .atLower where entry > 0: list.append((Int32(j), entry, max(e.d[j], 0) / entry, list.count))
                case .atUpper where entry < 0: list.append((Int32(j), entry, min(e.d[j], 0) / entry, list.count))
                case .free where entry != 0: list.append((Int32(j), entry, 0, list.count))
                default: break
                }
            }
            let floor = max(e.tol.pivot * rowMax, 1e-12)
            list.removeAll { abs($0.entry) <= floor }
            guard !list.isEmpty else { return }
            func first(_ a: Breakpoint, _ b: Breakpoint) -> Bool {
                if a.ratio != b.ratio { return a.ratio < b.ratio }
                switch ties {
                case .lowerColumn: return a.column < b.column
                case .higherColumn: return a.column > b.column
                case .arrival: return a.arrival < b.arrival
                }
            }
            list.sort(by: first)
            result.tests += 1
            if zip(list, list.dropFirst()).contains(where: { $0.ratio == $1.ratio }) { result.tied += 1 }
            var flips: [Int] = []
            while flips.count < list.count - 1 {
                let next = list[flips.count]
                let j = Int(next.column)
                let range = e.upper[j] - e.lower[j]
                guard e.status[j] != .free, range < .infinity else { break }
                let reduction = abs(next.entry) * range
                if gap - reduction <= feasibility { break }
                gap -= reduction
                flips.append(j)
            }
            let left = list[flips.count...]
            let bound = left.map { $0.ratio + e.tol.dualFeasibility / abs($0.entry) }.min() ?? .infinity
            var held = left[left.startIndex]
            var any = false
            for c in left where c.ratio <= bound {
                if !any || abs(c.entry) > abs(held.entry) || (abs(c.entry) == abs(held.entry) && first(c, held)) { held = c }
                any = true
            }
            if left.contains(where: { $0.column != held.column && abs($0.entry) == abs(held.entry) && $0.ratio == held.ratio }) {
                result.enteringTied += 1
            }
            let q = Int(held.column)
            e.ftranColumn(q)
            if lastBits {
                for i in 0..<m where e.alpha[i] != 0 && SimplexEngine.mix(UInt64(i ^ (e.iterations * 7 + 18))) & 1 == 1 {
                    e.alpha[i] = e.alpha[i].nextUp
                }
            }
            let alphaR = e.alpha[r]
            guard abs(alphaR) >= 1e-11, abs(alphaR - e.rowAlpha[q]) <= 1e-6 * (1 + abs(alphaR)) else { return }
            if !flips.isEmpty {
                for i in 0..<m { e.work[i] = 0 }
                for j in flips {
                    let delta = e.status[j] == .atLower ? e.upper[j] - e.lower[j] : e.lower[j] - e.upper[j]
                    if j < e.n { e.lp.a.axpy(column: j, delta, into: &e.work) } else { e.work[j - e.n] -= delta }
                    e.basisHash ^= e.upperToken(j)
                    e.status[j] = e.status[j] == .atLower ? .atUpper : .atLower
                    e.placeNonbasic(j)
                }
                e.factor.ftran(&e.work)
                for k in 0..<m { e.x[Int(e.head[k])] -= e.work[k] }
            }
            let target = below ? e.lower[p] : e.upper[p]
            let theta = (e.x[p] - target) / alphaR
            if theta != 0 {
                for i in 0..<m where e.alpha[i] != 0 { e.x[Int(e.head[i])] -= theta * e.alpha[i] }
                e.x[q] += theta
            }
            e.x[p] = target
            var weight = 0.0
            for i in 0..<m { weight += e.rho[i] * e.rho[i] }
            for i in 0..<m { e.tau[i] = e.rho[i] }
            e.factor.ftran(&e.tau)
            Vec.scaledAdd(1 / alphaR, e.alpha, plus: e.zeros, into: &e.work)
            Vec.multiply(e.work, e.tau, into: &e.tau)
            Vec.addScaled(-2, e.tau, to: &e.dse)
            Vec.multiply(e.work, e.work, into: &e.work)
            Vec.addScaled(weight, e.work, to: &e.dse)
            Vec.clip(e.dse, low: 1e-4, high: .greatestFiniteMagnitude, into: &e.dse)
            e.dse[r] = max(weight / (alphaR * alphaR), 1e-4)
            e.updateDuals(q: q, r: r, leaving: p)
            guard e.exchange(q: q, r: r, leavingStatus: below ? .atLower : .atUpper) else { return }
            e.iterations += 1
        }
    }

    /// The pins hold the order of ties against its reversal: replayed with the higher column
    /// first, seven of the nine sequences of the dual loop are others. With ties in the order
    /// of arrival, as before SPX-01.1, none is (known since the review of step 1): a pivot row
    /// lists its columns ascending in nearly every one of these ratio tests.
    @Test func reversedTiesMoveSevenOfTheNineDualPins() async throws {
        var reversed: Set<String> = []
        var byArrival: Set<String> = []
        for pin in DualLoopTests.pins where pin.method == .dual && Self.dualNames.contains(pin.name) {
            let lp = try NetlibFixtures.load(pin.name)
            let asPinned = try await Self.replay(lp, .lowerColumn)
            #expect(asPinned.hash == pin.hash, "\(pin.name): the replay is not the run")
            let other = try await Self.replay(lp, .higherColumn)
            let old = try await Self.replay(lp, .arrival)
            if other.hash != pin.hash { reversed.insert(pin.name) }
            if old.hash != pin.hash { byArrival.insert(pin.name) }
            print("REPLAY \(pin.name) tests \(asPinned.tests) tied \(asPinned.tied) entering tied \(asPinned.enteringTied)")
        }
        #expect(reversed == ["adlittle", "afiro", "beaconfd", "israel", "kb2", "share2b", "stocfor1"])
        #expect(byArrival.isEmpty, "\(byArrival)")
    }

    /// Behind finding 3: one unit in the last place on half the entries of each entering
    /// column, what another build of the same solve may give, leads to other pivots.
    @Test(arguments: ["afiro", "israel", "kb2", "share2b", "stocfor1"])
    func aLastBitMovesThePins(_ name: String) async throws {
        let pinned = DualLoopTests.pins.first { $0.name == name && $0.method == .dual }?.hash
        let other = try await Self.replay(NetlibFixtures.load(name), .lowerColumn, lastBits: true)
        #expect(other.tests > 0 && other.hash != pinned)
    }

    /// One LP twice in one process gives the pinned hash twice, also when other runs go on
    /// beside it (the tests of a suite run in parallel).
    @Test func thePinsRepeatWithinOneProcess() async throws {
        let few = DualLoopTests.pins.filter { ["afiro", "kb2", "stocfor1"].contains($0.name) }
        try await withThrowingTaskGroup(of: (UInt64, UInt64).self) { group in
            for _ in 0..<3 {
                for pin in few {
                    group.addTask {
                        let run = try await DualLoopTests.traced(NetlibFixtures.load(pin.name), pin.method)
                        return (run.hash, pin.hash)
                    }
                }
            }
            for try await (read, pinned) in group { #expect(read == pinned) }
        }
    }
}
