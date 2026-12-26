P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def cut(path, start, end, new):
    s=open(P+path).read()
    assert s.count(start)==1, (start[:60], s.count(start))
    i=s.index(start); j=s.index(end, i)
    s=s[:i]+new+s[j:]
    open(P+path,'w').write(s)
F='ZTronLPSimplex/Simplex.swift'
cut(F,'''    /// What a claim of the reduced problem, "infeasible" or "unbounded", is worth''','''    package func mappedCertificate(
''','''    /// What a claim of the reduced problem, "infeasible" or "unbounded", is worth on the problem as given
    /// (`mappedCertificate(of:by:presolve:on:)`).
    package enum MappedCertificate: Sendable {
        /// It holds beyond the tolerances: a solve without presolve has nothing to add.
        case proves
        /// It passes the checks that the engine makes of a claim of its own, and may hold within a tolerance
        /// only: a solve without presolve is asked, and its answer is the answer where it has one.
        case passes
        /// It does not pass them, or it has no ray.
        case fails
    }

    /// What `claim` is worth on `original`, the problem as given: the record that `postsolved` makes of `run`,
    /// the engine's run on the reduced problem of `pre`, with the ray mapped back. Where presolve recorded a
    /// column that improves forever, an "unbounded" comes with that column's ray; where the ray of the run is the
    /// one that proves it, `claim` has that one afterwards.
    ///
    /// It `passes` by the checks of the engine's own claims, with their tolerances. An "infeasible": its ray is
    /// a certificate there (`CompiledLP.farkasCheck(_:)`, which `postsolved` asked), and still is with the sides
    /// of the rows moved out by their rounding (`reducedClaimIsWithinRounding`). An "unbounded": its ray passes
    /// `CompiledLP.rayCheck` at the dual feasibility tolerance, from a point that holds by the engine's
    /// feasibility rule and that the checker of §13.4 accepts.
    ///
    /// That is not enough to skip the second solve. A certificate can hold on the numbers as stored by less than
    /// an optimal answer may miss them by, and a ray within a tolerance can stand beside an optimum. Measured on
    /// 2026-12-26: with every claim that `passes` for an answer, 9 optima of the dual method and 14 of the primal
    /// one became "infeasible" on 6,000 models with nearly parallel rows, and so did both models of
    /// `ReviewPRE14GroupMergedScaleFindingTests`. So a claim `proves` only what the tolerances cannot undo:
    /// - "infeasible" where the certificate holds with every side and every bound moved out by as much as an
    ///   optimal answer may miss them (`withBoundsMovedOut(_:beside:)`): no point within those is one
    ///   (`moved_certificate_proves` in `verification/lean/SideRounding.lean`). What it leaves out is no more
    ///   than rounding (`leavesOutAColumn(_:of:)`), or nothing at all (`proofThatNonePasses`);
    /// - "unbounded" where a ray holds with no tolerance (`CompiledLP.wholeRay(near:)`,
    ///   `hasRayWithNoTolerance(beside:from:on:)`), which `withinTheCheck` asks of every "unbounded", and the
    ///   objective falls along it by more than an optimal answer can overlook
    ///   (`fallsBeyondTheTolerances(along:on:)`).
    ///
    /// On 100,000 answers called optimal, of 237,000 solves of seeded models with the dual, the primal and the
    /// interior-point method, none changed (measured on 2026-12-26). A problem that arrived with scale factors is
    /// not measured, nor one whose caller set a tolerance as wide as the checker's, as in `withinTheCheck`: no
    /// claim `proves` anything there.
    /// O(the stored entries), and for an "unbounded" that is in no whole numbers one factorization.
''')
cut(F,'''    /// `lp` with the sides of every row and the bounds of every column moved out by as much as an optimal answer
''','''    private func withBoundsMovedOut(''','''    /// `lp` with the sides of every row and the bounds of every column moved out by as much as an optimal answer
    /// may miss them at a point as large as `x`. The engine's rule grows with the terms of a row, and an answer
    /// is returned as optimal up to `nearMissFactor` times its tolerance: that share, or the checker's where it is
    /// more, of the largest of 1, the bound, and the row's terms or the column's value at `x`. With the bound
    /// alone, as the checker has it, 10 of 6,000 models with terms of 200 to 1e8 beside sides of about 1 would be
    /// "infeasible" where the second solve ends optimal at a point that the checker refuses, with the warning that
    /// says so (measured on 2026-12-26).
''')
cut(F,'''    /// Whether the objective of `lp` falls along `ray` by more than reduced costs''','''    private func fallsBeyondTheTolerances(''','''    /// Whether the objective of `lp` falls along `ray` by more than an optimal answer can overlook.
    ///
    /// With any row duals y and their reduced costs d the cost along a ray r is the sum of the d_j·r_j and the
    /// y_i·(A·r)_i. Where nothing stops r, a term of the right sign takes nothing off it. Signs that are wrong by
    /// at most τ, for a reduced cost by τ times the size of its cost, take off at most
    /// τ·Σ_j (max(1, |c_j|) + Σ_i |a_ij|)·|r_j| (`the_fall_is_at_most` in `verification/lean/FallBound.lean`). τ is
    /// the checker's tolerance, or the dual feasibility tolerance where that is more.
''')
