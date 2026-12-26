// Rays that hold with no tolerance.
//
// `CompiledLP.rayCheck` reads a ray within a tolerance, and has to ask for a fall larger than that
// tolerance times the size of the objective's terms. A problem whose objective falls by less is
// unbounded all the same, and its ray is refused (`c3_incomplete` in
// `verification/lean/RayCheck.lean`): the relaxation of MIPLIB 2017's `supportcase35` falls by
// 1.8e-8 of its terms. An answer that misses its optimality conditions by less than a tolerance
// does not say either that there is an optimum (`a_clean_measure_does_not_prove_an_optimum` in
// `verification/lean/ThinRays.lean`). What decides it is a ray about which nothing is rounded.
//
// The ray a method ends with solves a linear system in the problem's own coefficients. Where the
// few that take part are plain numbers its entries are ratios of whole numbers, each up to its
// rounding: those whole numbers are looked for here, and the exact conditions are decided on them
// in exact arithmetic. However they were found, whole numbers that pass are a proof.

extension CompiledLP {
    /// The ray that proves this problem unbounded, beside a feasible point, where a method ended
    /// with the direction `ray`; `nil` where nothing is proved.
    ///
    /// It is `ray` itself where `rayCheck` passes it at `tolerance`. Where that check refuses it
    /// for the size of its fall alone, it is the ray in whole numbers beside it, if one holds
    /// with no tolerance (`wholeRay(near:)`). A direction that leaves a bound or a row by more
    /// than the tolerance, or along which the objective rises, proves nothing here.
    package func provingRay(from ray: [Double], tolerance: Double) -> [Double]? {
        guard let excess = rayCheck(ray, tolerance: tolerance) else { return ray }
        // 0 is the excess of a ray that fails the objective test alone, with no rise.
        return excess == 0 ? wholeRay(near: ray) : nil
    }

    /// The whole numbers that the entries of `ray` are in proportion to, up to their rounding,
    /// where these are a ray of this problem with no tolerance; `nil` where none were found.
    ///
    /// Every condition is decided in exact arithmetic: no entry crosses a bound its column has,
    /// no row sum leaves a side its row has, and the objective, in the minimization form, falls
    /// by more than the rounding of its own costs, so that it falls for every cost vector whose
    /// doubles are these (`the_fall_survives_the_rounding_of_the_costs` in
    /// `verification/lean/ThinRays.lean`). Beside a feasible point the problem is then unbounded
    /// (`unbounded_of_exactRay` in `verification/lean/RayCheck.lean`). `nil` says nothing of the
    /// problem: a ray whose rows cancel only up to a rounding, as those of coefficients typed in
    /// decimals may, is not found. A bound that is not a number counts as one that is there.
    ///
    /// The result is as long as its largest whole number, and `rayCheck` refuses it at a
    /// tolerance its fall is too small for. O(n), and the entries of the rows it meets.
    package func wholeRay(near ray: [Double]) -> [Double]? {
        guard ray.count == n else { return nil }
        var largest = 0.0
        for entry in ray {
            guard entry.isFinite else { return nil }
            largest = Swift.max(largest, Swift.abs(entry))
        }
        guard largest > 0 else { return nil }
        for accuracy in CoreConstants.wholeRayAccuracies {
            if let whole = Self.wholeNumbers(near: ray, largest: largest, accuracy: accuracy), isExactRay(whole) {
                return whole
            }
        }
        return nil
    }

    /// `ray` over its largest entry times the smallest whole number found that makes each entry
    /// whole, with each entry known to `accuracy`; `nil` where that number is too large for the
    /// products to be told from their neighbours.
    private static func wholeNumbers(near ray: [Double], largest: Double, accuracy: Double) -> [Double]? {
        let limit = CoreConstants.wholeRayMargin / accuracy
        var multiplier = 1.0
        for entry in ray where entry != 0 {
            let share = Swift.abs(entry) / largest * multiplier
            guard let factor = denominator(of: share, within: accuracy * multiplier, atMost: limit / multiplier) else {
                return nil
            }
            multiplier *= factor
        }
        // `+ 0` leaves no zero with a sign.
        return ray.map { ($0 / largest * multiplier).rounded() + 0 }
    }

    /// The denominator of the first convergent of the continued fraction of `value` >= 0 that is
    /// within `accuracy` of it; `nil` where it passes `limit`.
    private static func denominator(of value: Double, within accuracy: Double, atMost limit: Double) -> Double? {
        var (numerator, denominator) = (value.rounded(.down), 1.0)
        var (lastNumerator, lastDenominator) = (1.0, 0.0)
        var rest = value - numerator
        while Swift.abs(value * denominator - numerator) > accuracy * denominator {
            guard rest > 0 else { return nil }
            let inverse = 1 / rest
            let whole = inverse.rounded(.down)
            rest = inverse - whole
            (numerator, lastNumerator) = (whole * numerator + lastNumerator, numerator)
            (denominator, lastDenominator) = (whole * denominator + lastDenominator, denominator)
            guard denominator <= limit else { return nil }
        }
        return denominator
    }

    /// Whether `ray`, one finite entry per column, meets the conditions of `wholeRay(near:)` as it
    /// is. A sum that the doubles cannot hold exactly decides nothing: false.
    private func isExactRay(_ ray: [Double]) -> Bool {
        var met = [Bool](repeating: false, count: m)
        var rows: [Int] = []
        var fall = ExactSum()
        for j in 0..<n where ray[j] != 0 {
            guard ray[j] < 0 ? xl[j] == -.infinity : xu[j] == .infinity else { return false }
            fall.add(c[j], times: ray[j])
            fall.add(Swift.abs(c[j]) * CoreConstants.costRounding, times: Swift.abs(ray[j]))
            for p in a.colStart[j]..<a.colStart[j + 1] {
                let i = Int(a.rowIndex[p])
                if !met[i] {
                    met[i] = true
                    rows.append(i)
                }
            }
        }
        guard fall.isExact, fall.sign < 0 else { return false }
        var sum = ExactSum()
        for i in rows where rl[i] != -.infinity || ru[i] != .infinity {
            sum.reset()
            for p in aT.colStart[i]..<aT.colStart[i + 1] { sum.add(aT.values[p], times: ray[Int(aT.rowIndex[p])]) }
            guard sum.isExact else { return false }
            if rl[i] != -.infinity && sum.sign < 0 || ru[i] != .infinity && sum.sign > 0 { return false }
        }
        return true
    }
}

/// A sum of products of two doubles with nothing rounded away: doubles that do not overlap, in
/// the order of their size and none of them zero, whose exact sum is that of the terms added
/// (J. R. Shewchuk's expansions, 1997; `add` is his grow-expansion with the zeros left out). The
/// last of them is larger than the rest together, so its sign is the sum's.
private struct ExactSum {
    private var parts: [Double] = []
    /// False once a term was not kept whole: beyond the doubles, or a product too small for what
    /// it rounds away to be one.
    private(set) var isExact = true

    /// -1, 0 or 1; read only while `isExact`.
    var sign: Int { parts.last.map { $0 > 0 ? 1 : -1 } ?? 0 }

    mutating func reset() {
        parts.removeAll(keepingCapacity: true)
        isExact = true
    }

    mutating func add(_ a: Double, times b: Double) {
        if a == 0 || b == 0 { return }
        let product = a * b
        // Negated, so that a product that is not a number is not exact either.
        guard Swift.abs(product) >= CoreConstants.exactProductFloor else {
            isExact = false
            return
        }
        add((-product).addingProduct(a, b))
        add(product)
    }

    private mutating func add(_ term: Double) {
        var carried = term
        var kept = 0
        for k in 0..<parts.count {
            let sum = carried + parts[k]
            let shadow = sum - carried
            let lost = (carried - (sum - shadow)) + (parts[k] - shadow)
            if lost != 0 {
                parts[kept] = lost
                kept += 1
            }
            carried = sum
        }
        parts.removeSubrange(kept...)
        if carried != 0 { parts.append(carried) }
        if !carried.isFinite { isExact = false }
    }
}
