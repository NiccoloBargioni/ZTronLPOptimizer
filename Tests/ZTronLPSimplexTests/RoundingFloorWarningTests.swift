import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// A point the simplex returns inside its relative rule, and that misses a row by more than
// `Violation.reportThreshold` in absolute terms, adds one warning to the record: the row's name,
// the violation, the row's rounding floor (specification v0.2 §4.3, step STB-04.4). The relative
// rule lets a row be missed by the feasibility tolerance times the sum of the magnitudes of its
// terms: 2e5 for a row with two terms of 1e12, where the record's `violation` then says 1e-3 and
// nothing else did. `Simplex.solve` returns a point at two kinds of places, and both add the
// warning: the records of a model presolve solves completely, and `postsolved`.
//
// The extension after the suite holds the tests written for the review of STB-04.4
// (`verification/implementation/handoff/review-stb04-4/report.md`, findings 2 to 7: each closes
// a gap that a mutant of the step's code survived, as
// `verification/implementation/handoff/redgreen-stb04/stb04.4-review-mutants.tsv` records) and
// demonstrations of what the code does where the review predicted it without running it. The
// review's two defects (findings 1 and 8) were failing tests of their own, in
// `RoundingFloorWarningFindingTests`, until the fix cycle of the closing review of group STB-04
// repaired them; they are now at the end of this file.

@Suite struct RoundingFloorWarningTests {
    /// Rows over the columns x and y, both 1 in the test points. A row of `large` is
    /// 1e12·x − 1e12·y ≥ its bound: two terms of 1e12, an activity of exactly 0 at (1, 1), so
    /// that the point misses the row by exactly the bound. A row of `unit` is x + y ≥ its bound.
    /// The columns are fixed at 1 unless `upperOfX` says otherwise.
    static func model(
        large: [(name: String, lower: Double)], unit: [(name: String, lower: Double)] = [], upperOfX: Double = 1
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in large.indices { entries += [(row: i, col: 0, value: 1e12), (row: i, col: 1, value: -1e12)] }
        for i in unit.indices {
            entries += [(row: large.count + i, col: 0, value: 1), (row: large.count + i, col: 1, value: 1)]
        }
        let rows = large + unit
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: 2, entries), c: [1, 1], xl: [1, 1],
            xu: [upperOfX, 1], rl: rows.map(\.lower), ru: rows.map { _ in Double.infinity },
            names: LPNames(columns: ["x", "y"], rows: rows.map(\.name)))
    }

    /// The one row `balance`, missed by `lower` at (1, 1).
    static func largeTermRow(lower: Double, upperOfX: Double = 1) -> CompiledLP {
        model(large: [("balance", lower)], upperOfX: upperOfX)
    }

    /// The warning of the point (1, 1) on `lp`, with the violation the record would carry.
    static func warning(on lp: CompiledLP, _ tolerances: Tolerances = Tolerances()) -> String? {
        let x = [1.0, 1.0]
        return Simplex.roundingFloorWarning(
            for: x, violation: Simplex.absoluteViolation(of: x, on: lp), on: lp, tolerances: tolerances)
    }

    static func roundingWarnings(_ analysis: some SolutionAnalysis) -> [String] {
        analysis.warnings.filter { $0.contains("rounding floor") }
    }

    /// The row's test. With presolve the answer is one of the records of a model presolve
    /// solves completely; without it, `postsolved`'s.
    @Test(arguments: bothMethods)
    func aLargeTermRowEarnsTheWarning(_ method: Simplex.Method) async throws {
        let lp = Self.largeTermRow(lower: 1e-3)
        #expect(Presolve.run(lp).outcome == .solved)
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .optimal, "presolve \(presolve): \(analysis.status)")
            #expect(analysis.primal == [1, 1], "presolve \(presolve)")
            #expect(analysis.violation == Violation(bounds: 0, rows: 1e-3), "presolve \(presolve)")
            let warnings = Self.roundingWarnings(analysis)
            #expect(warnings.count == 1, "presolve \(presolve): \(analysis.warnings)")
            let text = warnings.first ?? ""
            #expect(text.contains("balance"), "presolve \(presolve): the row's name; \(text)")
            #expect(text.contains("0.001"), "presolve \(presolve): the violation; \(text)")
            #expect(text.contains("0.0009765625"), "presolve \(presolve): the row's floor; \(text)")
        }

        // A well-scaled LP gives none.
        let suite = InstanceGenerator.constructedSuite(count: 10, seed: 402)
        #expect(suite.count == 10)
        for instance in suite {
            let analysis = try await Simplex(method).solve(instance.lp)
            #expect(analysis.status == .optimal, "seed \(instance.seed): \(analysis.status)")
            #expect(Self.roundingWarnings(analysis).isEmpty, "seed \(instance.seed): \(analysis.warnings)")
        }
    }

    @Test func theWarningNamesTheRowTheViolationAndTheFloor() {
        let lp = Self.largeTermRow(lower: 1e-3)
        // The floor of the row: 4·ulp(1e12 + 1e12) = 4·2⁻¹² = 2⁻¹⁰, just under the violation.
        #expect(lp.roundingFloors(at: [1, 1]) == [0x1p-10])
        let text = Self.warning(on: lp) ?? ""
        #expect(text.contains("balance"), "\(text)")
        #expect(text.contains("rounding floor"), "\(text)")
        #expect(text.contains("\(1e-3)"), "\(text)")
        #expect(text.contains("\(0x1p-10)"), "\(text)")
    }

    @Test func aPointEarnsItAboveTheThresholdAndInsideTheRule() {
        // Above `Violation.reportThreshold`: exceeded, not reached.
        #expect(Self.warning(on: Self.largeTermRow(lower: 0)) == nil)
        #expect(Self.warning(on: Self.largeTermRow(lower: Violation.reportThreshold)) == nil)
        #expect(Self.warning(on: Self.largeTermRow(lower: 2 * Violation.reportThreshold)) != nil)

        // Inside the relative rule, which allows this row 1e-7 · 2e12 = 2e5: a point that
        // misses it by 1e5 is inside, one that misses it by 1e6 is not, and has no warning.
        #expect(Self.warning(on: Self.largeTermRow(lower: 1e5)) != nil)
        #expect(Self.warning(on: Self.largeTermRow(lower: 1e6)) == nil)

        // The rule is that of the tolerances handed in: at 1e-16 it allows the row 2e-4.
        var strict = Tolerances()
        strict.primalFeasibility = 1e-16
        #expect(Self.warning(on: Self.largeTermRow(lower: 1e-4), strict) != nil)
        #expect(Self.warning(on: Self.largeTermRow(lower: 1e-3), strict) == nil)

        // A point outside the rule at a column bound (x = 1 above an upper bound of 0.5) or at
        // another row (x + y ≥ 3, missed by 1) is not inside it, whatever the large row says.
        #expect(Self.warning(on: Self.largeTermRow(lower: 1e-3, upperOfX: 0.5)) == nil)
        #expect(Self.warning(on: Self.model(large: [("balance", 1e-3)], unit: [("sum", 3)])) == nil)
        // A row that holds beside it changes nothing.
        #expect(Self.warning(on: Self.model(large: [("balance", 1e-3)], unit: [("sum", 2)])) != nil)

        // A record without a violation has no warning.
        let lp = Self.largeTermRow(lower: 1e-3)
        #expect(Simplex.roundingFloorWarning(for: [1, 1], violation: nil, on: lp, tolerances: Tolerances()) == nil)
    }

    @Test func ofSeveralRowsTheWarningNamesTheOneMissedByMost() {
        let lp = Self.model(large: [("first", 1e-3), ("second", 2e-3), ("third", 1.5e-3)])
        #expect(Simplex.absoluteViolation(of: [1, 1], on: lp).rows == 2e-3)
        let text = Self.warning(on: lp) ?? ""
        #expect(text.contains("second"), "\(text)")
        #expect(!text.contains("first") && !text.contains("third"), "\(text)")
        // The violation it names is the record's `violation.rows`.
        #expect(text.contains("\(2e-3)"), "\(text)")
    }

    /// `postsolved` adds the warning only when it is handed the tolerances of the rule: a
    /// caller that hands none (the interior point's crossover, at this step) gets the record
    /// as before, with the violation and without the warning.
    @Test func postsolvedAddsTheWarningWhenHandedTheRule() async throws {
        let lp = Self.largeTermRow(lower: 1e-3)
        var engine = Simplex(.primal, presolve: false).makeEngine(for: lp, context: SolveContext())
        var gate = WorkGate(deadline: .none)
        let outcome = try await engine.run(
            method: .primal, warmStart: .none, cutoff: nil, iterationLimit: nil, gate: &gate)
        #expect(outcome.status == .optimal)

        let without = Simplex.postsolved(outcome, presolve: .identity(lp), original: lp, seconds: 0, warnings: [])
        #expect(without.violation == Violation(bounds: 0, rows: 1e-3))
        #expect(Self.roundingWarnings(without).isEmpty, "\(without.warnings)")

        let with = Simplex.postsolved(
            outcome, presolve: .identity(lp), original: lp, seconds: 0, warnings: ["before"],
            relativeRule: Tolerances())
        #expect(with.violation == Violation(bounds: 0, rows: 1e-3))
        #expect(Self.roundingWarnings(with).count == 1, "\(with.warnings)")
        #expect(with.warnings.first == "before")
        #expect(with.warnings.last?.contains("rounding floor") == true)
    }
}

// MARK: - The review of STB-04.4: the gaps (findings 2 to 7) and demonstrations

extension RoundingFloorWarningTests {
    /// A model over named columns, each with its bounds and its cost, and named rows, each
    /// `lower ≤ Σ_j coefficients[j]·x_j ≤ upper`.
    static func named(
        columns: [(name: String, lower: Double, upper: Double, cost: Double)],
        rows: [(name: String, coefficients: [Double], lower: Double, upper: Double)]
    ) -> CompiledLP {
        var entries: [(row: Int, col: Int, value: Double)] = []
        for (i, row) in rows.enumerated() {
            for (j, value) in row.coefficients.enumerated() where value != 0 {
                entries.append((row: i, col: j, value: value))
            }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rows.count, cols: columns.count, entries), c: columns.map(\.cost),
            xl: columns.map(\.lower), xu: columns.map(\.upper), rl: rows.map(\.lower), ru: rows.map(\.upper),
            names: LPNames(columns: columns.map(\.name), rows: rows.map(\.name)))
    }

    /// Rows `size·x − size·y ≥ lower` over the columns x and y, both fixed at `value`: two
    /// terms of `size·value` and an activity of exactly 0, so that the point (value, value)
    /// misses each row by exactly its bound.
    static func sized(_ rows: [(name: String, size: Double, lower: Double)], value: Double = 1) -> CompiledLP {
        named(
            columns: [("x", value, value, 1), ("y", value, value, 1)],
            rows: rows.map { (name: $0.name, coefficients: [$0.size, -$0.size], lower: $0.lower, upper: .infinity) })
    }

    /// The warning of the point `x` on `lp`, with the violation the record would carry.
    static func warning(at x: [Double], on lp: CompiledLP, _ tolerances: Tolerances = Tolerances()) -> String? {
        Simplex.roundingFloorWarning(
            for: x, violation: Simplex.absoluteViolation(of: x, on: lp), on: lp, tolerances: tolerances)
    }

    /// The numbers written in `text`, each read whole: "0.0019765625" is that number, not 0.001
    /// followed by more digits. Digits inside a word (a row named `c12`) are not a number, and
    /// "nan" and "inf" are words.
    static func numbers(in text: String) -> [Double] {
        let characters = Array(text)
        func isDigit(_ k: Int) -> Bool { k < characters.count && characters[k].isASCII && characters[k].isNumber }
        func continuesAWord(_ k: Int) -> Bool {
            k >= 0
                && (characters[k].isLetter || characters[k].isNumber || characters[k] == "_" || characters[k] == ".")
        }
        var found: [Double] = []
        var i = 0
        while i < characters.count {
            let signed = characters[i] == "-" && isDigit(i + 1)
            guard isDigit(i) || signed, !continuesAWord(i - 1) else {
                i += 1
                continue
            }
            var end = signed ? i + 1 : i
            while isDigit(end) { end += 1 }
            if end < characters.count, characters[end] == ".", isDigit(end + 1) {
                end += 1
                while isDigit(end) { end += 1 }
            }
            if end < characters.count, characters[end] == "e" || characters[end] == "E" {
                var exponent = end + 1
                if exponent < characters.count, characters[exponent] == "-" || characters[exponent] == "+" {
                    exponent += 1
                }
                if isDigit(exponent) {
                    end = exponent
                    while isDigit(end) { end += 1 }
                }
            }
            if let value = Double(String(characters[i..<end])) { found.append(value) }
            i = end
        }
        return found
    }

    /// The words of `text`, split at spaces, without the punctuation that ends a clause.
    static func words(in text: String) -> [String] {
        text.split(separator: " ").map { word in
            var word = word
            while let last = word.last, [",", ";", ":", "."].contains(last) { word = word.dropLast() }
            return String(word)
        }
    }

    /// The reader of numbers the tests below compare with, on texts of its own.
    @Test func theNumbersOfATextAreReadWhole() {
        #expect(
            Self.numbers(in: "exceeded by 0.0019765625, more than 1e-06; the floor is 0.0009765625")
                == [0.0019765625, 1e-6, 0x1p-10])
        #expect(Self.numbers(in: "row c12 at 1000000.0 and -2.5e+16.") == [1e6, -2.5e16])
        #expect(Self.numbers(in: "the floor is nan").isEmpty)
        #expect(Self.words(in: "the floor is nan, and inf.") == ["the", "floor", "is", "nan", "and", "inf"])
    }

    /// Finding 2: the floor printed is the named row's own, and the row named is the one missed
    /// by most in absolute terms, whatever the size of its terms.
    @Test func theFloorPrintedIsTheNamedRowsOwn() {
        // The row with the larger terms is missed by more in absolute terms (3e-3 against
        // 2e-3) and by less relative to its terms (3e-3 / 2e13 = 1.5e-16 against
        // 2e-3 / 2e12 = 1e-15). It is not row 0, and its floor, 4·ulp(2e13) = 4·2⁻⁸ = 2⁻⁶, is
        // not row 0's, 4·ulp(2e12) = 2⁻¹⁰.
        let larger = Self.sized([("rowWithSmallTerms", 1e12, 2e-3), ("rowWithLargeTerms", 1e13, 3e-3)])
        #expect(larger.roundingFloors(at: [1, 1]) == [0x1p-10, 0x1p-6])
        let first = Self.warning(at: [1, 1], on: larger) ?? ""
        #expect(first.contains("rowWithLargeTerms") && !first.contains("rowWithSmallTerms"), "\(first)")
        #expect(Self.numbers(in: first).contains(3e-3), "the violation; \(first)")
        #expect(Self.numbers(in: first).contains(0x1p-6), "the floor of rowWithLargeTerms; \(first)")

        // The row with the smaller terms is missed by more, and its floor is neither row 0's
        // nor the largest floor of the model.
        let smaller = Self.sized([("rowWithLargeTerms", 1e13, 1e-3), ("rowWithSmallTerms", 1e12, 2e-3)])
        #expect(smaller.roundingFloors(at: [1, 1]) == [0x1p-6, 0x1p-10])
        let second = Self.warning(at: [1, 1], on: smaller) ?? ""
        #expect(second.contains("rowWithSmallTerms") && !second.contains("rowWithLargeTerms"), "\(second)")
        #expect(Self.numbers(in: second).contains(2e-3), "the violation; \(second)")
        #expect(Self.numbers(in: second).contains(0x1p-10), "the floor of rowWithSmallTerms; \(second)")
    }

    /// Finding 3, columns: a column bound is allowed the tolerance times max(1, |x_j|). At
    /// x = 1000 that is 1e-4: a column 1e-5 above its upper bound is inside the rule, one 1e-3
    /// above it is not. Below 1 the allowance is the tolerance itself, 1e-7.
    @Test func aColumnsAllowanceGrowsWithItsValue() {
        func model(value: Double, upperOfX: Double) -> CompiledLP {
            Self.named(
                columns: [("x", 0, upperOfX, 1), ("y", 0, value, 1)],
                rows: [("balance", [1e12, -1e12], 1e-3, .infinity)])
        }
        let large = [1000.0, 1000]
        let inside = model(value: 1000, upperOfX: 1000 - 1e-5)
        let bounds = Simplex.absoluteViolation(of: large, on: inside).bounds
        #expect(bounds > Tolerances().primalFeasibility && bounds < 1e-4, "\(bounds)")
        let text = Self.warning(at: large, on: inside) ?? ""
        #expect(text.contains("balance"), "\(text)")
        #expect(Self.warning(at: large, on: model(value: 1000, upperOfX: 1000 - 1e-3)) == nil)

        let small = [0.5, 0.5]
        #expect(Self.warning(at: small, on: model(value: 0.5, upperOfX: 0.5 - 5e-8)) != nil)
        #expect(Self.warning(at: small, on: model(value: 0.5, upperOfX: 0.5 - 2e-7)) == nil)
    }

    /// Finding 3, rows: a row's allowance is the tolerance times the sum of the magnitudes of
    /// its terms at the point, not of its coefficients. At (1000, 1000) the row
    /// 1e12·x − 1e12·y is allowed 1e-7 · 2e15 = 2e8, where its coefficients alone would allow
    /// it 2e5; at (0.001, 0.001) it is allowed 1e-7 · 2e9 = 200, where they would allow 2e5.
    @Test func aRowsAllowanceIsTakenFromItsTermsAtThePoint() {
        let large = Self.sized([("balance", 1e12, 1e6)], value: 1000)
        let text = Self.warning(at: [1000, 1000], on: large) ?? ""
        #expect(text.contains("balance"), "\(text)")
        #expect(Self.numbers(in: text).contains(1e6), "the violation; \(text)")
        // The floor is taken at the point too: 4·ulp(2e15) = 4·2⁻² = 1.
        #expect(large.roundingFloors(at: [1000, 1000]) == [1])
        #expect(Self.numbers(in: text).contains(1), "the floor; \(text)")

        let small = [0.001, 0.001]
        #expect(Self.warning(at: small, on: Self.sized([("balance", 1e12, 100)], value: 0.001)) != nil)
        #expect(Self.warning(at: small, on: Self.sized([("balance", 1e12, 1e3)], value: 0.001)) == nil)
    }

    /// Finding 4: both places that add the warning hand it the solve's own tolerances. At a
    /// feasibility tolerance of 1e-5 the row 1e12·x − 1e12·y is allowed 1e-5 · 2e12 = 2e7, so
    /// (1, 1), which misses it by 1e6, is inside the rule; at the default 1e-7 (2e5) it is not.
    /// With presolve the answer is a record of a model presolve solves completely
    /// (`case .solved`); without it, `solveReduced`'s, through `postsolved`.
    @Test(arguments: bothMethods)
    func theRuleIsTheSolvesOwnTolerances(_ method: Simplex.Method) async throws {
        var lenient = Tolerances()
        lenient.primalFeasibility = 1e-5
        let lp = Self.largeTermRow(lower: 1e6)
        #expect(Self.warning(on: lp, lenient) != nil)
        #expect(Self.warning(on: lp) == nil)
        #expect(Presolve.run(lp, tolerances: lenient).outcome == .solved)
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve, tolerances: lenient).solve(lp)
            #expect(analysis.status == .optimal, "presolve \(presolve): \(analysis.status)")
            #expect(analysis.violation == Violation(bounds: 0, rows: 1e6), "presolve \(presolve)")
            let warnings = Self.roundingWarnings(analysis)
            #expect(warnings.count == 1, "presolve \(presolve): \(analysis.warnings)")
            let text = warnings.first ?? ""
            #expect(text.contains("balance"), "presolve \(presolve): \(text)")
            #expect(Self.numbers(in: text).contains(1e6), "presolve \(presolve): the violation; \(text)")
            #expect(Self.numbers(in: text).contains(0x1p-10), "presolve \(presolve): the floor; \(text)")
        }
    }

    /// Finding 5: after a presolve that reduces, the warning is measured on the problem as
    /// given. Presolve removes `first` and the fixed columns z and w, and leaves `balance` to
    /// the engine with the substituted terms moved into its bound. At the point returned the
    /// two problems disagree: on the problem as given `balance` is missed by 1e-3 and `echo`
    /// by 9.9e-4, and the floor of `balance` is that of its four terms; on the reduced problem
    /// the bound of `balance` has become 1e-3 rounded at the size of 1e12 (2⁻¹⁰), below
    /// `echo`'s, and its floor is that of two terms.
    @Test(arguments: bothMethods)
    func afterAPresolveThatReducesTheWarningIsMeasuredOnTheProblemAsGiven(_ method: Simplex.Method) async throws {
        // min x + y  s.t.  first: z + w ≥ 1;  balance: 1e12·(x − y + z − w) ≥ 1e-3;
        // echo: 1e12·(x − y) ≥ 9.9e-4;  tie: x − y ≤ 0;  sum: x + y ≥ 2;  x, y ≥ 0;  z = w = 1.
        let lp = Self.named(
            columns: [("x", 0, .infinity, 1), ("y", 0, .infinity, 1), ("z", 1, 1, 0), ("w", 1, 1, 0)],
            rows: [
                ("first", [0, 0, 1, 1], 1, .infinity), ("balance", [1e12, -1e12, 1e12, -1e12], 1e-3, .infinity),
                ("echo", [1e12, -1e12, 0, 0], 9.9e-4, .infinity), ("tie", [1, -1, 0, 0], -.infinity, 0),
                ("sum", [1, 1, 0, 0], 2, .infinity),
            ])
        // (The default rules as they were when the finding was met, before rule P7 joined
        // them in PRE-14.6: `balance` and `echo` are multiples of one another and P7 makes
        // one row of them. What the default rules leave now is the last line of this test.)
        let pre = Presolve.run(lp, options: Presolve.Options(rules: Presolve.Options.Rules.all.subtracting(.duplicateRows)))
        #expect(pre.outcome == .reduced)
        #expect(pre.reduced.names.rows == ["balance", "echo", "tie", "sum"], "\(pre.reduced.names.rows)")
        #expect(pre.reduced.names.columns == ["x", "y"], "\(pre.reduced.names.columns)")

        // (Until 2026-12-24 this line was `Simplex(method).solve(lp)`. At the default tolerances the
        // dual's answer, which misses `balance` by 1e-3, is since that day replaced by a point that
        // misses `tie` by 1.8e-15 and earns no warning (`Simplex.withinTheCheck`). A tolerance as wide
        // as the checker's limit leaves the answer that this test is about, by both methods.)
        var asWideAsTheLimit = Tolerances()
        asWideAsTheLimit.primalFeasibility = 1e-6
        let analysis = try await Simplex(method, tolerances: asWideAsTheLimit).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        let x = analysis.primal ?? []
        #expect(x.count == lp.n, "a point")
        guard x.count == lp.n else { return }
        let violation = Simplex.absoluteViolation(of: x, on: lp)
        #expect(analysis.violation == violation)
        #expect(violation.rows > Violation.reportThreshold, "\(violation)")
        // At that point the two problems disagree on the row missed by most and on its floor.
        let reducedX = pre.reducePrimal(x)
        #expect(Self.warning(at: x, on: lp)?.contains("balance") == true)
        #expect(Self.warning(at: reducedX, on: pre.reduced)?.contains("echo") == true)
        let floor = lp.roundingFloors(at: x)[1]
        #expect(floor != pre.reduced.roundingFloors(at: reducedX)[0], "\(floor)")

        let warnings = Self.roundingWarnings(analysis)
        #expect(warnings.count == 1, "\(analysis.warnings)")
        let text = warnings.first ?? ""
        #expect(text.contains("balance") && !text.contains("echo"), "\(text)")
        #expect(Self.numbers(in: text).contains(violation.rows), "the violation; \(text)")
        #expect(Self.numbers(in: text).contains(floor), "the floor of balance on the problem as given; \(text)")
        // The engine's own presolve, the default rules with P7 (PRE-14.6): `echo` is merged
        // into `balance`, and the answer above is the same.
        #expect(Presolve.run(lp).reduced.names.rows == ["balance", "tie", "sum"], "\(Presolve.run(lp).reduced.names.rows)")
    }

    /// Finding 6: an answer of "infeasible" carries no violation by default, and so no
    /// warning, although its point would earn one. At a feasibility tolerance of 1e-16 the row
    /// 1e12·x − 1e12·y is allowed 1e-16 · 2e12 ≈ 2e-4: (1, 1), which misses it by 1.5e-4, is
    /// inside the rule, and the run without presolve answers "infeasible" with that point,
    /// through `postsolved`. With `infeasiblePointViolation: .measured` the same answer carries
    /// the point's violation, and the warning with it.
    @Test(arguments: bothMethods)
    func anInfeasibleAnswerWithoutAViolationHasNoWarning(_ method: Simplex.Method) async throws {
        var strict = Tolerances()
        strict.primalFeasibility = 1e-16
        let lp = Self.largeTermRow(lower: 1.5e-4)
        #expect(Self.warning(on: lp, strict) != nil)

        let omitted = try await Simplex(method, presolve: false, tolerances: strict).solve(lp)
        #expect(omitted.status == .infeasible, "\(omitted.status)")
        #expect(omitted.primal == [1, 1])
        #expect(omitted.violation == nil)
        #expect(Self.roundingWarnings(omitted).isEmpty, "\(omitted.warnings)")

        let measured = try await Simplex(
            method, presolve: false, tolerances: strict, infeasiblePointViolation: .measured
        ).solve(lp)
        #expect(measured.status == .infeasible, "\(measured.status)")
        #expect(measured.violation == Violation(bounds: 0, rows: 1.5e-4))
        let warnings = Self.roundingWarnings(measured)
        #expect(warnings.count == 1, "\(measured.warnings)")
        #expect(warnings.first?.contains("balance") == true, "\(warnings)")
    }

    /// Finding 7: the numbers of the warning, each read whole, are the violation and the
    /// floor. A text that printed 1e-3 + 2⁻¹⁰ = 0.0019765625 in place of the violation would
    /// contain "0.001" as a substring, and not the number 0.001.
    @Test func theNumbersOfTheWarningAreTheViolationAndTheFloor() {
        let models = [
            (Self.largeTermRow(lower: 1e-3), 1e-3),
            (Self.model(large: [("first", 1e-3), ("second", 2e-3), ("third", 1.5e-3)]), 2e-3),
        ]
        for (lp, violation) in models {
            #expect(Simplex.absoluteViolation(of: [1, 1], on: lp).rows == violation)
            let text = Self.warning(on: lp) ?? ""
            #expect(Self.numbers(in: text).contains(violation), "the violation \(violation); \(text)")
            #expect(Self.numbers(in: text).contains(0x1p-10), "the floor; \(text)")
        }
    }

    /// Demonstration (the review's finding 9 says it by reading): a run stopped at a primal
    /// feasible point gets the warning when the point is inside the rule. x and y are fixed at
    /// 1 and miss `balance` by 1e-3; u and v start at 0, where every row holds, and the run is
    /// stopped by its iteration limit, of 0 or 1, before it has shown its point optimal.
    @Test(arguments: bothMethods)
    func demonstration_aRunStoppedAtAPrimalFeasiblePointGetsTheWarning(_ method: Simplex.Method) async throws {
        // min −u − 2v  s.t.  balance: 1e12·x − 1e12·y ≥ 1e-3;  cap: u + v ≤ 10;  gap: u − v ≤ 5;
        // cap2: u + 2v ≤ 16;  x = y = 1;  u, v ≥ 0.
        let lp = Self.named(
            columns: [("x", 1, 1, 0), ("y", 1, 1, 0), ("u", 0, .infinity, -1), ("v", 0, .infinity, -2)],
            rows: [
                ("balance", [1e12, -1e12, 0, 0], 1e-3, .infinity), ("cap", [0, 0, 1, 1], -.infinity, 10),
                ("gap", [0, 0, 1, -1], -.infinity, 5), ("cap2", [0, 0, 1, 2], -.infinity, 16),
            ])
        for presolve in [true, false] {
            for limit in [0, 1] {
                let label = "presolve \(presolve), limit \(limit)"
                let analysis = try await Simplex(method, maxIterations: limit, presolve: presolve).solve(lp)
                #expect(analysis.status == .feasible(stoppedBy: .iterationLimit), "\(label): \(analysis.status)")
                let x = analysis.primal ?? []
                #expect(x.count == lp.n, "\(label): a point")
                guard x.count == lp.n else { continue }
                #expect(analysis.violation == Simplex.absoluteViolation(of: x, on: lp), "\(label)")
                #expect(analysis.violation?.rows == 1e-3, "\(label)")
                let warnings = Self.roundingWarnings(analysis)
                #expect(warnings.count == 1, "\(label): \(analysis.warnings)")
                let text = warnings.first ?? ""
                #expect(text.contains("balance"), "\(label): \(text)")
                #expect(Self.numbers(in: text).contains(1e-3), "\(label): the violation; \(text)")
                #expect(Self.numbers(in: text).contains(lp.roundingFloors(at: x)[0]), "\(label): the floor; \(text)")
            }
        }
    }

    /// Demonstration of the item at an edge the review did not count: a row whose sum of term
    /// magnitudes overflows, 1e308·x − 1e308·y at (1, 1), has an activity of 0, a rounding
    /// floor of NaN (the `ulp` of +∞), and is inside the rule whatever it is missed by (the
    /// tolerance times +∞). The warning prints that floor. Shown as it is; whether it is
    /// acceptable is the owner's decision.
    @Test func demonstration_aRowWhoseTermsOverflowIsWarnedWithAFloorOfNaN() {
        let lp = Self.sized([("huge", 1e308, 1e-3)])
        #expect(lp.rowActivity([1, 1]) == [0])
        let floors = lp.roundingFloors(at: [1, 1])
        let allNaN = floors.allSatisfy { $0.isNaN }
        #expect(floors.count == 1 && allNaN, "\(floors)")
        let text = Self.warning(at: [1, 1], on: lp) ?? ""
        #expect(text.contains("huge") && text.contains("rounding floor"), "\(text)")
        #expect(Self.numbers(in: text).contains(1e-3), "the violation; \(text)")
        #expect(Self.words(in: text).contains("\(Double.nan)"), "the floor; \(text)")
    }

    /// Demonstration for the review's finding 1, which predicted, without running it, that its
    /// model answers without presolve a kept near miss with a warning of its own. It does not:
    /// that run answers "infeasible", with x = 1, a dual ray that proves it, no violation (the
    /// default `.omitted`) and no warning. With presolve the same model is "optimal", with a
    /// row violation of 1.05e-6, and since the fix cycle of the closing review of group STB-04
    /// with the warning (`anOptimumThatMissesARowByMoreThanTheThresholdCarriesAWarning`, at the
    /// end of this file): the two settings disagree on the status itself.
    @Test(arguments: bothMethods)
    func demonstration_withoutPresolveTheModelOfFinding1IsAnsweredInfeasible(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1], rows: [[10]], rl: [10.00000105], ru: [inf], xl: [1], xu: [1])
        let analysis = try await Simplex(method, presolve: false).solve(lp)
        #expect(analysis.status == .infeasible, "\(analysis.status)")
        #expect(analysis.primal == [1])
        let proved = analysis.dualRay.map { lp.farkasCheck($0).certifies } ?? false
        #expect(proved, "\(String(describing: analysis.dualRay))")
        #expect(analysis.violation == nil)
        #expect(analysis.warnings.isEmpty, "\(analysis.warnings)")
    }

    /// Demonstration for the review's finding 8, the symmetric case: a coordinate of −∞ at an
    /// infinite lower bound makes the column's excess NaN (−∞ − (−∞)), and no warning comes
    /// back, as the engine's rule would refuse the point. The record's violation of that point
    /// is finite, (0, 1e-3). The case of +∞ at an infinite upper bound earns none either since
    /// the fix cycle of the closing review of group STB-04
    /// (`aPointWithACoordinateOfPlusInfinityEarnsNoWarning`, at the end of this file).
    @Test func demonstration_aCoordinateOfMinusInfinityAtItsInfiniteLowerBoundEarnsNoWarning() {
        let lp = Self.named(
            columns: [("x", -.infinity, 0, 0), ("y", 1, 1, 0), ("z", 1, 1, 0)],
            rows: [("balance", [0, 1e12, -1e12], 1e-3, .infinity)])
        let point = [-Double.infinity, 1, 1]
        let violation = Simplex.absoluteViolation(of: point, on: lp)
        #expect(violation == Violation(bounds: 0, rows: 1e-3))
        #expect(Simplex.roundingFloorWarning(for: point, violation: violation, on: lp, tolerances: Tolerances()) == nil)
    }
}

// MARK: - Noticed while the gaps were closed (2026-12-08)

extension RoundingFloorWarningTests {
    /// Demonstration, shown as it is. x is in [0, 1], y in [1, 2], and `balance`,
    /// 1e12·x − 1e12·y ≥ 1e-3, asks x − y ≥ 1e-15 where x ≤ 1 ≤ y: no point satisfies it. The
    /// answer is "optimal", and its point has x a few units in the last place above its upper
    /// bound, inside the feasibility tolerance. The record says so: `violation.bounds` is that
    /// excess. Since STB-04.7 the residual refinement that ends the engine's pass leaves x
    /// further above its bound, where the row is met: the row is not missed by more than the
    /// threshold and has no warning, so that the model, which no point satisfies, is answered
    /// "optimal" with no rounding floor warning. Before that step the row was missed by more,
    /// and had the warning (the run without the pass still shows it:
    /// `aLargeTermRowIsMetAfterThePass` in `ResidualRefinementTests`). Whether a point may be
    /// returned outside a column bound at all is the owner's question. (The three findings
    /// noticed with it are failing tests in `LargeTermRowFindingTests`.)
    @Test(arguments: bothMethods)
    func demonstration_aColumnMayBeReturnedAFewUlpsOutsideItsBound(_ method: Simplex.Method) async throws {
        let lp = Self.named(
            columns: [("x", 0, 1, 1), ("y", 1, 2, 1)], rows: [("balance", [1e12, -1e12], 1e-3, .infinity)])
        for presolve in [true, false] {
            let analysis = try await Simplex(method, presolve: presolve).solve(lp)
            #expect(analysis.status == .optimal, "presolve \(presolve): \(analysis.status)")
            let x = analysis.primal ?? []
            #expect(x.count == 2, "presolve \(presolve): a point")
            guard x.count == 2 else { continue }
            #expect(x[0] > 1, "presolve \(presolve): x above its upper bound; \(x)")
            #expect(x[0] - 1 <= 8 * (1.0).ulp, "presolve \(presolve): by a few units in the last place; \(x[0] - 1)")
            #expect(analysis.violation?.bounds == x[0] - 1, "presolve \(presolve)")
            #expect((analysis.violation?.rows ?? .infinity) <= Violation.reportThreshold, "presolve \(presolve)")
            #expect(Self.roundingWarnings(analysis).isEmpty, "presolve \(presolve): \(analysis.warnings)")
        }
    }
}

// MARK: - The closing review of group STB-04, finding 2 (2026-12-09)

extension RoundingFloorWarningTests {
    /// The reviewer's model (as `ViolationTests.wide` in `ZTronLPCoreTests`): 47 columns fixed at
    /// 1 and the row `wide`, 1e12·x0 + 0.1·x1 + … + 0.1·x45 − 1e12·x46 ≥ 4.5, which holds at the
    /// point of ones (its exact activity is 4.5 + 2.5e-16); with `pair`, the row
    /// 1e12·x0 − 1e12·x46 ≥ `pair`, missed by exactly `pair`.
    static func wide(pair: Double? = nil) -> CompiledLP {
        let n = 47
        var entries: [(row: Int, col: Int, value: Double)] = [(row: 0, col: 0, value: 1e12)]
        for j in 1...45 { entries.append((row: 0, col: j, value: 0.1)) }
        entries.append((row: 0, col: 46, value: -1e12))
        var rl = [4.5]
        var names = ["wide"]
        if let pair {
            entries += [(row: 1, col: 0, value: 1e12), (row: 1, col: 46, value: -1e12)]
            rl.append(pair)
            names.append("pair")
        }
        let ones = [Double](repeating: 1, count: n)
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: rl.count, cols: n, entries), c: [Double](repeating: 0, count: n),
            xl: ones, xu: ones, rl: rl, ru: rl.map { _ in .infinity },
            names: LPNames(columns: (0..<n).map { "x\($0)" }, rows: names))
    }

    /// The closing review of group STB-04, finding 2, end to end. The record's row measure, and
    /// the activities the warning reads, are right to the row's rounding floor: the row that
    /// holds is not reported missed and earns no warning; beside the row `pair`, missed by 5e-4,
    /// the warning names `pair` and the violation 5e-4. With and without presolve (a record of
    /// `case .solved`, and `postsolved`'s).
    @Test(arguments: bothMethods)
    func theRecordAndTheWarningMeasureRowsRightToTheirFloor(_ method: Simplex.Method) async throws {
        let floor = 0x1p-10
        for presolve in [true, false] {
            let holds = try await Simplex(method, presolve: presolve).solve(Self.wide())
            #expect(holds.status == .optimal, "presolve \(presolve): \(holds.status)")
            #expect(
                (holds.violation?.rows ?? .infinity) <= floor,
                "presolve \(presolve): \(String(describing: holds.violation))")
            #expect(Self.roundingWarnings(holds).isEmpty, "presolve \(presolve): \(holds.warnings)")

            let both = try await Simplex(method, presolve: presolve).solve(Self.wide(pair: 5e-4))
            #expect(both.status == .optimal, "presolve \(presolve): \(both.status)")
            #expect(both.violation?.rows == 5e-4, "presolve \(presolve): \(String(describing: both.violation))")
            let warnings = Self.roundingWarnings(both)
            #expect(warnings.count == 1, "presolve \(presolve): \(both.warnings)")
            let text = warnings.first ?? ""
            #expect(Self.words(in: text).contains("pair"), "presolve \(presolve): \(text)")
            #expect(!Self.words(in: text).contains("wide"), "presolve \(presolve): \(text)")
            #expect(Self.numbers(in: text).contains(5e-4), "presolve \(presolve): \(text)")
        }
    }
}

// MARK: - The closing review of group STB-04, A7: every path that returns an optimum (2026-12-09)

extension RoundingFloorWarningTests {
    /// Finding 1 of the review of STB-04.4, on the path through `postsolved`: x is fixed at 1 and
    /// the row `missed`, 10·x ≥ 10.00000105, is missed by 1.05e-6; y and z are in two rows of
    /// their own that presolve does not remove. Presolve substitutes x, finds `missed` empty and
    /// accepts it within its own rule, 1e-7 · (1 + 10) = 1.1e-6, and the engine solves the rest:
    /// the answer is optimal with `violation.rows` 1.05e-6. The warning's rule, read from the
    /// engine's, allows `missed` 1e-6 only; but the row was accepted by presolve's rule, and the
    /// point earns the warning, naming `missed`.
    @Test(arguments: bothMethods)
    func anOptimumWhoseRowPresolveAcceptedEarnsTheWarningAfterAReducingPresolve(_ method: Simplex.Method) async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3,
                [(row: 0, col: 0, value: 10), (row: 1, col: 1, value: 1), (row: 1, col: 2, value: 2),
                 (row: 2, col: 1, value: 2), (row: 2, col: 2, value: 1)]),
            c: [1, 1, 1], xl: [1, 0, 0], xu: [1, 10, 10], rl: [10.00000105, 1, 1], ru: [.infinity, .infinity, .infinity],
            names: LPNames(columns: ["x", "y", "z"], rows: ["missed", "first", "second"]))
        #expect(Presolve.run(lp).outcome == .reduced)
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        let rows = analysis.violation?.rows ?? 0
        #expect(rows > Violation.reportThreshold, "\(String(describing: analysis.violation))")
        let warnings = Self.roundingWarnings(analysis)
        #expect(warnings.count == 1, "\(analysis.warnings)")
        for text in warnings {
            #expect(Self.words(in: text).contains("missed"), "\(text)")
            #expect(Self.numbers(in: text).contains(rows), "\(text)")
        }
    }

    /// The same model without presolve: the engine's rule refuses the point (the answer is not
    /// optimal), so the repair above does not reach an answer the engine judged itself.
    @Test(arguments: bothMethods)
    func withoutPresolveThatModelIsNotAnOptimum(_ method: Simplex.Method) async throws {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 3, cols: 3,
                [(row: 0, col: 0, value: 10), (row: 1, col: 1, value: 1), (row: 1, col: 2, value: 2),
                 (row: 2, col: 1, value: 2), (row: 2, col: 2, value: 1)]),
            c: [1, 1, 1], xl: [1, 0, 0], xu: [1, 10, 10], rl: [10.00000105, 1, 1], ru: [.infinity, .infinity, .infinity],
            names: LPNames(columns: ["x", "y", "z"], rows: ["missed", "first", "second"]))
        let analysis = try await Simplex(method, presolve: false).solve(lp)
        #expect(analysis.status != .optimal, "\(analysis.status)")
    }
}

// Findings 1 and 8 of the review of STB-04.4, written as failing tests in
// `RoundingFloorWarningFindingTests` (`handoff/redgreen-stb04/stb04.4-review-findings-red.txt`)
// and repaired by the fix cycle of the closing review of group STB-04 (2026-12-09): green,
// moved here unchanged; that file is removed.
extension RoundingFloorWarningTests {
    /// Finding 1. x is fixed at 1 and the row 10·x ≥ 10.00000105 is missed by 1.05e-6
    /// (1.0499999998359044e-6 in doubles). Presolve substitutes x, finds the row empty and
    /// accepts it within its own tolerance, 1e-7 · (1 + 10) = 1.1e-6, so it solves the model
    /// completely, and the answer is "optimal" with a row violation above
    /// `Violation.reportThreshold`. The rounding-floor warning's rule allows the row
    /// 1e-7 · max(1, 10) = 1e-6 only: the point is outside it, and the answer carries no warning
    /// at all. What should hold: such an answer carries a warning (that one or another).
    @Test(arguments: bothMethods)
    func anOptimumThatMissesARowByMoreThanTheThresholdCarriesAWarning(_ method: Simplex.Method) async throws {
        let lp = denseLP(c: [1], rows: [[10]], rl: [10.00000105], ru: [inf], xl: [1], xu: [1])
        #expect(Presolve.run(lp).outcome == .solved)
        let analysis = try await Simplex(method).solve(lp)
        #expect(analysis.status == .optimal, "\(analysis.status)")
        #expect(analysis.primal == [1])
        let rows = analysis.violation?.rows ?? 0
        #expect(rows > Violation.reportThreshold, "\(String(describing: analysis.violation))")
        #expect(!analysis.warnings.isEmpty, "an optimum that misses a row by \(rows) carries no warning")
    }

    /// Finding 8. x is in no row, in [0, +∞); y and z are fixed at 1 and miss `balance`,
    /// 1e12·y − 1e12·z ≥ 1e-3, by 1e-3. At the point (+∞, 1, 1) the violation the record would
    /// carry is finite, (0, 1e-3), and the warning's column test reads
    /// max(0 − ∞, ∞ − ∞) = max(−∞, NaN) = −∞ for x, inside any allowance, so a warning comes
    /// back. The engine's rule, `Simplex.unscaledViolation`, whose measure the function's
    /// documentation says it takes, counts a value that is not finite as violating everything.
    /// What should hold: no warning for such a point, as for −∞ at an infinite lower bound.
    @Test func aPointWithACoordinateOfPlusInfinityEarnsNoWarning() {
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(
                rows: 1, cols: 3, [(row: 0, col: 1, value: 1e12), (row: 0, col: 2, value: -1e12)]),
            c: [0, 0, 0], xl: [0, 1, 1], xu: [.infinity, 1, 1], rl: [1e-3], ru: [.infinity],
            names: LPNames(columns: ["x", "y", "z"], rows: ["balance"]))
        let point = [Double.infinity, 1, 1]
        let violation = Simplex.absoluteViolation(of: point, on: lp)
        #expect(violation == Violation(bounds: 0, rows: 1e-3))

        // The engine's rule refuses the point.
        let outcome = SimplexOutcome(
            status: .optimal, finalMethod: .dual, objective: 0, dualBound: nil, primalFeasible: true,
            dualFeasible: true, x: point, y: [0], d: [0, 0, 0, 0],
            basis: Basis(status: [.atUpper, .fixed, .fixed, .basic], basic: [3]), primalRay: nil, dualRay: nil,
            iterations: 0, phase1Iterations: 0, refactorizations: 0, degeneracy: 0, warnings: [])
        #expect(
            Simplex.unscaledViolation(of: outcome, on: lp, tolerances: Tolerances())
                == Simplex.UnscaledViolation(primal: .infinity, dual: .infinity))

        let warning = Simplex.roundingFloorWarning(for: point, violation: violation, on: lp, tolerances: Tolerances())
        #expect(warning == nil, "\(warning ?? "")")
    }
}

// The fix cycle of the closing review of group STB-04, B2 (open in the notes of STB-04.4): the
// warning `postsolved` adds reached the record and not a progress listener, where every other
// warning of `Simplex.solve`, that of a model presolve solves among them, reaches both.
extension RoundingFloorWarningTests {
    /// What should hold: a listener of the solve hears the warning the record holds, once, on
    /// both paths: a model presolve solves (presolve on) and `postsolved`'s record (presolve off).
    @Test(arguments: bothMethods)
    func aListenerHearsTheRoundingFloorWarningOnce(_ method: Simplex.Method) async throws {
        let lp = Self.largeTermRow(lower: 1e-3)
        for presolve in [true, false] {
            let recorder = EventRecorder()
            let analysis = try await Simplex(method, presolve: presolve).solve(lp, context: recorder.context)
            let heard = await recorder.finish().compactMap { event -> String? in
                if case .warning(let text) = event { return text }
                return nil
            }
            let held = Self.roundingWarnings(analysis)
            #expect(held.count == 1, "presolve \(presolve), the record: \(analysis.warnings)")
            #expect(
                heard.filter { $0.contains("rounding floor") } == held,
                "presolve \(presolve), heard: \(heard); the record: \(analysis.warnings)")
        }
    }
}
