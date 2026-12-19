# Step CUT-22.2, run inside apply.py (its `replace`, `append`, `kit`, `mode` and the file names).
# There is no stub: the red run is the tests against the loop as it was.

if mode == "tests":
    append(TESTS, kit("cut22.2-tests.swift"))
    # A test of the review of CUT-20 whose premise was "before CUT-22": brought up to date.
    replace(
        GAPS,
        """    /// Finding 4: with `mir` alone the search enters the cut loop (`anyFamilyOn`), which finds
    /// nothing before CUT-22 and ends without a round; the answer is that of `.none`, and the
    /// time of the loop is in the summary.
    @Test func mirAloneEntersTheLoopAndFindsNothing() async throws {
        let lp = Self.mixedModel(0)
        let off = try await BranchAndBound(cuts: .none).solve(lp)
        let on = try await BranchAndBound(cuts: Cuts(gomory: false, knapsackCover: false, mir: true)).solve(lp)
        #expect(on.status == off.status && on.objectiveValue == off.objectiveValue && off.cuts == .empty)
        #expect(on.cuts.rounds == 0 && on.cuts.separated.isEmpty && on.cuts.applied.isEmpty && on.cuts.kept == 0)
        #expect(on.cuts.seconds > 0 && on.cuts.lpIterations == 0)
    }
""",
        """    /// Finding 4: with `mir` alone the search enters the cut loop (`anyFamilyOn`); the answer
    /// is that of `.none`, and the time of the loop is in the summary. (Before CUT-22 the loop
    /// found nothing and ended without a round; since CUT-22.2 it separates, and what it finds
    /// is of the family `.mir` alone. On this model the point of the root gives no cut.)
    @Test func mirAloneEntersTheLoop() async throws {
        let lp = Self.mixedModel(0)
        let off = try await BranchAndBound(cuts: .none).solve(lp)
        let on = try await BranchAndBound(cuts: Cuts(gomory: false, knapsackCover: false, mir: true)).solve(lp)
        #expect(on.status == off.status && off.cuts == .empty)
        if let with = on.objectiveValue, let without = off.objectiveValue {
            #expect(abs(with - without) <= 1e-6, "\\(with), \\(without)")
        } else {
            #expect(on.objectiveValue == nil && off.objectiveValue == nil)
        }
        #expect(on.cuts.separated.keys.allSatisfy { $0 == .mir } && on.cuts.applied.keys.allSatisfy { $0 == .mir })
        #expect(on.cuts.gomoryRowsRefused.isEmpty && on.cuts.seconds > 0)
    }
""")
elif mode == "final":
    replace(
        LOOP,
        """                lp: lp, x: x, feasibility: tolerances.primalFeasibility, minEfficacy: options.minEfficacy,
                gate: &gate)
        }
        return found
""",
        """                lp: lp, x: x, feasibility: tolerances.primalFeasibility, minEfficacy: options.minEfficacy,
                gate: &gate)
        }
        if options.isOn(.mir), gate.pendingStop == nil {
            found.cuts += MIRCuts.mirCuts(
                lp: lp, x: x, limit: options.maxCutsPerRound, minEfficacy: options.minEfficacy, gate: &gate)
        }
        return found
""")
    replace(
        LOOP,
        """    /// The cuts of the families that `options` switches on, at the point `x` of `basis` on `lp`:
    /// the Gomory cuts first, then the covers.
    ///
    /// - Parameter propagated: `propagatedBounds` of the problem before any cut; read by the
    ///   Gomory separator alone. The covers are cut with the bounds of `lp`.
""",
        """    /// The cuts of the families that `options` switches on, at the point `x` of `basis` on `lp`:
    /// the Gomory cuts first, then the covers, then the mixed-integer rounding cuts (§6.10; row
    /// CUT-22.2).
    ///
    /// The mixed-integer rounding cuts are `MIRCuts.mirCuts` with `options.maxCutsPerRound` as
    /// the most start rows it tries (§6.10: "per round at most `maxCutsPerRound` starting rows")
    /// and `options.minEfficacy` for its cleaning. They read the rows of `lp` as it stands, so
    /// from the second round on the cuts of the rounds before are rows to start from and rows to
    /// add like any other. They are cut for exact points: what a point admitted with
    /// `tolerances` can miss one by is in `MIRCuts.mirCut` (specification v0.2 §13.17, item 50
    /// (a)), and nothing of `tolerances` reaches them. A row that gives no such cut is not
    /// counted: `refused` has the Gomory rows alone.
    ///
    /// - Parameter propagated: `propagatedBounds` of the problem before any cut; read by the
    ///   Gomory separator alone. The covers and the mixed-integer rounding cuts are cut with the
    ///   bounds of `lp`.
""")
    replace(
        LOOP,
        """    /// `separate` under a gate (row CUT-16.1): a stop that the gate reports ends the separation
    /// of the family that is running, with the cuts found so far, and the covers are not tried
    /// after it. The loop's next check throws the stop.
""",
        """    /// `separate` under a gate (row CUT-16.1): a stop that the gate reports ends the separation
    /// of the family that is running, with the cuts found so far, and no family after it is
    /// tried. The loop's next check throws the stop.
""")
    replace(
        LOOP,
        """    ///   - tolerances: those of the search. The covers and the propagated bounds keep every
    ///     point that the search admits with these, so a caller with looser ones must say so:
    ///     there is no default. The re-solve has tolerances of its own.
""",
        """    ///   - tolerances: those of the search. The covers and the propagated bounds keep every
    ///     point that the search admits with these, so a caller with looser ones must say so:
    ///     there is no default. The mixed-integer rounding cuts do not read them (`separate`).
    ///     The re-solve has tolerances of its own.
""")
    replace(
        CUTS,
        """    /// Separate mixed-integer rounding cuts (§6.10). Off by default: the default is decided by
    /// a measurement (gate G11). Until the cut loop separates them (CUT-22) no cut comes of
    /// it; `anyFamilyOn` counts it all the same, so with it alone the search enters the cut
    /// loop, which ends without a round (for an engine whose state is no basis, after a solve
    /// of the root's LP of its own).
""",
        """    /// Separate mixed-integer rounding cuts (§6.10). Off by default: the default is decided by
    /// a measurement (gate G11). The cut loop separates them after the Gomory cuts and the
    /// covers of a round, from at most `maxCutsPerRound` start rows (`MIRCuts.mirCuts`; row
    /// CUT-22.2). With it alone the search enters the cut loop (`anyFamilyOn`), for an engine
    /// whose state is no basis after a solve of the root's LP of its own.
""")
else:
    sys.exit("mode?")
