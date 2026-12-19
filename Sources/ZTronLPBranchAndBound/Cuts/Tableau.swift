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
/// the entries of `row(ofBasicColumn:)` are computed from the unscaled matrix.
struct Tableau: Sendable {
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
    /// what a solve that is off does to a row. Only the `Scaling` of `scaled` is read.
    ///
    /// - Throws: `NumericalError.factorizationFailed` for a malformed `basis.status`, as above.
    /// - Precondition, checked: `lp.scaling == nil`; `x.count == lp.n`; `scaled` carries its
    ///   `Scaling` and has the rows, columns and entry count of `lp`.
    /// - Precondition, **not checked** (the protocol offers no way to):
    ///   - `scaled` is a scaled copy of `lp` itself and not of another problem of that shape;
    ///   - `factorization` has been `refactor`ed, with the columns `basic` of `scaled` in
    ///     ascending order. One that never was makes `btran` and `ftran` do nothing:
    ///     `ftran(_:)` and `rho(position:)` return their input scaled, unsolved, and a row of
    ///     `row(ofBasicColumn:)` is the identity of that multiplier, which is no row of B⁻¹;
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

    /// `x + y` rounded upward: the computed sum where the addition was exact or rounded up,
    /// the next double above it where it rounded down. Never below the exact sum, for
    /// operands of either sign (`sumUpward(u, -l)` is a difference rounded upward); infinite
    /// or not a number where the computed sum is.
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

    /// `x / y` rounded upward, for `x ≥ 0` and `y > 0`: never below the exact quotient. The
    /// computed quotient where the division was exact or rounded up, the next double above it
    /// where it rounded down, which the remainder `x − q·y` says (one fused multiply-add). A
    /// quotient whose product with `y` is below `smallestCertifiedProduct`, or that is
    /// subnormal or underflowed to 0, is stepped up without asking: that remainder is not to
    /// be trusted. Infinite or not a number where the computed quotient is.
    static func quotientUpward(_ x: Double, _ y: Double) -> Double {
        let q = x / y
        if x == 0 { return q }
        let uncertain = q * y < smallestCertifiedProduct || q.isSubnormal
        return (x.addingProduct(-q, y) > 0 || uncertain) ? q.nextUp : q
    }

    // MARK: Sums to second order

    /// Adds the exact product `x·y` to a sum held as `(high, low, error)`: a sum S that is
    /// `high + low + θ` with `|θ| ≤ error` going in is `S + x·y` in the same sense coming out.
    /// One step of the accounting of §6.5 steps 1 and 2 (the entries of a row; from CUT-05.10
    /// on, the elimination of a column and the right-hand side of the shifted row).
    ///
    /// The step, with the names of `Step` in `verification/lean/CutAccounting.lean`:
    ///
    /// - `p = fl(x·y)` and `r = fl(x·y − p)`, one fused multiply-add. For a product of at
    ///   least `smallestCertifiedProduct` in magnitude `r` is the exact remainder. Below that
    ///   it is not to be trusted (it can have rounded, and the product can have underflowed
    ///   to 0 itself): `p + r` is within half a step of the subnormal range of `x·y`, and a
    ///   whole step, 2⁻¹⁰⁷⁴, is added to `error`, whether anything rounded or not (`u`);
    /// - `s = fl(high + p)`, with `e`, what that addition rounds away, exactly
    ///   (`sumRemainder`): the high parts are summed without loss;
    /// - `g = fl(e + r)` and `t = fl(low + g)`, the two additions into the low part. Each can
    ///   round. What each loses is measured exactly, by `sumRemainder` again, and added in
    ///   magnitude to `error`;
    /// - each addition into `error` is rounded upward (`sumUpward`): the new `error` is not
    ///   below `error + |lost₁| + |lost₂| + u` in exact numbers;
    /// - `high` becomes `s` and `low` becomes `t`. The pair is not put in order here (where
    ///   the high parts cancel, `low` is the larger): `renormalized` does that, once, at
    ///   the end.
    ///
    /// This is `stepOf` of the Lean file. `stepOf_ok` and `step_invariant` there show that the
    /// step keeps `|S − (high + low)| ≤ error`, from any state in which it holds and whatever
    /// the roundings were; what they take from doubles is that a two-sum is exact, that `r`
    /// is within `u` of the true remainder, and that the additions into `error` round
    /// upward (`upward_chain`).
    ///
    /// **A zero factor.** A product that is 0 because a factor is 0 is exactly 0 and is no
    /// term: nothing moves and nothing is charged. A ρ_i of 0, or a bound of 0, does not cost
    /// a sum its exactness. A zero times what is not finite is not a number, and is a term.
    ///
    /// **Not finite.** A product, a sum or a remainder that is not finite makes `error`
    /// `+∞`, never a NaN, and it stays `+∞` through every later step: nothing is known of
    /// the sum, and `high` and `low` are not to be read. The code asks one question for all
    /// of them, whether `error` is finite: a product that is not finite makes the sum so, a
    /// sum that is not finite has a remainder that is not a number (`sumRemainder`), and
    /// `sumUpward` hands that on.
    ///
    /// The accounting is that of `RowActivity.add` (`ZTronLPCore`, `Model/RowActivity.swift`),
    /// which is private to its file and is written again here. Two things differ. That one
    /// puts the pair in order after every product, this one once at the end, as the Lean
    /// model does. And that one rounds its allowance upward by a step of `nextUp` on every
    /// loss, where `sumUpward` steps only when the addition rounded down: a sum that lost
    /// 2⁻¹²⁰ once has the error 2⁻¹²⁰.
    ///
    /// Cost: one multiplication, one fused multiply-add and about thirty additions.
    static func addProduct(_ x: Double, _ y: Double, high: inout Double, low: inout Double, error: inout Double) {
        let product = x * y
        // Zero by a zero factor: exactly zero, and no term. Zero with neither factor zero:
        // the product underflowed, and is a term whose remainder proves nothing.
        if product == 0 && (x == 0 || y == 0) { return }
        let remainder = (-product).addingProduct(x, y)      // r: x·y − p, exact from 2⁻⁹⁶⁸ on
        let sum = high + product
        let rest = sumRemainder(high, product, sum: sum)    // e: high + p − sum, exactly
        let gathered = rest + remainder                     // g
        let tail = low + gathered                           // t
        // What the two additions into the low part rounded away, each exactly, into the
        // error; then the charge of a product whose remainder is not to be trusted.
        error = sumUpward(error, abs(sumRemainder(rest, remainder, sum: gathered)))
        error = sumUpward(error, abs(sumRemainder(low, gathered, sum: tail)))
        if abs(product) < smallestCertifiedProduct { error = sumUpward(error, Double.leastNonzeroMagnitude) }
        // Anything above that was not finite has reached `error` as an infinity or a NaN.
        if !error.isFinite { error = .infinity }
        (high, low) = (sum, tail)
    }

    /// A sum held as `(high, low, error)` (`addProduct`) with its pair in order:
    /// `value = fl(high + low)`, the double nearest to the pair's exact sum, and `low` what
    /// that addition rounds away, exactly (`sumRemainder`), so that `|low| ≤ ulp(value) / 2`
    /// and `value + low` is `high + low` to the last digit. The sum S that the pair stood
    /// for is `value + low + θ` with `|θ| ≤ error`: `A1_entry` of
    /// `verification/lean/CutAccounting.lean`. `error` is handed on as it is; it is `+∞`
    /// where the addition overflowed, where a part is not finite, and where `error` came in
    /// as a NaN, and `value` and `low` are then not to be read.
    static func renormalized(high: Double, low: Double, error: Double) -> (value: Double, low: Double, error: Double) {
        let value = high + low
        let rest = sumRemainder(high, low, sum: value)
        // `rest` is not a number where `value` or a part is not finite.
        return (value, rest, rest.isFinite && error.isFinite ? error : .infinity)
    }

    /// The dot product `ρ·a_k` of ρ with column k of `a` to second order (§6.5 step 1): the
    /// exact `Σ ρ_i·a_ik` is `value + low + θ` with `|θ| ≤ error`. `value` is the double
    /// nearest to `value + low`, so `|low| ≤ ulp(value) / 2`; `error ≥ 0`.
    ///
    /// The sum is `addProduct` over the entries of the column, in their order, from
    /// (0, 0, 0), and `renormalized` at the end. In words: each product of two factors that
    /// are not zero is taken with its remainder, one fused multiply-add; the high parts are
    /// summed with the remainders of their additions, so that nothing of them is lost; the
    /// remainders of the products and of those additions are summed into the low part; and
    /// what each addition into the low part loses is measured and added in magnitude to
    /// `error`, upward. A product below `smallestCertifiedProduct` in magnitude, one that
    /// underflowed to 0 included, adds 2⁻¹⁰⁷⁴ to `error`. Nothing here is a tolerance or an
    /// a-priori bound: `error` is what the low part was seen to lose, and 0 when it lost
    /// nothing. (ρ = (1, −fl(1/3)) on the column (1, 3): the doubles add up to 0, and the
    /// result is (2⁻⁵⁴, 0, 0), the exact sum; summed to nearest it is 0, of which no more is
    /// known than a bound of 8.9e-16.) In a 0/±1 problem nearly every sum has `low` and
    /// `error` 0: a sum whose products and additions are all exact always has.
    ///
    /// That the result bounds the exact sum is `A1_entry` of
    /// `verification/lean/CutAccounting.lean`, proved over the rationals for any rounding of
    /// each operation; `A1b_every_prefix` is the same after every product.
    ///
    /// **Not finite.** Where a product, a sum or a remainder is not finite, ρ and the column
    /// included, `error` is `+∞` (never a NaN), and `value` and `low` say nothing.
    ///
    /// Cost: one pass over the column; per entry that is not skipped, one multiplication,
    /// one fused multiply-add and about thirty additions.
    static func measuredDot(
        _ rho: [Double], column k: Int, of a: SparseCSC
    ) -> (value: Double, low: Double, error: Double) {
        var (high, low, error) = (0.0, 0.0, 0.0)
        for p in a.range(ofColumn: k) {
            addProduct(rho[Int(a.rowIndex[p])], a.values[p], high: &high, low: &low, error: &error)
        }
        return renormalized(high: high, low: low, error: error)
    }

    /// Row `r` of B⁻¹ in the space of `lp`: ρ = B⁻ᵀ·e_r, as `d_r·(B_s⁻ᵀ·e_r)_i·r_i`; `m`
    /// entries, one per row of the problem.
    ///
    /// It is the multiplier of the tableau row of the column `basic[r]`: that row of
    /// `B⁻¹·[A −I]` has the entry `ρ·a_k` at a structural column `k` and `ρ·(−e_i) = −ρ_i` at
    /// the logical of row `i`, and so 1 at `basic[r]` and 0 at every other basic column.
    /// That is the exact ρ. How far the computed one is from it is not measured, here or
    /// elsewhere: the row of any ρ is an identity (`Row`), and `row(ofBasicColumn:)` hands
    /// out what this one gives on the basic columns as entries of the row.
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

    // MARK: Rows (§6.5 step 1)

    /// A row of the tableau as the combination of the problem's rows with one multiplier ρ,
    /// on every column of `[A −I]`: `Σ_k α_k·x_k + Σ_i α_{n+i}·s_i = 0` with `α_k = ρᵀ·a_k`
    /// for a structural column and `α_{n+i} = −ρ_i` for the logical of row i.
    ///
    /// **An identity, not an approximation of a tableau row.** The equation holds at every
    /// point with `s = A·x`, feasible or not, and for any ρ: it is `ρᵀ·(A·x − s) = 0`
    /// (`W1_row_identity` of `verification/lean/GomoryWholeRow.lean`). Nothing in the row
    /// says how close ρ is to a row of B⁻¹, and nothing needs to: the columns of the basis
    /// are columns of the row like the others. For an exact ρ the row's own column would
    /// have the entry 1 and the other basic columns 0; for the computed one the basic
    /// structural columns have what the sums give (1 − 5.6e-17, 5.6e-17, or −1e-12 after a
    /// solve that is off), and those numbers are terms of the row. The basic logical of
    /// another row has no entry in a row of `row(ofBasicColumn:)`, which sets its multiplier
    /// to 0, the value it has in the exact row. So there is no error of the row, and no row is
    /// refused.
    ///
    /// **What an entry is.** The exact coefficient of its column is `entry + low + θ` with
    /// `|θ| ≤ error`:
    /// - a structural entry is `Tableau.measuredDot` of ρ with the column: `entry` the
    ///   double nearest to the sum, `low` what that double lacks, `error` what the low part
    ///   was seen to lose (0 in most sums of a 0/±1 problem);
    /// - a logical entry is the number `−ρ_i` itself: `low` and `error` are 0;
    /// - an entry that `GomoryCuts.eliminate` has moved, structural or logical, is the
    ///   coefficient of the row after the elimination: what it was, less the quotient times
    ///   the column's coefficient in the eliminating row, with what the move lost and what
    ///   the quotient may be off by in its `error`. That is why a logical has the three
    ///   fields.
    ///
    /// With the entries as they are stored, the row therefore reads
    /// `Σ (entry + low)·x_k + Σ (entry + low)·s_i = 0` to within `Σ error·|x_k| + Σ error·|s_i|`,
    /// at every point with `s = A·x` (`W1b_computed_entries`).
    ///
    /// **An entry that is not finite is in the row.** The row has no refusal, so what is not
    /// a number is handed out, and the row bounds nothing then. Which of the three numbers
    /// can fail while the others are finite depends on where the entry comes from:
    /// - a structural entry of `row(ofBasicColumn:)`: where a product or a sum of its dot product was
    ///   not finite the `error` is `+∞`, never a NaN, and `entry` and `low` say nothing. The
    ///   `error` is finite only when `entry` and `low` are;
    /// - a logical entry of `row(ofBasicColumn:)`: a ρ_i that is not finite comes as the `entry` `−ρ_i`
    ///   with `low` and `error` 0. There the `entry` is the only number that tells;
    /// - an entry that `GomoryCuts.eliminate` has moved, structural or logical: all three
    ///   numbers are finite, or the elimination has answered `false` and left the row as it
    ///   was. Its `low` is no longer 0 on a logical, and it is the remainder of a finite sum;
    /// - a row built by hand promises nothing: its `low` can be what the others are not.
    ///
    /// So it is the consumer that refuses: **before reading a row, test that the `entry`,
    /// the `low` and the `error` of every entry are finite**, and derive nothing from a row
    /// that fails. (On a row that `row(ofBasicColumn:)` and `eliminate` produced the test of
    /// `low` adds nothing to the other two; it costs a comparison and holds for any row.) The
    /// shift of §6.5 step 2 is that consumer: `GomoryCuts.shifted` tests the three numbers of
    /// every entry first, and refuses the row as `.notFinite`.
    struct Row: Sendable {
        /// `(k, entry, low, error)` for the structural columns, the basic ones included, in
        /// ascending k. A column is absent only when its three numbers are 0: its exact
        /// coefficient is then 0 for this ρ (every product of the sum has a zero factor, or
        /// the sum cancelled with nothing lost).
        var structural: [(column: Int32, entry: Double, low: Double, error: Double)]
        /// `(i, entry, low, error)` for the logicals, in ascending i. The index is the **row**
        /// i in `0..<m`, not the column `n + i`. A logical is absent only when its three
        /// numbers are 0: from `row(ofBasicColumn:)`, when its ρ_i is exactly 0, as it is for
        /// every basic logical but the row's own column (set to 0 there). Such a logical can
        /// get an entry from an elimination through its row (`GomoryCuts.eliminate`).
        var logical: [(row: Int32, entry: Double, low: Double, error: Double)]
        /// The basic column of `[A −I]` the row belongs to: a structural column `j < n`, or
        /// `n + i` for the logical of row i. Its own entry is in `structural` or `logical`,
        /// and is 1 only to the rounding of the solve (3·fl(1/3) is 1 − 2⁻⁵⁴);
        /// `GomoryCuts.scaledToOwnColumn` makes it exactly 1.
        var basicColumn: Int32
        /// The coordinate of the tableau's point on `basicColumn`: `x[j]`, or the activity
        /// `a_i·x` for a logical. For choosing rows (the most fractional first). **Not** the
        /// right-hand side of the row, and the fraction of a cut must not be taken from it:
        /// an engine accepts a point whose nonbasic columns and rows miss their bounds by
        /// its tolerance, and an entry of the row multiplies the miss. The right-hand side
        /// is computed from the bounds (§6.5 step 2).
        var value: Double
    }

    /// The row of the basic column `j` on every column of `[A −I]` (`Row`): with
    /// `r = position[j]`, ρ is `rho(position: r)` with the component of every row whose
    /// logical is basic and is not `j` set to 0; from that ρ, an entry by `measuredDot` for
    /// every structural column, the basic ones included, and `(−ρ_i, 0, 0)` for every logical
    /// whose ρ_i is not 0: the nonbasic ones, and the row's own column where it is a logical.
    /// Not optional: there is no error of the row and nothing is refused.
    ///
    /// **The multipliers of the basic logicals.** In the exact tableau row the component of
    /// a row whose logical is basic at another position is 0 (`B4_basic_logical_multiplier`
    /// of `verification/lean/GomoryBasicLogicals.lean`): what the solve leaves there is
    /// rounding, which the logical would carry as a term of its own. Set to 0, it gives the
    /// logical no entry (`B2_logical_in`) and every structural column the entry of the new
    /// ρ, `α_k − Σ ρ_i·a_ik` over those rows (`B2_entries`): a column with no entry in them
    /// keeps its entry (`B5_untouched_column`), and the others move by at most
    /// `Σ |ρ_i|·|a_ik|` (`B5_entries_move`). The row of that ρ is an identity as the row of
    /// any ρ is (`B3_row_identity`). Where the row is of a logical, that logical keeps its
    /// component, which is −1 in the exact row (`B4_own_logical_is_not_zero`): its entry is
    /// the row's 1.
    ///
    /// **Zeros.** A structural column is left out only when entry, low and error are all 0,
    /// which is a statement about the sum and not about its size: the exact coefficient is 0
    /// for this ρ. Everything else is handed out, a sum that cancelled to 0 with an `error`
    /// above 0 included, and the noise on the basic structural columns too: a column left
    /// out for being small would be a term that the identity lacks, and the row has no error
    /// to cover one. A logical is left out only when its ρ_i is exactly 0, as that of every
    /// basic logical but the row's own column is.
    ///
    /// **Not finite.** An entry whose sum was not finite is handed out with the `error`
    /// `+∞`, and a ρ_i that is not finite as it is, but on a row whose logical is basic and
    /// is not `j`, where it is set to 0 like any other: the consumer tests the three numbers
    /// of every entry before it reads the row (`Row`).
    ///
    /// Cost: one `btran` (O(m²) with the dense LU) and one pass over all the columns of A,
    /// with the arithmetic of `measuredDot` on each stored entry (a multiplication, a fused
    /// multiply-add and about thirty additions), and O(m). Nothing is cached between calls.
    ///
    /// - Precondition: `j` is a basic column of `[A −I]`: in `0..<n + m` with `position[j] >= 0`.
    func row(ofBasicColumn j: Int) -> Row {
        precondition(j >= 0 && j < position.count && position[j] >= 0, "Tableau: column \(j) is not basic")
        let r = Int(position[j])
        var rho = rho(position: r)
        let (n, a) = (lp.n, lp.a)
        // The multiplier of a row whose logical is basic and is not the row's own column: 0, as
        // in the exact row, before any entry is computed.
        for i in 0..<lp.m where position[n + i] >= 0 && n + i != j { rho[i] = 0 }
        var structural: [(column: Int32, entry: Double, low: Double, error: Double)] = []
        structural.reserveCapacity(n)
        for k in 0..<n {
            let (entry, low, error) = Tableau.measuredDot(rho, column: k, of: a)
            // Only a coefficient that is exactly 0 is left out. A NaN is not equal to 0, and
            // an entry that is not finite stays in the row with its infinite error.
            if entry == 0 && low == 0 && error == 0 { continue }
            structural.append((Int32(k), entry, low, error))
        }
        var logical: [(row: Int32, entry: Double, low: Double, error: Double)] = []
        for i in 0..<lp.m where rho[i] != 0 {
            logical.append((Int32(i), -rho[i], 0, 0))
        }
        return Row(structural: structural, logical: logical, basicColumn: Int32(j), value: basicValue[r])
    }
}
