// Bounds of columns that the rows imply, for a dual bound that leaves nothing out
// (specification v0.2 §4.4, "The bound of a node").

import Atomics

/// Bounds of the columns of a problem that its rows imply: every point that meets the rows and
/// the column bounds meets these too. An entry is infinite where the rows imply none.
package struct ImpliedColumnBounds: Sendable {
    package let lower: [Double]
    package let upper: [Double]

    package init(lower: [Double], upper: [Double]) {
        self.lower = lower
        self.upper = upper
    }

    /// Computed on first use, once, and shared by the copies of the problem, as `LPNames`
    /// shares its names: every worker of a search asks, and so does every engine made for
    /// strong-branching probes. It is no part of what the problem is: two problems are equal
    /// whatever either has computed.
    final class Cache: Sendable, Equatable {
        private final class Entry: Sendable {
            let bounds: ImpliedColumnBounds?
            init(_ bounds: ImpliedColumnBounds?) { self.bounds = bounds }
        }

        private let entry = ManagedAtomicLazyReference<Entry>()

        func value(_ make: () -> ImpliedColumnBounds?) -> ImpliedColumnBounds? {
            if let existing = entry.load() { return existing.bounds }
            // Two first readers may both compute it; both see the one that is kept.
            return entry.storeIfNilThenLoad(Entry(make())).bounds
        }

        static func == (lhs: Cache, rhs: Cache) -> Bool { true }
    }
}

/// What a dual bound reads where a column has no bound
/// (`CompiledLP.dualBound(y:near:missing:)`).
package struct MissingColumnBounds: Sendable {
    /// How many times as far from 0 as the point (or as 1, where the point is nearer).
    package let reach: Double
    /// Bounds that hold whatever the point is, read first.
    package let implied: ImpliedColumnBounds?

    package init(reach: Double, implied: ImpliedColumnBounds? = nil) {
        self.reach = reach
        self.implied = implied
    }
}

extension CompiledLP {
    /// The passes over the matrix that the propagation behind `impliedColumnBounds` may take. A
    /// queue that is not empty by then leaves bounds that hold and are weaker.
    static var impliedBoundPasses: Int { CoreConstants.impliedBoundPasses }

    /// The bounds that the rows imply for the columns, `nil` when every column has both bounds
    /// of its own (nothing to look for), or when the propagation finds the rows contradictory.
    ///
    /// Of the relaxation: no bound is rounded to an integer, so that they hold for the points of
    /// the LP and not only for the integer ones.
    package var impliedColumnBounds: ImpliedColumnBounds? {
        impliedColumnBoundsCache.value {
            guard (0..<n).contains(where: { !(xl[$0].isFinite && xu[$0].isFinite) }) else { return nil }
            var propagator = LinearPropagator(relaxed())
            if case .infeasible = propagator.propagate(workLimit: Self.impliedBoundPasses * (nnz + m)) { return nil }
            return ImpliedColumnBounds(lower: propagator.lower, upper: propagator.upper)
        }
    }

    /// A lower bound on the minimum of this problem, in its minimization form, from the row
    /// multipliers `y` and the point `x` of a solve. `nil` where the numbers give none: one that
    /// is not finite, or not one for each row and column.
    ///
    /// `dualBound(y:tolerance:)` leaves a small multiplier out where the bound it leans on is
    /// missing. The term left out is the multiplier times a value without limit, and the bound
    /// can come to lie above the optimum (`L7` of `verification/lean/LoopBound.lean`). To refuse
    /// every bound with such a term would refuse nearly all of them: the reduced cost of a basic
    /// column is 1e-15 more often than 0. So nothing is left out here:
    /// 1. A row's multiplier that leans on a side the row does not have is 0, before the
    ///    reduced costs are computed. Any multipliers give a bound (`L1`); what the row's term
    ///    was worth moves into the reduced costs, where steps 2 and 3 see it.
    /// 2. A column's bound that is missing is the one `missing.implied` has for it, where that
    ///    is finite. A bound that is there stays.
    /// 3. One that is still missing is read as `missing.reach` times the point, or times 1
    ///    where the point is nearer to 0.
    ///
    /// There is always a bound then (`L2`). It is lower than without the terms by
    /// Σ |dⱼ|·|the bound read| over the reduced costs that lean on a missing bound (`L5`):
    /// nothing that matters where they are rounding, and much where they are not.
    ///
    /// **What it stands on.** It is at most the objective at every point of the problem that
    /// step 3 does not shut out (`N3` of `verification/lean/NodeReach.lean`), and at every point
    /// of it when step 3 had nothing to do (`N4`). Nothing here proves that the points step 3
    /// shuts out are no better; §13.17, items 44 (a) and 45 have what was measured.
    package func dualBound(y: [Double], near x: [Double], missing: MissingColumnBounds) -> Double? {
        guard y.count == m, x.count == n else { return nil }
        var y = y
        for i in 0..<m where (y[i] > 0 && !rl[i].isFinite) || (y[i] < 0 && !ru[i].isFinite) { y[i] = 0 }
        var (xl, xu) = (self.xl, self.xu)
        for j in 0..<n where !(xl[j].isFinite && xu[j].isFinite) {
            if let implied = missing.implied {
                if !xl[j].isFinite && implied.lower[j].isFinite { xl[j] = implied.lower[j] }
                if !xu[j].isFinite && implied.upper[j].isFinite { xu[j] = implied.upper[j] }
                if xl[j].isFinite && xu[j].isFinite { continue }
            }
            let reach = missing.reach * Swift.max(Swift.abs(x[j]), 1)
            guard reach.isFinite else { return nil }
            if !xl[j].isFinite { xl[j] = -reach }
            if !xu[j].isFinite { xu[j] = reach }
        }
        return withColumnBounds(xl: xl, xu: xu).dualBound(y: y)?.bound
    }
}
