// The named constants of the ZTronLPInteriorPoint target (specification v0.2 §13.14, DEF-14), in
// one place, each with what it protects. The names the code uses (`IPMWorker.stallCeiling`, …) read
// their values from here; their own comments say how they are used. These are the ones DEF-14.4 and
// DEF-14.5 found; the group's review found none left out in this target. A `Protects:` line that
// the code's own comments do not state is marked as an inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum InteriorPointConstants {
    /// `IPMWorker.acceptanceAttempts`: how many iterates in a row a run survives on which the
    /// relative test passes and the strategy refuses.
    /// Protects: a run from iterating without end on an answer its strategy keeps refusing;
    /// ten iterates span twenty orders of magnitude in μ.
    static let acceptanceAttempts = 10

    /// `IPMWorker.stallCeiling`: the relative residual above which a run whose complementarity
    /// is closed is reported as "did not converge" rather than as stalled near a solution.
    /// Protects: the wording of the report only; in both cases the simplex or a failure
    /// decides.
    static let stallCeiling = 1e-4

    /// `IPMWorker.magnitudeLimit`: the largest |x| or |y| of the scaled standard form the
    /// iteration is trusted with.
    /// Protects: the caller from an answer computed at magnitudes where the iteration's
    /// arithmetic is no longer trusted (the run ends as `.notConverging`).
    static let magnitudeLimit = 1e12
}
