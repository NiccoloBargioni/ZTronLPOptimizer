// The default of `Presolve.Options.nearDuplicateColumns` since 2026-12-25, `.left` (specification
// v0.2 §13.17 item 106), through the interior point: the seeded family of near multiples of a
// column as a test that stays. `DefaultLeavesNearMultiplesTests` of the simplex target says what
// the family is and what the two readings are; the recipe is copied from there, number for number.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport
@testable import ZTronLPCore
@testable import ZTronLPInteriorPoint

@Suite struct DefaultLeavesNearMultiplesInteriorPointTests {
    /// Problem `seed` of `SeededNearMultiples.problem(_:)` of the simplex target's tests: one
    /// column and 2 to 12 near multiples of it in 2 to 5 equations, with the point the sides were
    /// written from.
    static func problem(_ seed: UInt64) -> (lp: CompiledLP, point: [Double]) {
        var rng = SeededGenerator(seed: 15_100 + seed)
        let m = rng.integer(in: 2...5)
        let count = rng.integer(in: 2...12)
        let twin = (0..<m).map { _ in rng.uniform(in: 0.25...4) * (rng.chance(0.5) ? 1 : -1) }
        var rows = twin.map { [$0] }
        var c = [1.0]
        var xl = [0.0]
        var xu = [Double.infinity]
        var x = [rng.uniform(in: 0...50)]
        for _ in 0..<count {
            let ratio = [1, 2, 0.5, -1, -3][rng.integer(in: 0...4)]
            for i in 0..<m {
                let off = i == 0 ? 0 : rng.uniform(in: 2e-11...9e-11) * (rng.chance(0.5) ? 1 : -1)
                rows[i].append(ratio * twin[i] * (1 + off))
            }
            let range = 10 * [1, 3, 10, 30, 100, 200][rng.integer(in: 0...5)]
            let isMerged = rng.chance(0.4)
            c.append(isMerged ? ratio : ratio + (ratio > 0 ? 1 : -1))
            xl.append(isMerged && rng.chance(0.5) ? -Double(range) : 0)
            xu.append(Double(range))
            x.append(rng.uniform(in: 0...1) * Double(range))
        }
        let sides = rows.map { row in zip(row, x).reduce(0) { $0 + $1.0 * $1.1 } }
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() { for (j, value) in row.enumerated() where value != 0 { entries.append((i, j, value)) } }
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: c.count, entries), c: c, xl: xl, xu: xu, rl: sides, ru: sides)
        return (lp, x)
    }

    static func word(_ status: SolveStatus) -> String {
        String("\(status)".prefix { $0 != "(" })
    }

    /// `nil` where two answers of one problem have the same word and, both optimal, objectives
    /// within `tolerance` of the larger of 1 and the second one's.
    static func apart(_ a: InteriorPointAnalysis, _ b: InteriorPointAnalysis, tolerance: Double) -> String? {
        let first = word(a.status), second = word(b.status)
        guard first == second else { return "\(first) against \(second)" }
        guard first == "optimal", let x = a.objectiveValue, let y = b.objectiveValue else { return nil }
        return Swift.abs(x - y) <= tolerance * Swift.max(1, Swift.abs(y)) ? nil : "\(x) against \(y)"
    }

    /// How far `value` is above the objective of the point the problem was written from, in
    /// units of the larger of 1 and that objective's size; negative below it (what an excess of
    /// a few millionths says on this family: `SeededNearMultiples.excess`, simplex target).
    static func excess(_ value: Double, _ lp: CompiledLP, _ point: [Double]) -> Double {
        let planted = lp.objective(at: point)
        return (value - planted) / Swift.max(1, Swift.abs(planted))
    }

    /// The 400 problems through the interior point, three ways. By the default each answer is
    /// the one without presolve (the same word and, where that is "optimal", the same objective;
    /// to the digit when this was measured, and the test allows 1e-9 of it and three problems);
    /// it ends 21 of them in a numerical failure, as without presolve, where it ends 6 behind
    /// the other reading (16 problems that are answered "optimal" behind that reading are not
    /// by the default, and 1 the other way). Behind `.acceptedInsideRange`, the default until
    /// 2026-12-25, the answer is another one than without presolve on 225 of the problems
    /// (another word, or an objective more than a millionth away), on 174 the two are optima
    /// more than a hundredth apart, and 18 objectives are called optimal that are above the
    /// objective of the point the problem was written from by 0.3 % to 74 % of it: pinned as
    /// what that reading costs. By the default and without presolve none is above it by more
    /// than 4.1e-6 of it (two by more than a millionth, seeds 38 and 362, the two answers of the
    /// simplex to the digit: the duals times the rounding of the rows, and no finding). The
    /// counts of answers allow 3 either way.
    @Test func onTheSeededNearMultiplesTheDefaultAnswersAsWithoutPresolve() async throws {
        var apartByDefault: [String] = []
        var apartInsideRange = 0, farInsideRange = 0
        var failures = [0, 0, 0]
        var above = [0, 0, 0], wellAbove = [0, 0, 0]
        var largest = [0.0, 0.0, 0.0]
        var onlyInsideRange = 0, onlyInsideRangeAbove = 0, onlyByDefault = 0
        var insideRange = InteriorPoint()
        insideRange.presolveOptions.nearDuplicateColumns = .acceptedInsideRange
        for seed in UInt64(0)..<400 {
            let (lp, point) = Self.problem(seed)
            let miss = lp.maxViolation(at: point)
            #expect(miss.bounds == 0 && miss.rows <= 1e-9, "seed \(seed): the planted point misses by \(miss)")
            let answers = [
                try await InteriorPoint().solve(lp, context: SolveContext()),
                try await insideRange.solve(lp, context: SolveContext()),
                try await InteriorPoint(presolve: false).solve(lp, context: SolveContext()),
            ]
            for (way, answer) in answers.enumerated() {
                if Self.word(answer.status) != "optimal" { failures[way] += 1 }
                guard answer.status == .optimal, let value = answer.objectiveValue else { continue }
                let excess = Self.excess(value, lp, point)
                if excess > 1e-6 { above[way] += 1 }
                if excess > 1e-3 { wellAbove[way] += 1 }
                largest[way] = Swift.max(largest[way], excess)
            }
            if answers[1].status == .optimal, answers[0].status != .optimal {
                onlyInsideRange += 1
                if let value = answers[1].objectiveValue, Self.excess(value, lp, point) > 1e-6 { onlyInsideRangeAbove += 1 }
            }
            if answers[0].status == .optimal, answers[1].status != .optimal { onlyByDefault += 1 }
            if let how = Self.apart(answers[0], answers[2], tolerance: 1e-9) { apartByDefault.append("\(seed): \(how)") }
            if Self.apart(answers[1], answers[2], tolerance: 1e-6) != nil { apartInsideRange += 1 }
            if answers[1].status == .optimal, answers[2].status == .optimal, Self.apart(answers[1], answers[2], tolerance: 1e-2) != nil {
                farInsideRange += 1
            }
        }
        print("NEARDEFAULT interior point: by the default, inside range, without presolve: not optimal \(failures), optimal above the "
            + "planted point \(above), by more than a thousandth \(wellAbove), largest \(largest); apart from the answer "
            + "without presolve: by the default \(apartByDefault.count) "
            + "\(apartByDefault.prefix(5)), inside range \(apartInsideRange), of them optima more than a hundredth apart \(farInsideRange); "
            + "optimal inside range and not by the default \(onlyInsideRange) (\(onlyInsideRangeAbove) of them above the planted point), "
            + "the other way \(onlyByDefault)")
        func near(_ a: Int, _ b: Int) -> Bool { Swift.abs(a - b) <= 3 }
        // The default: the answers of the engine alone.
        #expect(apartByDefault.count <= 3, "\(apartByDefault.count) of 400: \(apartByDefault.prefix(8))")
        #expect(near(failures[0], failures[2]) && near(failures[2], 21), "\(failures)")
        #expect(near(above[0], above[2]) && near(above[2], 2), "\(above)")
        #expect(wellAbove[0] == 0 && wellAbove[2] == 0 && largest[0] <= 1e-5 && largest[2] <= 1e-5, "\(wellAbove), \(largest)")
        // What the default costs on the family: the answers that the other reading has and it has not.
        #expect(near(onlyInsideRange, 16) && near(onlyByDefault, 1), "\(onlyInsideRange), \(onlyByDefault)")
        // What the reading `.acceptedInsideRange` costs on the family.
        #expect(near(failures[1], 6), "\(failures)")
        #expect(near(above[1], 18) && near(wellAbove[1], 18) && largest[1] > 0.5, "\(above), \(wellAbove), \(largest)")
        #expect(near(apartInsideRange, 225) && near(farInsideRange, 174), "\(apartInsideRange), \(farInsideRange)")
    }
}
