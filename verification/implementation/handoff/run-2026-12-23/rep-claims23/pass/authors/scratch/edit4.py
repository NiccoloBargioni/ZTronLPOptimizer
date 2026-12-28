S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex+ProvedAnswers.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:90]); t=t.replace(old,new)
# the wrapped doc comment of FurtherRun
rep('''    /// A run that a solve makes where the run without scaling of §4.2 left no answer, or one that its own duals do
    /// not prove: on the same problem, the one before scaling, scaled by `scaling`, by `method`. One with a `tolerance` goes on from the basis of the
    /// scaled run's answer, at that feasibility tolerance; one without starts anew, at the solve's own.
''','''    /// A run that a solve makes where the run without scaling of §4.2 left no answer, or one that nothing proves: on
    /// the same problem, the one before scaling, scaled by `scaling`, by `method`. One with a `tolerance` goes on
    /// from the basis of the scaled run's answer, at that feasibility tolerance; one without starts anew, at the
    /// solve's own.
''')
rep('''    /// `isPresolved` says that a presolve changed `lp`. Two claims about such a problem have a step of their own,
    /// which asks the problem as given, and are left to it: an "unbounded" that no ray proves
    /// (`unverifiedReducedRay`), and an "infeasible", whose further runs come after that step, where the claim
    /// would stand because the problem as given has no answer (`solveReduced`).
''','''    /// `isPresolved` says that a presolve changed `lp`. Two claims about such a problem have steps of their own,
    /// which ask the problem as given, and are left to them: an "unbounded" that no ray proves
    /// (`unverifiedReducedRay`), and an "infeasible" (`mappedCertificate`, `reducedClaimIsWithinRounding`). Where
    /// those steps leave the "infeasible" standing, `solveReduced` asks the further runs after them.
''')
old=t[t.index("    /// **What an answer is not replaced for is a proof beside it.**"):t.index("    func unlessAProofContradicts(\n")]
rep(old,'''    /// **A proof beside an answer is no reason to replace it.** Most optima without a proof are right, and the proved
    /// one beside them can have the larger error in its last places. So an optimum is replaced only where the two
    /// are worth more than `checkTolerance` of the objective apart. The proved one is then right and the other is
    /// not: it is worth more by that than a point is, or less than any point is (`a_replaced_value_is_no_optimum` in
    /// `verification/lean/ProofBesideAnAnswer.lean`). An "infeasible" is replaced only where its certificate does not
    /// shut the proved point out (`shutsOut`): a problem without a point can have some within the tolerances, with
    /// duals that prove what they are worth.
    ///
    /// Where nothing contradicts `ended` it is the answer as it was, with the work and the warnings of the runs
    /// that were made, and a warning that says so. An "unbounded" is not asked. A problem that arrived with scale
    /// factors is left alone, and so is the answer of a solve that is told to stop.
''')
old=t[t.index("    /// Whether `run`, an optimum of `lp` that its own duals prove, says that `ended` is wrong"):t.index("    /// Whether the certificate `ray` of \"infeasible\" shows that the point `x` is none of `lp`")]
rep(old,'''    /// Whether `run`, an optimum of `lp` that its own duals prove, says that `ended` is wrong: an optimum that is
    /// worth more than the checker's tolerance more or less, or an "infeasible" whose certificate does not shut the
    /// point of `run` out.
    ///
    /// Not where `run` is worth less than a point can be: its point is one within the checker's tolerance, and what
    /// it misses a side by can be worth more than the objective
    /// (`a_value_below_the_floor_is_no_optimum` in `verification/lean/ProofBesideAnAnswer.lean`). The duals of
    /// either answer put a floor under every point no farther out than the two (`CompiledLP.dualBound(y:near:missing:)`),
    /// and a proved value below one of them by more than the tolerance says nothing about the other answer.
    func contradicts(_ run: SimplexOutcome, _ ended: SimplexOutcome, on lp: CompiledLP) -> Bool {
        let value = lp.internalObjective(at: run.x)
        let room = Self.allowedByTheCheck(value)
        let missing = MissingColumnBounds(reach: 1, implied: lp.impliedColumnBounds)
        /// Whether the duals `y` put a floor under the points as far out as `reach` that `value` lies below.
        func liesBelowTheFloor(of y: [Double], near reach: [Double]) -> Bool {
            lp.dualBound(y: y, near: reach, missing: missing).map { value < $0 - room } ?? false
        }
        switch ended.status {
        case .optimal:
            guard !(Swift.abs(lp.internalObjective(at: ended.x) - value) <= room) else { return false }
            let farther = zip(ended.x, run.x).map { Swift.max(Swift.abs($0), Swift.abs($1)) }
            return ![run.y, ended.y].contains { liesBelowTheFloor(of: $0, near: farther) }
        case .infeasible:
            guard let ray = ended.dualRay, !liesBelowTheFloor(of: run.y, near: run.x) else { return false }
            return !Self.shutsOut(run.x, by: ray, on: lp, tolerance: tolerances.primalFeasibility)
        case .unbounded, .cutoff, .iterationLimit, .stopped, .numericalFailure: return false
        }
    }

''')
open(p,'w').write(t)
p=S+'Simplex.swift'; t=open(p).read()
rep('''        // engine's checks: that claim is the answer then, and a warning says so. An "infeasible" of the run
        // without scaling, after a scaled run that had ended optimal, is asked for its proof before that: an
        // optimum of the reduced problem that contradicts it is the answer in its place
        // (`unlessAProofContradicts`).
''','''        // engine's checks: that claim is the answer then, and a warning says so. Before that an "infeasible" of the
        // run without scaling, beside a scaled run that had ended optimal, is held against what further runs on the
        // reduced problem prove: an optimum that contradicts it takes its place (`unlessAProofContradicts`).
''')
rep('''                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        // The answer would be "unbounded" from presolve's record of a column that improves
''','''                sink: sink, started: started, deadline: deadline, warnings: warnings,
                defenses: outcome.defenses)
        }
        // An "infeasible" of a problem that the rules of v0.1 alone presolved has no step above that asks it again.
        // The run without scaling can have made it as well, and it is held against the same further runs.
        if claim == nil, !pre.isIdentityMapping, let scaledRun, case .infeasible = outcome.status {
            outcome = try await unlessAProofContradicts(
                outcome, first: scaledRun, on: reduced, context: context, sink: sink, gate: &gate)
        }
        // The answer would be "unbounded" from presolve's record of a column that improves
''')
open(p,'w').write(t)
