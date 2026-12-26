// The named constants of the ZTronLPNumerics target (specification v0.2 §13.14, DEF-14), in one
// place, each with what it protects. The names the code uses (`IndexedVector.sparseDensity`,
// `KernelThresholds.disagreementFraction`, …) read their values from here; their own comments say
// how they are used. These are the ones DEF-14.4 and DEF-14.5 found; the group's review found
// `sparseMultiplyThreshold` (100,000, public, at file scope in `Sparse.swift`) left out, and it is
// still where it was. A `Protects:` line that the code's own comments do not state is marked as an
// inference.
//
// `Scripts/lint.sh` allows a floating literal with a negative exponent (`1e-9`) in `Sources/` only
// in a file named `Constants.swift`, in a file-scope `struct Tolerances` or `extension Tolerances`,
// or as many times per file as `Scripts/tolerance-allowlist.txt` still lists. The allowlist only
// shrinks: its write mode refuses to grow it.

enum NumericsConstants {
    // MARK: - Factorizations

    /// `DenseCholesky.flopsPerCheck`: the work between two checks of
    /// `interruptible(lowerTriangleOf:gate:)`, in flops (rule L1).
    /// Protects: a dense factorization's response to a stop: at most about 8 ms on an M3.
    static let flopsPerCheck = 1e9

    /// `DenseCholesky.maxBlock`: the widest block of columns factored between two checks.
    /// Protects: the time between two checks when a block of columns is cheap per flop.
    static let maxBlock = 64

    /// `SparseQRFactorization.probeTolerance`: the largest error accepted when fresh factors
    /// solve the probe system; a relative error, near a condition number of 1e12.
    /// Protects: the engine from working on factors of a singular matrix.
    static let probeTolerance = 1e-4

    /// `SparseLU.Workspace.runSingletons(singularityTolerance:)`: the default of the relative
    /// tolerance of the sparse LU factorization (specification v0.2 §5.2, "Singularity"; the
    /// value `DenseLUBasis` has): an entry whose magnitude is below this times the largest
    /// magnitude of the basis matrix is not a pivot.
    /// Protects: the factors from a pivot that is rounding noise, and the engine from
    /// working on factors of a singular matrix.
    static let sparseLUSingularityTolerance = 1e-11

    /// `SparseLU.Workspace.sparsestPositions(limit:)`: the default of the number of active
    /// positions the pivot search of the sparse LU factorization looks at, the sparsest ones
    /// (specification v0.2 §5.2, "Phase 2": "the four active positions with the fewest
    /// entries").
    /// Protects (an inference): the search from the cost of every position's entries, at
    /// the price of a Markowitz count that is the smallest among four positions only.
    static let sparseLUSearchPositions = 4

    /// `SparseLU.Workspace.choosePivot(pivotThreshold:singularityTolerance:)`: the default of
    /// the threshold u of the pivot search (specification v0.2 §5.2, "Phase 2"): an entry is
    /// a candidate only when its magnitude is at least u times the largest magnitude among
    /// the active entries of its position.
    /// Protects: the multipliers of an elimination step, at most 1/u = 10 in magnitude
    /// (`verification/lean/SparseLUElimination.lean`, E6), while the Markowitz count still
    /// has a choice among the entries of a position.
    static let sparseLUPivotThreshold = 0.1

    /// `SparseLU.Workspace.eliminate(row:position:floor:dropTolerance:)`: the default of the
    /// magnitude below which an entry that an elimination step computes is not kept in the
    /// active matrix (specification v0.2 §5.2, "Elimination": "entries below `dropTolerance`
    /// (1e-14) dropped"). It is absolute: it is not scaled by the entries of the matrix.
    /// Protects (an inference): the rows of the active matrix, and so the fill of the later
    /// steps, from the rounding noise of an update that cancels. The price is an error of
    /// the dropped value in the factors (`verification/lean/SparseLUElimination.lean`, E8 (c)).
    static let sparseLUDropTolerance = 1e-14

    // MARK: - Sparse vectors

    /// `IndexedVector.sparseDensity`: the density below which the index list is kept; the
    /// simplex also computes a pivot row densely above it (`SimplexEngine.computeRowProduct`).
    /// Protects (an inference): sparse operations from paying for an index list on a vector
    /// that is dense.
    static let sparseDensity = 0.10

    // MARK: - Metal candidate kernels

    /// `KernelThresholds.reducedCostScanColumns`: the columns `reducedCostScan` needs, measured
    /// as the smallest size where the kernel clears 1.5 times the CPU scan as a rule.
    /// Protects: a solve from a GPU scan slower than the CPU's.
    static let reducedCostScanColumns = 3_000_000

    /// `KernelThresholds.reducedCostScanNonzeros`: the nonzeros `reducedCostScan` needs.
    /// Protects: as `reducedCostScanColumns`.
    static let reducedCostScanNonzeros = 6_000_000

    /// `KernelThresholds.reducedCostCandidates`: the most candidate columns the scan returns,
    /// a cap (`SimplexEngine+Primal.swift` passes it as the scan's `limit`).
    /// Protects (an inference): the CPU from verifying and pricing more candidates than a
    /// pricing step needs.
    static let reducedCostCandidates = 64

    /// `KernelThresholds.batchedActivityPoints`: the points a batch of `batchedActivity` needs.
    /// Protects (an inference; unlike the scan's thresholds, no measurement is cited): a small
    /// batch from a GPU call that costs more than it saves.
    static let batchedActivityPoints = 64

    /// `KernelThresholds.batchedActivityNonzeros`: the nonzeros of the matrix it needs.
    /// Protects: as `batchedActivityPoints`, for a small matrix.
    static let batchedActivityNonzeros = 100_000

    /// `KernelThresholds.batchedActivityMaxBatch`: the largest batch one call evaluates.
    /// Protects (an inference): the size of one call. Its memory is capped apart from this, by
    /// the kernel's `scratchByteLimit`.
    static let batchedActivityMaxBatch = 1_024

    /// `KernelThresholds.disagreementFraction`: the share of its candidates on which
    /// verification may disagree before a kernel disables itself for the solve.
    /// Protects: a solve from a kernel whose answers its verification does not confirm.
    static let disagreementFraction = 0.05
}
