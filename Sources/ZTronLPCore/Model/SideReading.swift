// How a side of a row of integer columns is read (specification v0.2 §13.17, items 62 (l) and 91).

/// How far beyond a side of a row a whole activity may lie and still count as on the side: one
/// function for the search (`IntegerRow.reading`), for CP-SAT (`CPModel.wholeSide`) and for rule M3 of
/// the presolve (`integerRows()`), so that one model has one answer whichever of them gives it. It
/// stands in this target because the three have no other in common.
///
/// All the columns of the row are integer columns and its coefficients are whole multiples of one
/// number, the row's step, so a whole point gives the row a whole multiple of the step. The side was
/// typed with decimals or computed, and can stand a little inside the multiple it is meant for:
/// 0.57 · 10¹¹ is 56999999999.99999 where a double multiplies.
package enum SideReading {
    /// What a side forgives at the activity `activity`, in the units of the row as given:
    ///
    ///     max(feasibility · u, min(max(1e-6 · u, 2⁻⁵¹ · |activity|), 0.49 · step)),   u = min(1, largest)
    ///
    /// - 1e-6 is the tolerance within which HiGHS reads such a side, and `Tolerances.integrality`. At
    ///   activities up to 2 it is 0.99999e-6: the final check of an answer allows 0.999999e-6 at a side
    ///   up to 1, and has to pass every point that is read here
    ///   (`verification/lean/SideReading.lean`, `what_is_read_passes_the_final_check`).
    /// - 2⁻⁵¹ of the activity, two units in the last place, is for a side that was computed. It is the
    ///   larger part from activities of 2.25·10⁹ on, and one such unit is more than any fixed
    ///   tolerance soon after. In a row with decimals, `scale` > 1, as much is added to the larger of
    ///   the two parts, for the rounding of the side and of the multiple themselves.
    /// - Less than half a step: a side on a whole multiple of the step is that multiple at every size
    ///   (`a_multiple_stays`), and one halfway between two multiples belongs to neither of them. The
    ///   doubles are a quarter of a step apart where this is reached, at 2⁵⁰ steps or so, and from there
    ///   on it is the reading: a side nearer to the next multiple than that is read as it.
    /// - The feasibility tolerance of the run stands under all of this: a point is not asked how a side
    ///   is read where it misses the row by no more. It is a tenth of the 1e-6 by default. In a run with a
    ///   smaller one the 1e-6 is smaller in the same proportion, ten times `feasibility`: who asks for a row
    ///   to 1e-9 does not get a point 1e-6 beyond it. What a computed side is off by does not depend on that.
    ///
    /// It does not fall where the activity grows, and grows by at most a millionth of what the activity
    /// grows by (`reading_grows`, `reading_grows_slowly`). So the whole activities that count as on a
    /// side are those up to one multiple of the step (`taken_iff_read`), and a side replaced by that
    /// multiple takes the same ones, by this and by every tolerance below a step
    /// (`a_moved_side_takes_the_same`, `a_moved_side_is_read_alike`).
    ///
    /// - Precondition: `step` is above 0. `scale` is the power of ten that makes the row whole, `largest`
    ///   its largest coefficient in absolute value.
    package static func reach(
        at activity: Double, step: Double, scale: Double, largest: Double, feasibility: Double
    ) -> Double {
        let size = Swift.abs(activity)
        let unit = largest > 0 ? Swift.min(1, largest) : 1
        let share = Swift.min(1, feasibility / Tolerances.default.primalFeasibility)
        let millionth = share
            * Swift.min(Tolerances.default.integrality, CoreConstants.sideReadingAtSmallSides * Swift.max(1, size - 1))
        let computed = CoreConstants.sideReadingUnits * Double.ulpOfOne * size
        let read = Swift.max(millionth * unit, computed) + (scale > 1 ? computed : 0)
        return Swift.max(feasibility * unit, Swift.min(read, CoreConstants.sideReadingShareOfStep * step))
    }
}
