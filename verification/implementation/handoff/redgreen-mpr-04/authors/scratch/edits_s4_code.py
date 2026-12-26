P = "Sources/ZTronLPCore/Model/Presolve.swift"
D = "Sources/ZTronLPCore/Model/PresolveRules+Doubleton.swift"
T3 = "Tests/ZTronLPCoreTests/PresolveMILPTests+Doubleton.swift"
EDITS = [
    ("replace", D,
"""        guard tightensWhereItRemoves, rules.contains(.doubletonEquations) else { return nil }""",
"""        guard removing, rules.contains(.doubletonEquations) else { return nil }"""),
    ("replace", D,
"""    /// - Gate: nothing happens unless `rules` holds `.doubletonEquations` and the mode is
    ///   `.reduceMILP` (`tightensWhereItRemoves`). Not in mode `.full`, whatever the rules:
    ///   the rule has no dual postsolve (MPR-04), and a linear program is presolved as
    ///   before, bit for bit. Not in mode `.boundsOnly`: nothing is removed there.
""",
"""    /// - Gate: nothing happens unless `rules` holds `.doubletonEquations` and the mode
    ///   removes rows and columns (`removing`: `.reduceMILP`, and `.full` since MPR-04.4,
    ///   when the postsolve of the step's duals and basis was there: MPR-04.1 to
    ///   MPR-04.3). A run whose rules do not name the member is presolved as before, bit
    ///   for bit. Not in mode `.boundsOnly`: nothing is removed there.
"""),
    ("replace", P,
"""            /// Doubleton equations (reserved).
            public static let doubletonEquations""",
"""            /// Doubleton equations (v0.2 §7.8, groups MPR-03 and MPR-04): an equality row
            /// with two columns left removes one of them by substitution. In the modes
            /// that remove rows and columns: `.reduceMILP` since MPR-03.6, `.full` since
            /// MPR-04.4, with the postsolve of the point, the duals and the basis. Nothing
            /// in mode `.boundsOnly`.
            public static let doubletonEquations"""),
    ("replace", P,
"""            /// The rules of mode `.reduceMILP` (v0.2 §7.7): those of `all`, and doubleton
            /// equations (§7.8; in the pass since MPR-03.6, with a primal postsolve and no
            /// dual one). The rule runs in mode `.reduceMILP` alone: in every other mode a
            /// run under this set does what a run under `all` does.
""",
"""            /// The rules of mode `.reduceMILP` (v0.2 §7.7): those of `all`, and doubleton
            /// equations (§7.8; in the pass since MPR-03.6, with a primal postsolve, and
            /// with the postsolve of the duals and the basis since MPR-04.3). Since
            /// MPR-04.4 a run of mode `.full` under this set takes doubleton equations
            /// too; in mode `.boundsOnly` it does what a run under `all` does.
"""),
    ("replace", T3,
"""    /// The gate: the rule runs in mode `.reduceMILP` when `rules` names it, and nowhere
    /// else. Mode `.full` does not run it whatever the rules (a linear program is presolved
    /// as before), mode `.boundsOnly` removes nothing.
    @Test func theDoubletonRuleRunsInModeReduceMILPAloneAndOnlyWhenNamed() {
        let lp = Self.substitutionModel()
        // The control: here it fires.
        var named = Self.overlayWorkspace(lp, mode: .reduceMILP, rules: .milp)
        #expect(named.doubletonEquations() == nil)
        #expect(named.statistics.fired(.doubletonEquations) == 1)
        for (mode, rules) in [
            (Presolve.Mode.full, Rules.milp), (.boundsOnly, .milp), (.reduceMILP, Rules.milp.subtracting(.doubletonEquations)),
            (.reduceMILP, .all),
        ] {""",
"""    /// The gate: the rule runs in the two modes that remove rows and columns, `.reduceMILP`
    /// and, since MPR-04.4 (when its duals and its basis were there), `.full`, and only
    /// when `rules` names it. Mode `.boundsOnly` removes nothing. (Until MPR-04.4 this was
    /// `theDoubletonRuleRunsInModeReduceMILPAloneAndOnlyWhenNamed`, and pinned that mode
    /// `.full` does not run the rule whatever the rules.)
    @Test func theDoubletonRuleRunsInTheRemovingModesAndOnlyWhenNamed() {
        let lp = Self.substitutionModel()
        // The control: here it fires, in both modes.
        for mode in [Presolve.Mode.reduceMILP, .full] {
            var named = Self.overlayWorkspace(lp, mode: mode, rules: .milp)
            #expect(named.doubletonEquations() == nil)
            #expect(named.statistics.fired(.doubletonEquations) == 1, "\\(mode)")
        }
        for (mode, rules) in [
            (Presolve.Mode.full, Rules.milp.subtracting(.doubletonEquations)), (.boundsOnly, .milp),
            (.reduceMILP, Rules.milp.subtracting(.doubletonEquations)), (.reduceMILP, .all),
        ] {"""),
    ("replace", T3,
"""        // A linear program, and the search's default root presolve: as before.
        for mode in [Presolve.Mode.full, .boundsOnly] {
            for model in [lp, free, Self.pairModel(3, 5, 2, others0: 2, others1: 3)] {
                let named = Presolve.run(model, mode: mode, options: .init(rules: .milp))
                let plain = Presolve.run(model, mode: mode, options: .init(rules: .all))
                #expect(Self.sameBits(named, plain), "\\(mode)")
                #expect(named.statistics.fired(.doubletonEquations) == 0)
            }
        }
""",
"""        // The search's default root presolve: as before. A linear program too where the
        // rules do not name the member; where they do, mode `.full` runs the rule since
        // MPR-04.4 (until then this loop pinned that `.full` under `Rules.milp` gives the
        // bits of `.full` under `Rules.all`, and that the rule fires 0 times there).
        for model in [lp, free, Self.pairModel(3, 5, 2, others0: 2, others1: 3)] {
            let named = Presolve.run(model, mode: .boundsOnly, options: .init(rules: .milp))
            let plain = Presolve.run(model, mode: .boundsOnly, options: .init(rules: .all))
            #expect(Self.sameBits(named, plain), "boundsOnly")
            #expect(named.statistics.fired(.doubletonEquations) == 0)
            let unnamed = Presolve.run(
                model, mode: .full, options: .init(rules: Rules.milp.subtracting(.doubletonEquations)))
            #expect(unnamed.statistics.fired(.doubletonEquations) == 0)
        }
        #expect(Presolve.run(lp, mode: .full, options: .init(rules: .milp)).statistics.fired(.doubletonEquations) == 1)
"""),
    ("replace", T3,
"""            let fullWithTheMember = Presolve.run(lp, mode: .full, options: .init(rules: .milp))
            #expect(Self.sameBits(fullWithTheMember, Presolve.run(lp, mode: .full)), "seed \\(seed): mode .full")
            #expect(
                Self.stepsAfterThePasses(lp, mode: .full, rules: .milp) == Self.stepsAfterThePasses(lp, mode: .full, rules: .all),
                "seed \\(seed): the steps of mode .full")
""",
"""            // MPR-04.4: mode `.full` runs the rule since then where the rules name it (until
            // then these two expectations pinned the bits and the steps of the default for
            // mode `.full` under `Rules.milp`). What stays: without the member, the default.
            let withoutTheMember = Rules.milp.subtracting(.doubletonEquations)
            let fullWithoutTheMember = Presolve.run(lp, mode: .full, options: .init(rules: withoutTheMember))
            #expect(Self.sameBits(fullWithoutTheMember, Presolve.run(lp, mode: .full)), "seed \\(seed): mode .full")
            #expect(
                Self.stepsAfterThePasses(lp, mode: .full, rules: withoutTheMember)
                    == Self.stepsAfterThePasses(lp, mode: .full, rules: .all),
                "seed \\(seed): the steps of mode .full")
"""),
]
