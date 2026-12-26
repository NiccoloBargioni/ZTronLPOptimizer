// The name of an optimum whose point the independent checker refuses (specification v0.2 §13.4;
// §13.17 items 102 and 103). The owner's decision of 2026-12-24 on the choice that item 102 (g)
// put: "Make it a switch, keep optimal with warning as default".

/// What a solve calls an answer that it has proven optimal by its own rules and whose point the
/// independent checker of specification v0.2 §13.4 refuses (`SolveContext.beyondTheCheck`).
///
/// An engine meets the rows of a problem within tolerances that grow with the size of a row's
/// terms. The checker's limit, 1e-6 · max(1, |side|), does not: in a row whose terms reach 1e13
/// and cancel it is finer than one rounding of the terms, and the optimal vertex can miss the
/// side by many times the limit while the solve finds no nearer point. Of the 89 models of that
/// kind that are known (§13.17 item 102) each has a point that the checker accepts, in exact
/// arithmetic, and where the model has an optimum the value of such an answer is that optimum.
/// The answer is the best the solve has, and the two cases are the two names it can have.
///
/// The switch changes the status and nothing else: the point, the objective, the bound, the
/// duals, the warnings and the work of the answer are the same under both. It is asked of the
/// solve that the caller starts. What a strategy runs inside (the root and node LPs of a search,
/// the second solve of a certified postsolve, the members of a portfolio) is asked for the
/// default, so nothing a strategy decides on the way depends on the switch.
public enum BeyondTheCheck: Sendable, Hashable, CaseIterable {
    /// The answer is `.optimal`. Its record says that the checker refuses the point and by how
    /// much: the warning of `Simplex.withinTheCheck` for an LP solve, the event
    /// `.pointRulesDisagreed` and its warning for a search. The default, and what every solve
    /// answered before the switch existed.
    case optimalWithWarning
    /// The answer is `.feasible(stoppedBy: .pointBeyondTheCheck)`: it has its point, and it is
    /// not called optimal. A solve that is asked for this answers `.optimal` only with a point
    /// that its measure of the checker's rule accepts (`Simplex.missByTheCheck` for an LP solve,
    /// `FinalCheck.isAcceptedByTheChecker` for a search and a portfolio).
    case statusOfItsOwn
}

extension SolveContext {
    /// What this solve was asked to call an optimum beyond the check, and the context for
    /// everything that runs inside the solve: the same, asking for the default. A strategy takes
    /// the name once, at the start of its public `solve`, and gives it to its own answer at the
    /// end (`SolveStatus.named`). A strategy that hands its context to one inner strategy whose
    /// answer is its own (`Automatic`, `Conditioned`) leaves the name in, and that strategy takes
    /// it.
    package func takingTheName() -> (name: BeyondTheCheck, inside: SolveContext) {
        var inside = self
        inside.beyondTheCheck = .optimalWithWarning
        return (beyondTheCheck, inside)
    }
}

extension SolveStatus {
    /// This status under `name`: `.feasible(stoppedBy: .pointBeyondTheCheck)` for `.optimal`
    /// where a status of its own was asked for and `isBeyondTheCheck` says that the checker
    /// refuses the point; the status itself in every other case. The measure is taken only
    /// where the answer would be renamed by it, so a solve by the default does no work here.
    package func named(_ name: BeyondTheCheck, isBeyondTheCheck: () -> Bool) -> SolveStatus {
        guard name == .statusOfItsOwn, self == .optimal, isBeyondTheCheck() else { return self }
        return .feasible(stoppedBy: .pointBeyondTheCheck)
    }
}
