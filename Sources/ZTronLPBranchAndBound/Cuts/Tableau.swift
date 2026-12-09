// The simplex tableau of a basis: rows of B⁻¹·[A −I] (specification v0.2 §6.5, step 1).

import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex

/// The tableau of one basis of one LP, in the logical form `[A −I]·(x, s) = 0` (v0.1 §5.5):
/// column `j < n` is the structural column `a_j`, column `n + i` is the logical of row `i`,
/// `−e_i`. B is the m × m matrix of the basic columns.
///
/// **Space.** Everything the tableau hands out — ρ, the entries of a row, `value` — is in the
/// space of `lp` as it is handed in, the problem as compiled: cuts are derived and cleaned
/// against its bounds. `lp` must be that problem and not a scaled working copy.
///
/// **Scaling inside.** The basis is factored from the scaled copy of `lp` that an engine
/// factors (`Scaler.scale` of the relaxation, in the strategy's mode), and what the solves
/// return is unscaled. Taken unscaled, a well-conditioned basis whose rows differ by many
/// orders of magnitude (rows `1e6·x₀` and `1e-6·x₁`) is refused as singular by the dense LU's
/// relative pivot test, and one tableau serves a whole round of cuts. The algebra, with
/// `A_s = R·A·C` (R the row factors, C the column factors, all powers of two, so that scaling
/// and unscaling are exact): `refactor` assembles `B_s` from the scaled matrix with `−e_i` for
/// a basic logical, hence
///
///     B_s = R·B·D,   D = diag(d_k),   d_k = c_j for a basic structural j at position k,
///                                     d_k = 1 / r_i for the basic logical of row i
///
/// (a structural column is `R·a_j·c_j`; a logical one is `R·(−e_i)·d = −r_i·d·e_i`, which is
/// `−e_i` for `d = 1 / r_i`). So `B⁻¹ = D·B_s⁻¹·R`: row r of `B⁻¹` is
/// `ρ_i = d_r·(B_s⁻ᵀ·e_r)_i·r_i`, and `B⁻¹·v = D·(B_s⁻¹·(R·v))`.
///
/// **Positions.** Basic columns are numbered by ascending column index, structural before
/// logical: `basic[k]` is the column at position k. That order comes from `basis.status`
/// alone; `basis.basic`, the engine's own order of the same columns, is not read.
///
/// **What it holds.** Besides the problem, the basis and the point (shared, not copied): the
/// factors of `B_s` (m² doubles with the dense LU: 18 MB at m = 1,500; the sparse QR's fill
/// above that) and three vectors of m doubles: the two scale vectors and the values of the
/// basic columns at the point. The scaled copy of the problem is gone when `init` returns:
/// the error check of `row(ofBasicColumn:)` reads the unscaled matrix.
struct Tableau: Sendable {
    /// §6.5 step 1: a tableau row is not handed out when `rowError(ofBasicColumn:)` reaches
    /// this, or is not finite. **A short-cut, not a judgment of the row.**
    ///
    /// For any ρ the identity `ρᵀ·[A −I]·(x, s) = 0` holds exactly, so the one error a Gomory
    /// derivation takes over from a row is the term it drops on the basic columns,
    /// `Σ_k d_k·x_k` with `d = ρᵀ·B − e_r`: a true tableau row has 1 at its own column and 0 at
    /// the other basic ones, a computed one only nearly. The derivation drops that term at
    /// every feasible point, not only at the point of the basis, and `rowError` bounds it
    /// wherever the basic columns are within finite bounds, in the units of the basic column
    /// the row belongs to (an integer column, for a cut). It is measured unscaled on purpose:
    /// in the scaled system a miss of 9e-10 on one basic column can be 4096 times that in
    /// the row.
    ///
    /// **The error relaxes the cut; it does not cost the row.** A cut derived from a row with
    /// the error δ is valid once its right-hand side is taken back by `δ / min(f₀, 1 − f₀)`
    /// (§6.5 step 2; CUT-06.4 does that, with the other parts of the value's error), for
    /// any size of δ, and whether what is left is worth a row of the LP is for the efficacy
    /// test to say. So a row is handed out with its error, and nothing here judges it.
    /// (Refused above 1e-9, a correctly factored basis lost its rows as soon as a basic
    /// column had a large bound: a miss of 2⁻⁴⁰ times a bound of 1e4 is 9e-9.)
    ///
    /// **Why 0.5.** `min(f₀, 1 − f₀)` is at most 0.5 whatever f₀ is, so from an error of 0.5
    /// on the relaxed cut has a right-hand side of 0 or less: it says nothing, and the
    /// derivation gives none (CUT-05.6, for a `valueError`, of which this error is a part,
    /// that reaches `min(f₀, 1 − f₀)`). Stopping here changes no outcome. It saves the
    /// entries of a row that cannot give a cut, and it keeps what is not a number out.
    static let hopelessRowError = BranchAndBoundConstants.hopelessRowError

    /// The magnitude below which a product is not taken for exact on the word of its
    /// remainder: 2⁻⁹⁶⁸. The remainder `x·y − fl(x·y)` is a multiple of `ulp(x)·ulp(y)`, which
    /// is at least 2⁻¹⁰⁷⁴, the smallest double, whenever the product is at least 2⁻⁹⁶⁸ in
    /// magnitude (the product is below `4·2^(e_x + e_y)` and the unit is `2^(e_x + e_y − 104)`);
    /// below that the remainder can round, to 0 as well, and a 0 would prove nothing. This is
    /// not a zero threshold: a product below it is kept, and only counts as rounded.
    static let smallestCertifiedProduct = BranchAndBoundConstants.smallestCertifiedProduct

    /// The problem, unscaled.
    let lp: CompiledLP
    /// The basis as given.
    let basis: Basis
    /// The point of the basis, one value per structural column.
    let x: [Double]
    /// The `m` basic columns of `[A −I]`, ascending: structural `j`, logical `n + i`.
    let basic: [Int32]
    /// One entry per column of `[A −I]`: its position in `basic`, or −1 when it is nonbasic
    /// (at a bound, fixed or free).
    let position: [Int32]
    /// The value at the point of the basic column at each position: `x[j]` for a structural
    /// column, the activity `a_i·x` for the logical of row `i`. Computed once in `init`.
    let basicValue: [Double]
    /// R: the row factors of the scaled copy, one per row.
    let rowScale: [Double]
    /// D: one factor per basic position, `c_j` for a structural and `1 / r_i` for a logical.
    let positionScale: [Double]
    /// `B_s` factored, in the scaled system: use `rho(position:)` and `ftran(_:)`, which
    /// unscale. No update is ever applied to it. A value type behind a `Sendable` protocol,
    /// which is what makes the tableau `Sendable`.
    let factorization: any BasisFactorization

    /// The tableau of `basis` at `x`, factored the way `strategy` factors: its scaling mode
    /// and its choice of factorization (the dense LU up to `Simplex.denseBasisLimit` rows and
    /// the sparse QR above, unless the strategy names one).
    ///
    /// Cost. Time: the scaling, at worst about 65 sweeps over the z entries of A (20 geometric
    /// passes of three sweeps each, the first ratio, three sweeps of equilibration, the
    /// application, and the transpose that `CompiledLP.init` builds for the scaled copy); the
    /// factorization, ⅔·m³ flops with the dense LU and the sparse QR's fill above 1,500 rows;
    /// and one more sweep for the row activities at `x`. Memory while it runs, none of it
    /// kept: the scaled copy (its values, 8 bytes an entry, as `Scaler.apply` shares the
    /// index arrays with `lp.a`; its transpose, 12 bytes an entry and m + 1 offsets; scaled
    /// costs and bounds), and for the dense LU the m × m matrix next to its factors, about
    /// 16·m² bytes: 36 MB at m = 1,500, of which the factors stay.
    ///
    /// - Throws: the `NumericalError` of the factorization when B is singular
    ///   (`.singular(positions:rows:)`, the positions being positions of `basic`; both lists
    ///   are empty when the sparse factorization cannot say where), unchanged.
    /// - Throws: `NumericalError.factorizationFailed` when `basis.status` does not have one
    ///   entry per column of `[A −I]`, or when the number of entries it marks `.basic` is not
    ///   `lp.m`: there is no square B to speak of. Thrown, not preconditions, because the
    ///   basis comes out of an engine's solve and the cut loop answers a failed tableau by
    ///   separating nothing.
    /// - Precondition: `lp.scaling == nil` and `x.count == lp.n`: the caller's own problem and point.
    init(lp: CompiledLP, basis: Basis, x: [Double], strategy: Simplex = Simplex()) throws(NumericalError) {
        precondition(lp.scaling == nil, "Tableau: the problem must be the unscaled one")
        let basic = try Tableau.basicColumns(of: basis, in: lp).basic
        // The copy an engine factors: `Simplex.makeEngine` scales the relaxation, in which an
        // integer column is scaled like any other.
        let scaled = Scaler.scale(lp.relaxed(), mode: strategy.scaling)
        // MEM-02: `makeFactorization(rows:ledger:)` will replace this call and charge the factors.
        var factorization = strategy.makeFactorization(rows: lp.m)
        try factorization.refactor(basic: basic, lp: scaled)
        try self.init(lp: lp, basis: basis, x: x, scaled: scaled, factorization: factorization)
    }

    /// The tableau around a factorization made elsewhere. **A seam for tests**: the other
    /// initializer ends here, and a test hands in the factorization of another matrix to see
    /// the error check of `row(ofBasicColumn:)` fire. Only the `Scaling` of `scaled` is read.
    ///
    /// - Throws: `NumericalError.factorizationFailed` for a malformed `basis.status`, as above.
    /// - Precondition, checked: `lp.scaling == nil`; `x.count == lp.n`; `scaled` carries its
    ///   `Scaling` and has the rows, columns and entry count of `lp`.
    /// - Precondition, **not checked** (the protocol offers no way to):
    ///   - `scaled` is a scaled copy of `lp` itself and not of another problem of that shape;
    ///   - `factorization` has been `refactor`ed, with the columns `basic` of `scaled` in
    ///     ascending order. One that never was makes `btran` and `ftran` do nothing: a row of
    ///     `row(ofBasicColumn:)` then carries the error of a system that was not solved (and
    ///     is not handed out where that reaches `hopelessRowError`), but `ftran(_:)` and
    ///     `rho(position:)` return their input scaled, unsolved;
    ///   - `factorization` is of `lp.m` rows. Another size traps inside the dense LU's solve
    ///     and goes unnoticed in the sparse QR.
    init(
        lp: CompiledLP, basis: Basis, x: [Double], scaled: CompiledLP, factorization: any BasisFactorization
    ) throws(NumericalError) {
        precondition(lp.scaling == nil, "Tableau: the problem must be the unscaled one")
        precondition(x.count == lp.n, "Tableau: one value per structural column")
        guard
            let scaling = scaled.scaling, scaled.m == lp.m, scaled.n == lp.n, scaled.nnz == lp.nnz,
            scaling.rows.count == lp.m, scaling.columns.count == lp.n
        else {
            preconditionFailure("Tableau: the scaled copy must be one of the problem, with its factors")
        }
        let (basic, position) = try Tableau.basicColumns(of: basis, in: lp)
        let n = lp.n
        let activity = lp.rowActivity(x)                // one sweep over the entries of A
        self.lp = lp
        self.basis = basis
        self.x = x
        self.basic = basic
        self.position = position
        self.basicValue = basic.map { Int($0) < n ? x[Int($0)] : activity[Int($0) - n] }
        self.rowScale = scaling.rows
        self.positionScale = basic.map { Int($0) < n ? scaling.columns[Int($0)] : 1 / scaling.rows[Int($0) - n] }
        self.factorization = factorization
    }

    /// The columns `basis.status` marks `.basic`, ascending, and the position of every column.
    private static func basicColumns(
        of basis: Basis, in lp: CompiledLP
    ) throws(NumericalError) -> (basic: [Int32], position: [Int32]) {
        guard basis.status.count == lp.n + lp.m else {
            throw .factorizationFailed(
                "the basis has \(basis.status.count) statuses, the problem \(lp.n) + \(lp.m) columns")
        }
        var basic: [Int32] = []
        basic.reserveCapacity(lp.m)
        var position = [Int32](repeating: -1, count: lp.n + lp.m)
        for j in basis.status.indices where basis.status[j] == .basic {
            position[j] = Int32(basic.count)
            basic.append(Int32(j))
        }
        guard basic.count == lp.m else {
            throw .factorizationFailed("the basis marks \(basic.count) columns basic, the problem has \(lp.m) rows")
        }
        return (basic, position)
    }

    // MARK: Solves

    /// `ρ_s = B_s⁻ᵀ·e_r`: row r of the inverse of the scaled basis, by one `btran`.
    private func scaledRho(position r: Int) -> [Double] {
        precondition(r >= 0 && r < lp.m, "Tableau: position \(r) outside 0..<\(lp.m)")
        var rho = [Double](repeating: 0, count: lp.m)
        rho[r] = 1
        factorization.btran(&rho)
        return rho
    }

    // MARK: Rounding

    /// `(x + y) − s` for `s = x + y` as computed: the rounding of the addition, exactly
    /// (Knuth's two-sum: six operations, no branch and no assumption on which operand is the
    /// larger). 0 exactly when the addition was exact. Not a number when `s` overflowed or
    /// an operand is not finite.
    static func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
        let yPart = s - x
        let xPart = s - yPart
        return (x - xPart) + (y - yPart)
    }

    /// `x + y` rounded upward, for `x, y ≥ 0`: the computed sum where the addition was exact
    /// or rounded up, the next double above it where it rounded down. Never below the exact
    /// sum; infinite or not a number where the computed sum is.
    static func sumUpward(_ x: Double, _ y: Double) -> Double {
        let s = x + y
        return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
    }

    /// `x·y` rounded upward, for `x, y ≥ 0`: never below the exact product. A product below
    /// `smallestCertifiedProduct` whose factors are not zero is stepped up without asking
    /// (its remainder is not to be trusted, and it may have rounded to 0). Infinite or not a
    /// number where the computed product is.
    static func productUpward(_ x: Double, _ y: Double) -> Double {
        let p = x * y
        if x == 0 || y == 0 { return p }
        return ((-p).addingProduct(x, y) > 0 || p < smallestCertifiedProduct) ? p.nextUp : p
    }

    /// The dot product `ρ·a_k` of ρ with column k of `a`, as it is computed, with what is
    /// known of its rounding: `value` is the terms added one after the other in the order of
    /// the column, a term being a product whose two factors are not zero; `error` bounds its
    /// distance from the exact `Σ ρ_i·a_ik`; `exact` says that the distance is shown to be 0.
    ///
    /// **`exact`** is a proof and not a threshold. Each product is checked by its remainder,
    /// one fused multiply-add (`fl(ρ_i·a_ik − p)`, which is the remainder itself for a product
    /// of at least `smallestCertifiedProduct` in magnitude; a smaller one counts as rounded,
    /// and one that underflowed to 0 is such a one), and each addition by `sumRemainder`. All
    /// of them 0: `value` is the exact sum. Anything that is not finite fails one of the
    /// checks. In a 0/±1 problem nearly every sum is exact.
    ///
    /// **`error`** is 0 when `exact`, and otherwise `T·ulpOfOne·M + T·2⁻¹⁰⁷⁴`, with T the
    /// number of terms and M the sum of their magnitudes as computed: never 0 for a sum that
    /// is not shown exact. The argument for the first part: T rounded products added one
    /// after the other are off by at most `γ·Σ |ρ_i·a_ik|` with `γ = T·u / (1 − T·u)` and
    /// `u = ulpOfOne / 2`; M, summed the same way, is at least `(1 − γ)` times that sum; so
    /// `2·T·u·M` is at least `2·(1 − γ)·(1 − T·u)` times the true bound, and that factor is
    /// above 1 (and covers the rounding of `error` itself) for every T below 2⁵⁰. That
    /// holds for products in the normal range. The second part is for those below it: a
    /// product that comes out subnormal, or as 0, is off by up to half a step of that
    /// range, 2⁻¹⁰⁷⁵, whatever its size, and T·2⁻¹⁰⁷⁴ is twice the most that T of them lose
    /// (an addition loses nothing there, and the other half covers the first part's own
    /// rounding to that grid). A product with a zero factor is exactly zero, adding it is
    /// exact, and it is no term; a zero times what is not finite is not a number, and is
    /// one. Not finite where a product or a sum of magnitudes overflowed.
    ///
    /// Cost: one pass over the column; until a check fails, a fused multiply-add and five
    /// additions more per entry.
    static func dot(_ rho: [Double], column k: Int, of a: SparseCSC) -> (value: Double, error: Double, exact: Bool) {
        var value = 0.0
        var magnitude = 0.0     // Σ |ρ_i·a_ik|
        var terms = 0           // the products of two factors that are not zero
        var exact = true
        for p in a.range(ofColumn: k) {
            let (x, y) = (rho[Int(a.rowIndex[p])], a.values[p])
            let product = x * y
            // Zero by a zero factor: exactly zero, and no term. Zero with neither factor
            // zero: the product underflowed, and is a term that rounded.
            if product == 0 && (x == 0 || y == 0) { continue }
            let sum = value + product
            if exact {
                // A NaN fails the first comparison, as a product that underflowed to 0 does;
                // an infinite product has a remainder that is infinite or not a number, and
                // an infinite sum one that is not a number.
                exact =
                    abs(product) >= smallestCertifiedProduct && (-product).addingProduct(x, y) == 0
                    && sumRemainder(value, product, sum: sum) == 0
            }
            value = sum
            magnitude += abs(product)
            terms += 1
        }
        if exact { return (value, 0, true) }
        let count = Double(terms)
        return (value, count * Double.ulpOfOne * magnitude + count * Double.leastNonzeroMagnitude, false)
    }

    /// w_k of §6.5 step 1: how large basic column k can be, as far as that is known. The
    /// largest of 1, `|value|` (its value at the point) and those of its two bounds that are
    /// finite, in magnitude. Not a number when the value or a bound is not: nothing is known
    /// of such a column. Infinite when the value is.
    static func weight(value: Double, lower: Double, upper: Double) -> Double {
        if value.isNaN || lower.isNaN || upper.isNaN { return .nan }
        var weight = max(1, abs(value))
        if lower.isFinite { weight = max(weight, abs(lower)) }
        if upper.isFinite { weight = max(weight, abs(upper)) }
        return weight
    }

    /// The error of a computed row r of B⁻¹ as the multiplier of a tableau row:
    /// `Σ_k (|d_k| + e_k)·w_k` over all basic columns k (`rowError(ofBasicColumn:)` says what
    /// each part is), with the unscaled ρ and the unscaled B read from `lp.a`. Every
    /// operation of the sum is rounded upward, so the result is not below the sum of the
    /// numbers it is made of. NaN when ρ, a basic value or a bound of a basic column is NaN.
    private func rowError(ofRho rho: [Double], position r: Int) -> Double {
        let (n, a) = (lp.n, lp.a)
        var total = 0.0
        for (k, column) in basic.enumerated() {
            let j = Int(column)
            // (ρᵀ·B)_k, its rounding bound, and the bounds of the column.
            let hit: Double, bound: Double, lower: Double, upper: Double
            if j < n {
                (hit, bound, _) = Tableau.dot(rho, column: j, of: a)
                (lower, upper) = (lp.xl[j], lp.xu[j])
            } else {
                (hit, bound) = (-rho[j - n], 0)
                (lower, upper) = (lp.rl[j - n], lp.ru[j - n])
            }
            // d_k = hit − 1 on the row's own column: exact for a hit in [0.5, 2], and stepped
            // up where the subtraction rounded.
            let target: Double = k == r ? -1 : 0
            let difference = hit + target
            let miss = Tableau.sumRemainder(hit, target, sum: difference) == 0 ? abs(difference) : abs(difference).nextUp
            let weight = Tableau.weight(value: basicValue[k], lower: lower, upper: upper)
            if miss.isNaN || bound.isNaN || weight.isNaN { return .nan }
            total = Tableau.sumUpward(total, Tableau.productUpward(Tableau.sumUpward(miss, bound), weight))
        }
        return total
    }

    /// The error of the tableau row of the basic column `j`, which `row(ofBasicColumn: j)`
    /// hands out with the row: `Σ_k (|d_k| + e_k)·w_k` over all basic columns k, in the
    /// space of `lp`, rounded upward. With ρ the computed row `r = position[j]` of B⁻¹:
    ///
    /// - `d_k = (ρᵀ·B − e_r)_k` as computed: `ρ·a_k` for a basic structural column, `−ρ_i` for
    ///   the basic logical of row i, less 1 on the row's own column;
    /// - `e_k` is the rounding bound of that dot product (`dot`: 0 where it is shown exact,
    ///   and 0 for a logical, which is one number). Without it a miss can show as 0: with
    ///   ρ = (1, −0.7 / 3) on the column (0.7, 3) the second product rounds to −0.7 and the
    ///   computed miss is 0, the exact one 2.8e-17; where the products are large and cancel,
    ///   as on an ill-conditioned basis, what hides is larger by as much;
    /// - `w_k` is `weight`: the largest of 1, the value of basic column k at the point
    ///   (`x[k]`, or a row's activity for a logical) and its finite bounds in magnitude
    ///   (`xl`, `xu`; for the logical of row i, `rl_i`, `ru_i`).
    ///
    /// **What it bounds.** A derivation that takes the row for `x_j + Σ ᾱ·(nonbasic) = 0`
    /// drops `Σ_k d*_k·x_k`, with d* the exact miss for this ρ, and drops it at every point
    /// the cut must hold at. `|d*_k| ≤ |d_k| + e_k`, and `|x_k| ≤ w_k` at every point within
    /// the bounds when both bounds of column k are finite: then the sum bounds the term
    /// over the whole feasible region and not only at the point of the basis. (A basic
    /// column at 0 with the bounds [0, 1e6] and `d_k = 1e-12` moves the row by 1e-6 at its
    /// upper bound: weighed by its value alone it would add 1e-12.)
    ///
    /// **The gap that is left.** A basic column with an infinite bound is weighed by what is
    /// finite, its value and its other bound: beyond those the term is not bounded, and no
    /// finite number would do. CUT-18 counts the rows this concerns.
    ///
    /// Not a number when ρ, the point on a basic column, or a bound of one, is not.
    ///
    /// Cost: one `btran` and one pass over the basic columns of A.
    ///
    /// - Precondition: `j` is a basic column, as for `row(ofBasicColumn:)`.
    func rowError(ofBasicColumn j: Int) -> Double {
        precondition(j >= 0 && j < position.count && position[j] >= 0, "Tableau: column \(j) is not basic")
        let r = Int(position[j])
        return rowError(ofRho: rho(position: r), position: r)
    }

    /// Row `r` of B⁻¹ in the space of `lp`: ρ = B⁻ᵀ·e_r, as `d_r·(B_s⁻ᵀ·e_r)_i·r_i`; `m`
    /// entries, one per row of the problem.
    ///
    /// It is the multiplier of the tableau row of the column `basic[r]`: that row of
    /// `B⁻¹·[A −I]` has the entry `ρ·a_k` at a structural column `k` and `ρ·(−e_i) = −ρ_i` at
    /// the logical of row `i`, and so 1 at `basic[r]` and 0 at every other basic column.
    /// No error is checked here: `row(ofBasicColumn:)` does that.
    ///
    /// - Precondition: `r` is a position, in `0..<lp.m`.
    func rho(position r: Int) -> [Double] {
        var rho = scaledRho(position: r)
        for i in rho.indices { rho[i] *= positionScale[r] * rowScale[i] }
        return rho
    }

    /// Solves `B·v = rhs` in place, in the space of `lp`: `v = D·(B_s⁻¹·(R·rhs))`. `rhs` has
    /// one entry per row going in and one per basic position coming out.
    func ftran(_ rhs: inout [Double]) {
        precondition(rhs.count == lp.m, "Tableau: one entry per row")
        for i in rhs.indices { rhs[i] *= rowScale[i] }
        factorization.ftran(&rhs)
        for k in rhs.indices { rhs[k] *= positionScale[k] }
    }

    // MARK: Rows

    /// The tableau row of the basic column `j`: the row of `B⁻¹·[A −I]` that has 1 at `j`,
    /// given by its entries on the nonbasic columns, with the error of its equation; or `nil`
    /// when no cut could come of it: `rowError(ofBasicColumn: j)` is not finite, or reaches
    /// `hopelessRowError`. Any smaller error is handed out with the row, not judged: the
    /// solve behind a row can be as far off as that, and what derives a cut from the row
    /// relaxes the cut by it. With `r = position[j]` and ρ = `rho(position: r)`:
    ///
    /// - `structural` holds `(k, ᾱ_k, e_k)` with `ᾱ_k = ρ·a_k` for each nonbasic structural
    ///   column `k`, in ascending `k`, and `e_k`, the rounding bound of that dot product, 0
    ///   where the sum is shown exact (**Rounding bounds** below);
    /// - `logical` holds `(i, ᾱ_{n+i})` with `ᾱ_{n+i} = −ρ_i` for each nonbasic logical. The
    ///   index stored is the **row** `i` in `0..<m`, not the column `n + i`; ascending `i`.
    ///   The entry is the computed ρ_i itself, negated: one number, with no rounding of its
    ///   own and so no bound of its own.
    ///
    /// The row reads `x_j + Σ ᾱ_k·x_k + Σ ᾱ_{n+i}·s_i = 0`, with `s_i = a_i·x` the activity of
    /// row `i`: it holds for every point, as `[A −I]·(x, s) = 0` does.
    ///
    /// **`value` is the coordinate of the point**: `x[j]` for a structural column, and for
    /// the logical of row `i` the activity `a_i·x`, computed from `lp` and `x`. It is for
    /// choosing rows (the most fractional first). It is **not** the right-hand side of the row
    /// with the nonbasic columns at their bounds, `−Σ ᾱ_k·bound_k`, and the f₀ of a cut must
    /// not be taken from it: an engine accepts a point whose nonbasic columns and rows miss
    /// their bounds by its tolerance, and a tableau entry multiplies the miss. (x₀ integer in
    /// [0, 10] basic, the row `0.01·x₀ ≥ 0.005` nonbasic at lower: the entry is −100 and the
    /// right-hand side 0.5; a point with x₀ = 0.49999 is within 1e-7 of the row, and the cut
    /// built from the fraction 0.49999 is violated at the feasible integer point x₀ = 1.) The
    /// right-hand side is computed from the bounds the statuses name, where the shifted row
    /// is built (§6.5 step 2).
    ///
    /// **`rowError` is the error of the row's equation**, `rowError(ofBasicColumn: j)`:
    /// finite, at least 0 and below `hopelessRowError`, and of any size in between. The row
    /// as handed out has no term on a basic column but `x_j`; for the ρ that was computed,
    /// the coefficient of basic column k is off by `(ρᵀ·B − e_r)_k`, and `rowError` bounds
    /// what those terms amount to at any point where every basic column is within its
    /// bounds, each column weighed by the largest of 1, its value at the tableau's point and
    /// its finite bounds. **The consumer must not drop it**: it adds it to the error of the
    /// right-hand side, and the cut is relaxed by that (`hopelessRowError`). A basic column
    /// with an infinite bound is weighed by what is finite: for such a row it is a bound
    /// near the point and a defense beyond it (`rowError(ofBasicColumn:)`, **The gap that
    /// is left**).
    ///
    /// **Nonbasic** is every status but `.basic`: `.atLower`, `.atUpper`, `.fixed` and `.free`
    /// alike (the caller reads `basis.status` for which). No basic column appears: their
    /// entries are 1 at `j` and 0 elsewhere by definition.
    ///
    /// **Rounding bounds.** For the ρ that was computed, the exact number `ρ·a_k` is the
    /// coefficient of `x_k` in an identity that holds exactly; what is stored is that dot
    /// product in doubles, and `error` bounds the difference (`dot` has the argument). It is
    /// 0 where every product and every addition of the sum is shown to be exact, by its
    /// remainder: the entry is then the exact number, and in a 0/±1 problem most are.
    /// Otherwise, with T the number of products `ρ_i·a_ik` of two factors that are not zero
    /// and M the sum of their magnitudes as computed, `error = T·ulpOfOne·M + T·2⁻¹⁰⁷⁴`, the
    /// second part for what a product below the normal range loses: above 0 for every sum
    /// that is not shown exact, one whose product underflowed to 0 included. And `error`
    /// says nothing about ρ: how far the computed ρ is from a row of B⁻¹ is what `rowError`
    /// measures, on the basic columns.
    ///
    /// **Zeros.** Only an exact zero is left out: a structural column whose sum is shown to
    /// be exact and is 0 (one where every product has a zero factor is the plainest case;
    /// ρ = (1, −1) on a column (1, 1) is the common one), and a logical whose ρ_i is
    /// exactly zero. That is a proof about the sum, not a judgment of its size. Nothing else
    /// is filtered: **an entry that is not larger than its `error` cannot be told from zero,
    /// and is handed out with it**, a sum that cancelled to 0 through a product or an
    /// addition that rounded included. A nonbasic column that is a multiple of a basic one
    /// is the case: its true entry is 0 in every other row; computed, it is rounding noise
    /// of about 1e-16 times the products, or a 0 where they happen to cancel, and that 0
    /// comes with its bound like any other entry. Within its bound is not the same as small:
    /// the bound grows with the cancellation, not with the entry. (On the basis of the
    /// columns (1, 1) and (1, 1 + 1e-4), the column (1e6, 1000100.0000000006) has the computed
    /// entry −5.7e-6 with the bound 8.9e-6, and the exact entry for that ρ is −5.9e-6.) So the
    /// consumer leaves no entry out for being within its bound: `GomoryCuts.shifted` keeps
    /// each with its bound, by which the coefficient of the cut is to be raised (CUT-05.6),
    /// and refuses the row where the column has no bound to shift from. What the consumer
    /// may rely on: a nonbasic column that is absent has the entry 0 exactly, for the ρ that
    /// was computed; no logical entry is zero; a structural entry that is zero has a bound
    /// that is not (a product that underflowed to 0 is a term that rounded, and the bound
    /// of a sum that is not exact is at least 2⁻¹⁰⁷⁴). Where a product or a sum overflowed,
    /// the entry or its bound is not finite (the entry can then even be 0: two products that rounded
    /// and cancel while their magnitudes add up to infinity). Such an entry is not known; it
    /// is handed out as it is, and the consumer rejects the row. The small entries of a row
    /// seen in practice are of neither kind: they are errors of ρ, far above their own
    /// `error` (one product with a ρ_i of 1e-17 has a bound of 1e-33), and reach the
    /// consumer as coefficients.
    ///
    /// Cost: one `btran` (O(m²) with the dense LU), one pass over the basic columns of A for
    /// the row error and one over the nonbasic ones for the entries and their bounds, each
    /// with the remainders of `dot`, and O(m). Nothing is cached between calls.
    ///
    /// - Precondition: `j` is a basic column of `[A −I]`: in `0..<n + m` with `position[j] >= 0`.
    func row(
        ofBasicColumn j: Int
    ) -> (
        structural: [(column: Int32, entry: Double, error: Double)], logical: [(row: Int32, entry: Double)],
        value: Double, rowError: Double
    )? {
        precondition(j >= 0 && j < position.count && position[j] >= 0, "Tableau: column \(j) is not basic")
        let r = Int(position[j])
        let rho = rho(position: r)
        let rowError = rowError(ofRho: rho, position: r)
        // False for a NaN and for an infinite error, as for one of 0.5 or more.
        guard rowError < Tableau.hopelessRowError else { return nil }

        let (n, a) = (lp.n, lp.a)
        var structural: [(column: Int32, entry: Double, error: Double)] = []
        for k in 0..<n where position[k] < 0 {
            let (entry, error, exact) = Tableau.dot(rho, column: k, of: a)
            // Only an exact zero is left out: a sum shown to be exact that is 0 (one without a
            // product that is not zero is such a sum). A sum that cancelled to 0 through
            // rounding has a bound and is handed out with it, as every entry within its
            // bound is: nothing is judged here.
            if exact && entry == 0 { continue }
            structural.append((Int32(k), entry, error))
        }
        var logical: [(row: Int32, entry: Double)] = []
        for i in 0..<lp.m where position[n + i] < 0 && rho[i] != 0 {
            logical.append((Int32(i), -rho[i]))
        }
        return (structural, logical, basicValue[r], rowError)
    }
}
