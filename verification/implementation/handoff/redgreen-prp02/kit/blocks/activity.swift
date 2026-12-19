    // MARK: - One row saved and written back (PRP-02.3)

    /// Everything the structure holds for one row: the finite parts with their low parts,
    /// the numbers of contributions that are counted and not summed, and the error
    /// allowances.
    struct SavedRow: Sendable {
        var minFinite: Double
        var maxFinite: Double
        var minInfinite: Int
        var maxInfinite: Int
        var minFiniteLow: Double
        var maxFiniteLow: Double
        var minFiniteError: Double
        var maxFiniteError: Double
    }

    /// What the structure holds for `row`, for `restore(row:to:)` to write back.
    func saved(row: Int) -> SavedRow {
        SavedRow(
            minFinite: minFinite[row], maxFinite: maxFinite[row], minInfinite: minInfinite[row],
            maxInfinite: maxInfinite[row], minFiniteLow: minFiniteLow[row], maxFiniteLow: maxFiniteLow[row],
            minFiniteError: minFiniteError[row], maxFiniteError: maxFiniteError[row])
    }

    /// Writes back what `saved(row:)` returned. The row is then what it was, bit for bit,
    /// the error allowances included. An update there and back does not give that: each
    /// update can only add to an allowance, and taking a contribution out and putting one in
    /// leaves other low parts than the sum had.
    mutating func restore(row: Int, to saved: SavedRow) {
        minFinite[row] = saved.minFinite
        maxFinite[row] = saved.maxFinite
        minInfinite[row] = saved.minInfinite
        maxInfinite[row] = saved.maxInfinite
        minFiniteLow[row] = saved.minFiniteLow
        maxFiniteLow[row] = saved.maxFiniteLow
        minFiniteError[row] = saved.minFiniteError
        maxFiniteError[row] = saved.maxFiniteError
    }

