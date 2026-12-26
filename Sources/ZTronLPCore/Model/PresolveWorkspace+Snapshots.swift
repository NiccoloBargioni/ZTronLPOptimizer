// What an audited presolve run keeps of itself (specification v0.2 §13.1, defense D1, step
// DEF-01.7). `PresolveWorkspace.record(_:rule:boundsTightened:)`, the one place where a rule's
// step is recorded, calls `keepSnapshot(after:rule:)` for a step of a run that has a trail, after
// the rule changed the working state; `Presolve.run` reads `snapshots()` at the end of the run.

extension PresolveWorkspace {
    /// The working state as it is: the column bounds, the costs and the objective constant, the
    /// row bounds and the active flags, with `rule` as the rule that led to it.
    private func snapshot(_ rule: Presolve.Options.Rules) -> Presolve.Snapshot {
        Presolve.Snapshot(
            xl: xl, xu: xu, c: c, c0: c0, rl: rl, ru: ru, columnActive: columnActive, rowActive: rowActive, rule: rule)
    }

    /// Leaves the working state that `step`, recorded last and by `rule`, led to in the run's
    /// trail.
    ///
    /// Nothing is kept past `CoreConstants.snapshotBudget` (steps × (m + n)), nor in a run
    /// that records a doubleton equation, which rewrites entries of the matrix that a
    /// snapshot does not hold: the trail is dropped and the run has no snapshots.
    mutating func keepSnapshot(after step: Presolve.Step, rule: Presolve.Options.Rules) {
        guard trail?.states != nil else { return }
        var fits = steps.count * (lp.m + lp.n) <= CoreConstants.snapshotBudget
        if case .doubleton = step { fits = false }
        let state = fits ? snapshot(rule) : nil
        trail?.keep(state)
    }

    /// The snapshots of the run, which has ended: one before each step and the state the
    /// reduced problem is built from. `nil` where it kept none.
    func snapshots() -> [Presolve.Snapshot]? {
        trail?.snapshots(of: lp, endingIn: snapshot([]))
    }
}
