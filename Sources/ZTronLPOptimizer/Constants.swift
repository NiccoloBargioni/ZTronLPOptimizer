// The named constants of the ZTronLPOptimizer target (specification v0.2 §13.14, DEF-14), in one
// place, each with what it protects. The names the code uses (`Automatic.interiorPointRows`, …)
// read their values from here; their own comments say how they are used. These are the ones
// DEF-14.4 and DEF-14.5 found; the group's review found none left out in this target. A `Protects:`
// line that the code's own comments do not state is marked as an inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum OptimizerConstants {
    /// `Automatic.interiorPointRows`: the row count above which an LP goes to the interior
    /// point.
    /// Protects: no failure it was measured against: it is §11.2's split by row count between
    /// the dual simplex, up to it, and the interior point, above it.
    static let interiorPointRows = 4_000

    /// `Automatic.denseColumnRows`: the row count above which dense columns route an LP to the
    /// sparse-QR simplex.
    /// Protects: a large LP with dense columns from the interior point, whose normal equations
    /// such a column makes dense (`Automatic`'s own comment, §8.3).
    static let denseColumnRows = 10_000

    /// `Automatic.denseColumnFraction`: the share of the rows above which a column is dense.
    /// Protects: as `denseColumnRows`.
    static let denseColumnFraction = 0.3
}
