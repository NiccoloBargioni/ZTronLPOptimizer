p='Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift'
s=open(p).read()
def rep(old,new):
    global s
    assert s.count(old)==1, old
    s=s.replace(old,new,1)

# Finding 5: the hypothesis of `stepWorkLimit`, in the three comments that state the bound.
rep('''    /// The most that one `step()` adds to `work` on this problem: the columns a move draws,
    /// the columns and the rows once each for a candidate and a rescaling, and four passes
    /// over the stored entries (the first step's recomputation of every column, the rows
    /// walked, the columns recomputed, and a rescaling's recomputation).
''','''    /// The most that one `step()` adds to `work` when no column of `lp.a` has two stored
    /// entries in one row, which is true of every matrix built by `SparseCSC.fromTriplets`
    /// or by `compile`: the columns a move draws, the columns and the rows once each for a
    /// candidate and a rescaling, and four passes over the stored entries (the first step's
    /// recomputation of every column, the rows walked, the columns recomputed, and a
    /// rescaling's recomputation). With D the most stored entries a column has in one row,
    /// the bound is samples + n + m + (3 + D)·nnz (`verification/lean/FeasibilityJumpWork.lean`,
    /// `step_le_D`; `dup_counterexample` is a column that repeats a row and passes this limit).
''')
rep('''    /// - The work: no step begins once `work` has reached `budget`. A step is not cut short,
    ///   so `work` at return is below `budget + stepWorkLimit`; when the start alone has
    ///   used the budget up, or the budget is 0 or below, no step is taken.
''','''    /// - The work: no step begins once `work` has reached `budget`. A step is not cut short,
    ///   so `work` at return is below `budget + stepWorkLimit` when no column has two stored
    ///   entries in one row and the budget is above −(samples + n + m + 3·nnz); when the
    ///   start alone has used the budget up, or the budget is 0 or below, no step is taken.
''')
rep('''    /// as `run(budget:gate:)` says; so the work of all runs is at least the budget, unless a
    /// stop ends the search, and below the budget plus `stepWorkLimit`. A run costs at least
    /// 1 work unless it is stopped, so the search ends.
''','''    /// as `run(budget:gate:)` says; so the work of all runs is at least the budget, unless a
    /// stop ends the search, and below the budget plus `stepWorkLimit` when no column of
    /// `lp.a` has two stored entries in one row. A run costs at least 1 work unless it is
    /// stopped, so the search ends.
''')
# Finding 6: what a refused point does.
rep('''    /// its point on `lp` at the feasibility tolerance of `tolerances`. A restart finds its
    /// start point again and it is not kept twice; a point the rule refuses is dropped and
    /// does not stand in the way of a later one. The rule is asked once for each candidate
''','''    /// its point on `lp` at the feasibility tolerance of `tolerances`. A restart finds its
    /// start point again and it is not kept twice; a point the rule refuses is dropped and
    /// does not raise the bar of later runs; within its own run it does, and the next run
    /// starts from it when it was its run's last kept candidate. The rule is asked once for
    /// each candidate
''')
# Repair 1, the comments that described the running sum as a candidate's objective.
rep('''    /// A point at which no row is violated: the value of every column, and c·x there in the
    /// minimization form and without the constant, as the run's `objective` had it.
    struct Candidate: Sendable, Equatable {
        /// The value of every column.
        let values: [Double]
        /// The run's `objective` at the point.
        let objective: Double
''','''    /// A point at which no row is violated: the value of every column, and c·x there in the
    /// minimization form and without the constant, summed over the columns in their order
    /// when the point was stored.
    struct Candidate: Sendable, Equatable {
        /// The value of every column.
        let values: [Double]
        /// c·x of `values`, without the constant of the objective.
        let objective: Double
''')
rep('''    /// magnitude. Any finite objective improves on `+∞`, which stands for no candidate. The
    /// rounding of a running objective is far below that margin, so it does not decide.
''','''    /// magnitude. Any finite objective improves on `+∞`, which stands for no candidate. The
    /// objectives compared are those of candidates, each the cost of its own point.
''')
open(p,'w').write(s)

p='Sources/ZTronLPBranchAndBound/Constants.swift'
s=open(p).read()
old='''    /// Protects: the list of candidates from one entry for every local minimum of a search
    /// that improves by rounding or by a hair, each a copy of the point; and the order of
    /// the list from the rounding of a running objective. The number of HiGHS
    /// (`kMinRelativeObjectiveImprovement`).
'''
assert s.count(old)==1
s=s.replace(old,'''    /// Protects: the list of candidates from one entry for every local minimum of a search
    /// that improves by a hair, each a copy of the point. The number of HiGHS
    /// (`kMinRelativeObjectiveImprovement`).
''',1)
open(p,'w').write(s)
