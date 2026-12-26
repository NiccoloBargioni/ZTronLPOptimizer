
// MARK: - MPR-04.3: the basis

extension PresolveTests {
    /// Whether the engines can factor `basis`: m basic columns that the dense LU of the
    /// simplex engines (`DenseLUBasis`) finds no deficient pivot in.
    static func doubletonBasisFactors(_ basis: Basis, of lp: CompiledLP) -> Bool {
        guard basis.basic.count == lp.m else { return false }
        if lp.m == 0 { return true }
        var factorization = DenseLUBasis()
        do {
            try factorization.refactor(basic: basis.basic, lp: lp)
            return true
        } catch {
            return false
        }
    }

    /// What `basis` lacks to be an optimal basis of `lp` (minimization form) with the point
    /// `x` and the duals `y`, to `tolerance`; nothing for one that is. Asked: m basic
    /// columns that factor; every nonbasic column and logical on the bound its status
    /// names; every basic one inside its bounds with the reduced cost 0; the reduced cost
    /// of a nonbasic one of the sign of its bound (a logical's is its row's dual).
    static func doubletonBasisDefects(
        _ lp: CompiledLP, _ basis: Basis, x: [Double], y: [Double], tolerance: Double = 1e-9, dualSide: Bool = true
    ) -> [String] {
        let n = lp.n
        let m = lp.m
        guard basis.status.count == n + m, x.count == n, y.count == m else { return ["the shapes do not fit"] }
        var defects: [String] = []
        let basics = basis.status.filter { $0 == .basic }.count
        if basics != m { defects.append("\(basics) basic columns for \(m) rows") }
        if !doubletonBasisFactors(basis, of: lp) { defects.append("the basis does not factor") }
        let d = lp.reducedCosts(forDuals: y)
        let activity = lp.rowActivity(x)
        for index in 0..<(n + m) {
            let name = index < n ? "x\(index)" : "row \(index - n)"
            let value = index < n ? x[index] : activity[index - n]
            let lower = index < n ? lp.xl[index] : lp.rl[index - n]
            let upper = index < n ? lp.xu[index] : lp.ru[index - n]
            let cost = dualSide ? d[index] : 0
            switch basis.status[index] {
            case .basic:
                if value < lower - tolerance || value > upper + tolerance {
                    defects.append("\(name) basic at \(value) outside [\(lower), \(upper)]")
                }
                if abs(cost) > tolerance { defects.append("\(name) basic with the reduced cost \(cost)") }
            case .atLower:
                if !(abs(value - lower) <= tolerance) { defects.append("\(name) atLower at \(value), lower bound \(lower)") }
                if cost < -tolerance { defects.append("\(name) atLower with the reduced cost \(cost)") }
            case .atUpper:
                if !(abs(value - upper) <= tolerance) { defects.append("\(name) atUpper at \(value), upper bound \(upper)") }
                if cost > tolerance { defects.append("\(name) atUpper with the reduced cost \(cost)") }
            case .fixed:
                if lower != upper || !(abs(value - lower) <= tolerance) {
                    defects.append("\(name) fixed at \(value) in [\(lower), \(upper)]")
                }
            case .free:
                if lower != -inf || upper != inf || value != 0 || abs(cost) > tolerance {
                    defects.append("\(name) free at \(value) in [\(lower), \(upper)] with the reduced cost \(cost)")
                }
            }
        }
        return defects
    }

    /// The four forms of `expandBasis` on one reduced basis: statuses alone, with the
    /// point, with the duals, with both.
    static func fourForms(_ pre: Presolve, _ basis: Basis, duals: [Double], primal: [Double]) -> [Basis] {
        [
            pre.expandBasis(basis), pre.expandBasis(basis, primal: primal), pre.expandBasis(basis, duals: duals),
            pre.expandBasis(basis, duals: duals, primal: primal),
        ]
    }

    /// The step records the box of the kept column on both sides of it: on the hand model
    /// x1 had [0, 5] and has [1, 2]; in the fixed case [0, 2] and [2, 2]. The basis reads
    /// the first pair for the status of a kept column on a bound of its own, and the
    /// second for whether a status can name the end.
    @Test func theStepRecordsTheBoxOfTheKeptColumnOnBothSides() {
        let hand = Self.doubletonSteps(Self.doubletonAlone(Self.doubletonModel()).steps)
        #expect(hand.count == 1)
        if let record = hand.first?.record {
            #expect(record.keptLower == 0 && record.keptUpper == 5, "\(record)")
            #expect(record.keptLowerAfter == 1 && record.keptUpperAfter == 2, "\(record)")
        }
        let lp = denseLP(
            rows: [[1, 1, 0], [0, 1, 1]], rl: [4, -inf], ru: [4, 100], c: [0, 1, 0], xl: [0, 0, 0], xu: [2, 2, 10])
        let fixed = Self.doubletonSteps(Self.doubletonAlone(lp).steps)
        #expect(fixed.count == 1)
        if let record = fixed.first?.record {
            #expect(record.keptLower == 0 && record.keptUpper == 2, "\(record)")
            #expect(record.keptLowerAfter == 2 && record.keptUpperAfter == 2, "\(record)")
            #expect(record.lowerFromRemoved && !record.upperFromRemoved, "\(record)")
        }
    }

    /// The hand model of row MPR-04.3 (`Y8_example` in the Lean file). The reduced problem
    /// `min −5·x1 + 2·x2 + 17`, `−x1 + x2 ≤ 6`, `x1 − x2 ≥ −3`, x1 in [1, 2], x2 ≥ 0 has
    /// the optimal basis x1 on its upper bound, x2 on its lower one, both logicals basic,
    /// the duals 0. The upper end 2 of x1 is the lower bound 0 of x0: x1 comes back
    /// basic, x0 on its lower bound with the reduced cost 5/2, the equation's logical
    /// `.fixed` with the dual 1/2. That basis is optimal, in all four forms: the status
    /// names the end, so the duals are not asked (`Y7_duals_only_matter_when_fixed`).
    @Test func theHandModelsExpandedBasisIsOptimal() {
        let lp = Self.doubletonModel()
        let (pre, _) = Self.doubletonAlone(lp)
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else {
            Issue.record("the reduced problem has \(pre.reduced.n) columns and \(pre.reduced.m) rows")
            return
        }
        let reducedBasis = Basis(status: [.atUpper, .atLower, .basic, .basic], basic: [2, 3])
        #expect(Self.doubletonBasisDefects(pre.reduced, reducedBasis, x: [2, 0], y: [0, 0]).isEmpty, "the reduced basis is not optimal")
        let x = pre.expandPrimal([2, 0])
        let y = pre.expandDual([0, 0])
        #expect(x == [0, 2, 0] && y == [0.5, 0, 0], "\(x) \(y)")
        for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: [2, 0]).enumerated() {
            #expect(basis.status == [.atLower, .basic, .atLower, .fixed, .basic, .basic], "form \(form): \(basis.status)")
            let defects = Self.doubletonBasisDefects(lp, basis, x: x, y: y)
            #expect(defects.isEmpty, "form \(form): \(defects)")
        }
    }

    /// A transferred end with and without duals (`exT` in the Lean file): `x0 + x1 = 4`,
    /// x0 in [0, 2], x1 in [0, 5], so x1 is in [2, 4] after the step, both ends from x0.
    /// With the cost +x1 the reduced optimum has x1 on its lower end: x1 comes back basic
    /// and x0 on its upper bound, which made that end. With −x1, x1 is on its upper end
    /// and x0 on its lower bound. The same statuses without duals; optimal with them.
    @Test func aTransferredEndMakesTheKeptColumnBasicWithAndWithoutDuals() {
        for (cost, end, value) in [(1.0, BasisStatus.atLower, 2.0), (-1.0, .atUpper, 4.0)] {
            let (lp, pre) = Self.fixedCase(cost: cost, box1: (0, 5))
            guard pre.reduced.n == 2 && pre.reduced.m == 1 else { continue }
            #expect(pre.reduced.xl.first == 2 && pre.reduced.xu.first == 4, "\(pre.reduced.xl) \(pre.reduced.xu)")
            let reducedBasis = Basis(status: [end, .atLower, .basic], basic: [2])
            #expect(Self.doubletonBasisDefects(pre.reduced, reducedBasis, x: [value, 0], y: [0]).isEmpty, "cost \(cost): the reduced basis is not optimal")
            let x = pre.expandPrimal([value, 0])
            let y = pre.expandDual([0])
            #expect(x == [4 - value, value, 0] && y == [cost, 0], "cost \(cost): \(x) \(y)")
            let ofRemoved: BasisStatus = cost > 0 ? .atUpper : .atLower
            for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0], primal: [value, 0]).enumerated() {
                #expect(basis.status == [ofRemoved, .basic, .atLower, .fixed, .basic], "cost \(cost), form \(form): \(basis.status)")
                let defects = Self.doubletonBasisDefects(lp, basis, x: x, y: y)
                #expect(defects.isEmpty, "cost \(cost), form \(form): \(defects)")
            }
        }
    }

    /// The fixed case (`exF` in the Lean file; point 2 of what the proofs change): x1 is
    /// in [2, 2] after the step, the lower end from the upper bound of x0, the upper end
    /// its own bound. No status names the end; with duals the sign of the reduced cost of
    /// x1 does, whatever the reduced basis calls the column (`.fixed`, `.atLower`,
    /// `.atUpper`):
    ///
    /// - cost +x1 (the lower end, x0's): x1 basic, x0 `.atUpper`;
    /// - cost −x1 (the upper end, its own): x0 basic, x1 `.atUpper`, by its bounds [0, 2]
    ///   before the step, and not the `.fixed` of the reduced basis.
    ///
    /// Each is an optimal basis with the duals `expandDual` gives. Without duals the own
    /// end is taken, for both costs: a basis of the point that is not optimal for +x1 (x1
    /// on its upper bound with the reduced cost 1 of x0 basic: `Y7_fixed_case_undecided`),
    /// so no zero iterations are promised there.
    @Test func theFixedCaseTakesTheEndByTheSignOfTheReducedCost() {
        for cost in [1.0, -1.0] {
            let (lp, pre) = Self.fixedCase(cost: cost)
            guard pre.reduced.n == 2 && pre.reduced.m == 1 else { continue }
            let x = pre.expandPrimal([2, 0])
            let y = pre.expandDual([0])
            let own: [BasisStatus] = [.basic, .atUpper, .atLower, .fixed, .basic]
            let transferred: [BasisStatus] = [.atUpper, .basic, .atLower, .fixed, .basic]
            for ofKept in [BasisStatus.fixed, .atLower, .atUpper] {
                let label = "cost \(cost), x1 \(ofKept) in the reduced basis"
                let reducedBasis = Basis(status: [ofKept, .atLower, .basic], basic: [2])
                let forms = Self.fourForms(pre, reducedBasis, duals: [0], primal: [2, 0])
                // With duals: forms 2 and 3.
                for form in [2, 3] {
                    #expect(forms[form].status == (cost > 0 ? transferred : own), "\(label), form \(form): \(forms[form].status)")
                    let defects = Self.doubletonBasisDefects(lp, forms[form], x: x, y: y)
                    #expect(defects.isEmpty, "\(label), form \(form): \(defects)")
                }
                // Without duals: forms 0 and 1, the own end; a basis of the point.
                for form in [0, 1] {
                    #expect(forms[form].status == own, "\(label), form \(form): \(forms[form].status)")
                    let defects = Self.doubletonBasisDefects(lp, forms[form], x: x, y: y, dualSide: false)
                    #expect(defects.isEmpty, "\(label), form \(form): \(defects)")
                }
            }
        }
    }

    /// A kept column that is basic, free or on a bound of its own leaves the removed
    /// column basic and keeps its status. A confirmation: the placeholder of MPR-03 had
    /// the removed column basic in every case.
    @Test func aKeptColumnOffTheTransferredEndsLeavesTheRemovedColumnBasic() {
        // Both ends of x1 its own: x0 in [−20, 20].
        let (pre, _) = Self.doubletonAlone(Self.doubletonModel(box0: (-20, 20)))
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else { return }
        for ofKept in [BasisStatus.basic, .atLower, .atUpper, .free] {
            let reducedBasis = Basis(
                status: [ofKept, .atLower, .basic, ofKept == .basic ? .atLower : .basic],
                basic: ofKept == .basic ? [0, 2] : [2, 3])
            for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: [0, 0]).enumerated() {
                #expect(basis.status.count == 6 && basis.status.filter { $0 == .basic }.count == 3, "\(ofKept), form \(form): \(basis.status)")
                #expect(basis.status.prefix(4) == [.basic, ofKept, .atLower, .fixed], "\(ofKept), form \(form): \(basis.status)")
            }
        }
    }

    /// Point 4 of what the proofs change, first half: a row without bounds does not reach
    /// the reduced problem under rules that hold P2 (`.redundantRows`), so the doubleton
    /// postsolve does not meet its logical. A confirmation.
    @Test func aRowWithoutBoundsLeavesBeforeTheDoubletonPostsolveCouldMeetIt() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [1, 0, 1]], rl: [4, -inf, -inf], ru: [4, 10, inf], c: [3, 1, 2],
            xl: [0, 0, 0], xu: [2, 5, 9])
        for rules in [Presolve.Options.Rules.milp, [.redundantRows, .doubletonEquations]] {
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: rules))
            #expect(!pre.rowOrigin.contains(2), "\(pre.rowOrigin)")
            #expect(pre.statistics.fired(.redundantRows) >= 1, "\(pre.statistics)")
        }
    }

    /// Point 4, second half: what is written where such a row does reach the rule (rules
    /// without P2). The logical of a row without bounds that is nonbasic `.free` keeps
    /// that status, and its dual 0 stays right; but the status is not the point's: with
    /// the removed column in the row, its activity in the problem as given is `a_rj·p`
    /// more than in the reduced problem (`Y5_free_row_refuted`), here 4 where the reduced
    /// row has 0. A hint for the engine, as the doc comment of `expandBasis(_:)` says. A
    /// confirmation: the step leaves that logical alone, as the placeholder did.
    @Test func aRowWithoutBoundsThatReachesTheRuleKeepsItsLogicalAsAHint() {
        let lp = denseLP(
            rows: [[1, 2, 0], [1, 1, 1], [0, 1, -1]], rl: [4, -inf, -3], ru: [4, inf, inf], c: [3, 1, 2],
            xl: [-20, 0, 0], xu: [20, 5, inf])
        let (pre, _) = Self.doubletonAlone(lp)
        guard pre.reduced.n == 2 && pre.reduced.m == 2 else { return }
        let reducedBasis = Basis(status: [.basic, .basic, .free, .atLower], basic: [0, 1])
        let reducedX = [1.5, 1.5]
        #expect(pre.reduced.rowActivity(reducedX)[0] == 0)
        let x = pre.expandPrimal(reducedX)
        #expect(lp.rowActivity(x)[1] == 4, "\(lp.rowActivity(x))")
        for (form, basis) in Self.fourForms(pre, reducedBasis, duals: [0, 0], primal: reducedX).enumerated() {
            #expect(basis.status == [.basic, .basic, .basic, .fixed, .free, .atLower], "form \(form): \(basis.status)")
        }
        #expect(pre.expandDual([0, 0])[1] == 0)
    }

    /// The presolve of `lp` in mode `.reduceMILP` under `rules`, as `Presolve.run` makes
    /// it, with its steps; `nil` where the passes call the problem infeasible.
    static func doubletonRun(
        _ lp: CompiledLP, rules: Presolve.Options.Rules
    ) -> (pre: Presolve, steps: [Presolve.Step])? {
        var ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
        guard ws.runPasses(stop: { false }) == nil else { return nil }
        if !ws.impliedFreePromisesHold() {
            ws = PresolveWorkspace(lp, tolerances: .default, mode: .reduceMILP, options: .init(rules: rules))
            ws.takesImpliedFree = false
            guard ws.runPasses(stop: { false }) == nil else { return nil }
        }
        return (ws.assemble(), ws.steps)
    }

    /// Row MPR-04.3: on the 100 planted doubleton instances of MPR-03.7, under the rule
    /// alone and under the rules of v0.1 with it (rows that become singleton rows by a
    /// substitution then leave after it), with the reduced pair that the planted pair
    /// gives and the basis of its statuses:
    ///
    /// - the postsolved pair is dual feasible and complementary to 1e-9;
    /// - the expanded basis has one basic column more for every row that came back, and
    ///   the two columns of every doubleton step have the reduced costs their statuses
    ///   ask for (0 for a basic one, the sign of the bound for a nonbasic one) and, where
    ///   nonbasic, the value of the bound;
    /// - the all-logical basis of the reduced problem expands, in the four forms, to m
    ///   basic columns that factor.
    ///
    /// Counted and printed: the steps by the branch their two statuses show after the
    /// whole expansion, the steps with a kept column whose box is one value, and the
    /// largest |d_j| where the removed column is basic and |d_k| where the kept one is
    /// (the row's 1e-9).
    @Test func doubletonsPostsolveTheBasis() {
        var stepsSeen = 0
        var branches: [String: Int] = [:]
        var oneValue = 0
        var worstRemoved = 0.0
        var worstKept = 0.0
        var worstInfeasibility = 0.0
        var worstComplementarity = 0.0
        var bases = 0
        for seed in UInt64(0)..<100 {
            let planted = PresolveMILPTests.plantedDoubletons(seed).planted
            let lp = planted.lp
            let sets: [(String, Presolve.Options.Rules)] = [
                ("the rule alone", [.doubletonEquations]), ("v0.1 and the rule", Presolve.Options.Rules.v01.union(.doubletonEquations)),
            ]
            for (name, rules) in sets {
                let label = "seed \(seed), \(name)"
                guard let (pre, steps) = Self.doubletonRun(lp, rules: rules) else {
                    Issue.record("\(label): a feasible problem was declared infeasible")
                    continue
                }
                let taken = Self.doubletonSteps(steps)
                stepsSeen += taken.count
                let reducedX = pre.reducePrimal(planted.primal)
                var reducedY = pre.rowOrigin.map { planted.dual[Int($0)] }
                for k in 0..<pre.reduced.m {
                    let onARelaxedSide = (reducedY[k] > 0 && pre.reduced.rl[k] == -inf) || (reducedY[k] < 0 && pre.reduced.ru[k] == inf)
                    if onARelaxedSide { reducedY[k] = 0 }
                }
                let x = pre.expandPrimal(reducedX)
                let y = pre.expandDual(reducedY)
                let d = lp.reducedCosts(forDuals: y)
                let tolerance = 1e-9
                let activity = lp.rowActivity(x)
                var infeasibility = 0.0
                var complementarity = 0.0
                for j in 0..<lp.n {
                    if d[j] > tolerance {
                        if lp.xl[j] == -inf { infeasibility = max(infeasibility, d[j]) }
                        complementarity = max(complementarity, abs(x[j] - lp.xl[j]))
                    }
                    if d[j] < -tolerance {
                        if lp.xu[j] == inf { infeasibility = max(infeasibility, -d[j]) }
                        complementarity = max(complementarity, abs(lp.xu[j] - x[j]))
                    }
                }
                for i in 0..<lp.m {
                    if y[i] > tolerance {
                        if lp.rl[i] == -inf { infeasibility = max(infeasibility, y[i]) }
                        complementarity = max(complementarity, abs(activity[i] - lp.rl[i]))
                    }
                    if y[i] < -tolerance {
                        if lp.ru[i] == inf { infeasibility = max(infeasibility, -y[i]) }
                        complementarity = max(complementarity, abs(lp.ru[i] - activity[i]))
                    }
                }
                worstInfeasibility = max(worstInfeasibility, infeasibility)
                worstComplementarity = max(worstComplementarity, complementarity)
                #expect(infeasibility <= 1e-9, "\(label): dual infeasibility \(infeasibility)")
                #expect(complementarity <= 1e-9, "\(label): complementarity violation \(complementarity)")

                // The statuses of the reduced point, and the basis they expand to.
                var ofPoint = [BasisStatus](repeating: .basic, count: pre.reduced.n + pre.reduced.m)
                for k in 0..<pre.reduced.n {
                    if pre.reduced.xl[k] == pre.reduced.xu[k] {
                        ofPoint[k] = .fixed
                    } else if reducedX[k] == pre.reduced.xl[k] {
                        ofPoint[k] = .atLower
                    } else if reducedX[k] == pre.reduced.xu[k] {
                        ofPoint[k] = .atUpper
                    }
                }
                let basic = ofPoint.indices.filter { ofPoint[$0] == .basic }.map { Int32($0) }
                let expanded = pre.expandBasis(Basis(status: ofPoint, basic: basic), duals: reducedY, primal: reducedX)
                let basics = expanded.status.filter { $0 == .basic }.count
                #expect(
                    basics == basic.count + lp.m - pre.reduced.m,
                    "\(label): \(basics) basic from \(basic.count), \(lp.m - pre.reduced.m) rows back")
                for step in taken {
                    let ofRemoved = expanded.status[step.removed]
                    let ofKept = expanded.status[step.kept]
                    #expect(expanded.status[lp.n + step.row] == .fixed, "\(label), row \(step.row): \(expanded.status[lp.n + step.row])")
                    if step.record.keptLowerAfter == step.record.keptUpperAfter { oneValue += 1 }
                    if ofRemoved == .basic {
                        branches[ofKept == .basic ? "x_j basic, x_k basic" : "x_j basic, x_k \(ofKept)", default: 0] += 1
                        worstRemoved = max(worstRemoved, abs(d[step.removed]))
                    } else {
                        branches["x_j \(ofRemoved), x_k \(ofKept)", default: 0] += 1
                        if ofKept == .basic { worstKept = max(worstKept, abs(d[step.kept])) }
                    }
                    for column in [step.removed, step.kept] {
                        let scale = max(1, abs(x[column]))
                        switch expanded.status[column] {
                        case .basic:
                            #expect(abs(d[column]) <= 1e-9, "\(label), column \(column): basic with the reduced cost \(d[column])")
                        case .atLower:
                            #expect(d[column] >= -1e-9, "\(label), column \(column): atLower with the reduced cost \(d[column])")
                            #expect(abs(x[column] - lp.xl[column]) <= 1e-9 * scale, "\(label), column \(column): atLower at \(x[column]), bound \(lp.xl[column])")
                        case .atUpper:
                            #expect(d[column] <= 1e-9, "\(label), column \(column): atUpper with the reduced cost \(d[column])")
                            #expect(abs(x[column] - lp.xu[column]) <= 1e-9 * scale, "\(label), column \(column): atUpper at \(x[column]), bound \(lp.xu[column])")
                        case .fixed:
                            #expect(lp.xl[column] == lp.xu[column], "\(label), column \(column): fixed in [\(lp.xl[column]), \(lp.xu[column])]")
                        case .free:
                            #expect(abs(d[column]) <= 1e-9, "\(label), column \(column): free with the reduced cost \(d[column])")
                        }
                    }
                }

                // The all-logical basis of the reduced problem, in the four forms.
                let logicals = Basis.allLogical(for: pre.reduced)
                for (form, basis) in Self.fourForms(pre, logicals, duals: reducedY, primal: reducedX).enumerated() {
                    bases += 1
                    let count = basis.status.filter { $0 == .basic }.count
                    #expect(count == lp.m && Set(basis.basic).count == lp.m, "\(label), form \(form): \(count) basic of \(lp.m)")
                    #expect(Self.doubletonBasisFactors(basis, of: lp), "\(label), form \(form): the basis does not factor")
                }
            }
        }
        print(
            "MPR-04.3 doubletonsPostsolveTheBasis: \(stepsSeen) doubleton steps on the 100 instances (two rule sets); by the "
                + "two statuses after the expansion: \(branches.sorted { $0.key < $1.key }); kept column in a box of one value: "
                + "\(oneValue); largest |d_j| of a basic removed column \(worstRemoved), largest |d_k| of a kept column made "
                + "basic \(worstKept); worst dual infeasibility \(worstInfeasibility), worst complementarity "
                + "\(worstComplementarity); \(bases) all-logical bases expanded")
        #expect(stepsSeen >= 400 && bases == 800, "\(stepsSeen) steps, \(bases) bases")
    }
}
