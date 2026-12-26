// Dual proofs from the cutoff (specification v0.2 §8.9; group TRE-03): what the search does
// with a node it closes by its bound. The rows themselves are in `DualProofPool.swift`.

import ZTronLPCore

extension TreeSearch {
    /// Row TRE-03.3: what a node closed by its bound leaves in the tree's pool. `y` holds one
    /// multiplier for each row of `lp`: the engine's `lastDuals` after a run that stopped at
    /// the cutoff, or the reduced costs of the logical columns of a node LP that was solved to
    /// an optimum at or above the cutoff. `reducedCosts` is what the engine reported beside
    /// them, `node` the node's id, `changes` the bounds its LP was solved under and `cutoff`
    /// the cutoff that closed it.
    ///
    /// 1. No multipliers, or no cutoff: nothing.
    /// 2. `DualProofRow.fromCutoff` on `lp`, the problem the node LPs are solved on, with the
    ///    cut rows of the search among its rows (`verification/lean/DualProofs.lean`,
    ///    `R6f_with_cuts`). The row is valid whatever the multipliers are
    ///    (`R6_weak_duality`); the reduced costs the engine reported are not read
    ///    (`R6e_reported_reduced_costs_cut_a_point`). What the rounding of the multipliers
    ///    leaves of the basic columns is out of it: paid for at bounds that the rows of the
    ///    whole problem imply (`lp.impliedColumnBounds`), never at a bound of this node, or at
    ///    the one the cutoff implies, for whatever cutoff the row is read at. So the row holds
    ///    at every node that reads the pool.
    /// 3. Kept only if, read at `cutoff`, it has no point in the node's box
    ///    (`R6c_kept_rule`): the row that proves what the node's LP proved.
    /// 4. `cleaned` at the bounds of `lp` itself, which hold at every point; not at the
    ///    tree's global bounds, which hold only below the cutoff they were written under
    ///    (`R7_strict_box_fails_at_the_cutoff`).
    /// 5. The test of step 3 once more, on the cleaned row, which is weaker
    ///    (`R4g_cleaned_row_may_not_close`): a row that does not lie above `cutoff` on its own
    ///    node's box is not added. The test is strict and has no tolerance. The pass over the
    ///    pool gives every row one, about 1e-7, so a row that passes here by less is added and
    ///    leaves this node open when it is read at it.
    /// 6. `SearchTree.addProof`. The pool refuses a row it holds.
    ///
    /// Steps 3 and 5 decide what is worth keeping and no more: a row that is dropped loses
    /// nothing (`R8_any_subset`). O(nonzeros + m + n) for a node closed by its bound, and one
    /// or no call of the tree.
    func keepCutoffProof(y: [Double]?, reducedCosts: [Double], node: Int, changes: [BoundChange], cutoff: Double) async {
        guard let y, cutoff < .infinity else { return }
        guard let row = DualProofRow.fromCutoff(y: y, reducedCosts: reducedCosts, lp: lp, feasibility: feasibility)
        else { return }
        let box = lp.applying(changes)
        guard row.excludes(lower: box.xl, upper: box.xu, cutoff: cutoff),
            let kept = row.cleaned(globalLower: lp.xl, globalUpper: lp.xu, n: lp.n),
            kept.excludes(lower: box.xl, upper: box.xu, cutoff: cutoff)
        else { return }
        await tree.addProof(kept, node: node, cutoff: cutoff)
    }
}
