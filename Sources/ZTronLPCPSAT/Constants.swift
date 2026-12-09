// The named constants of the ZTronLPCPSAT target (specification v0.2 §13.14, DEF-14), in one place,
// each with what it protects. The names the code uses (`CPModel.boundSnap`, …) read their values
// from here; their own comments say how they are used. These are the ones DEF-14.4 and DEF-14.5
// found; the group's review found `CPModel.scaleCandidates` (private, an array of scales) left out,
// and it is still where it was. A `Protects:` line that the code's own comments do not state is
// marked as an inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum CPSATConstants {
    /// `CPWorker.minimizeDepth`: the depth to which conflict analysis follows the reasons of a
    /// literal when it checks that the literal is redundant in a learned clause.
    /// Protects: conflict analysis from recursion and buffers without bound on deep
    /// implication chains.
    static let minimizeDepth = 16

    /// `CPWorker.propagationStride`: the bound changes one `propagate` handles before it hands
    /// control back (rules L3 and L7).
    /// Protects: the response to the gate and to the memory allowance while a propagation
    /// runs.
    static let propagationStride = 10_000

    /// `CPModel.coefficientNoiseCeiling`: the most a computed value may be moved to the
    /// integer it stands for, in units of that integer.
    /// Protects: data such as 0.1 + 0.2 from being refused, while a value above 2³¹ must be
    /// exact.
    static let coefficientNoiseCeiling = 1e-6

    /// `CPModel.exactIntegerLimit`: 2⁵³, below which a Double holds every integer exactly.
    /// Protects: the scaling of a model to integers from values a Double cannot hold exactly.
    static let exactIntegerLimit = 9.007_199_254_740_992e15

    /// `CPModel.boundSnap`: how far short of an integer a bound may fall and still be read as
    /// that integer: absolute and fixed, a hundredth of the default
    /// `Tolerances.primalFeasibility` (not of a scaled one).
    /// Protects: a computed bound such as 2.9999999999 from losing a whole unit.
    static let boundSnap = 1e-9
}
