enum CutFamily { case gomory, knapsackCover }
enum Tableau {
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
static let smallestCertifiedProduct = 0x1p-968 }
struct AT { var colStart:[Int]; var rowIndex:[Int32]; var values:[Double]; func range(ofColumn i:Int)->Range<Int>{ colStart[i]..<colStart[i+1]} }
struct CompiledLP { var n:Int; var aT:AT }
struct GomoryRow { var terms:[(column: Int32, gamma: Double, atUpper: Bool, bound: Double)] }
enum GomoryCuts {
    struct Substitution: Sendable {
        /// c_k for every structural column k, as far as the terms substituted give it.
        var coefficient: [Double]
        /// What `coefficient[k]` may be off by. 0 for a coefficient that is one `±γ_j`.
        var coefficientError: [Double]
        /// C, as far as the terms substituted give it: the cut is `Σ c_k·x_k ≥ r + C`.
        var constant = 0.0
        /// What `constant` may be off by.
        var constantError = 0.0

        /// Nothing substituted yet, over `n` structural columns: every number 0.
        init(structuralColumns n: Int) {
            coefficient = [Double](repeating: 0, count: n)
            coefficientError = [Double](repeating: 0, count: n)
        }

        /// Adds `value` to c_k. The first value on a column is stored as it is, with no
        /// error; from the second on, what the addition rounds away is recorded.
        private mutating func add(_ value: Double, toColumn k: Int) {
            let sum = coefficient[k] + value
            let remainder = Tableau.sumRemainder(coefficient[k], value, sum: sum)
            coefficient[k] = sum
            coefficientError[k] = Tableau.sumUpward(coefficientError[k], abs(remainder))
        }

        /// Adds `sign·gamma·factor` to `value`, and to `error` what the product and the
        /// addition round away, in magnitude and upward. `sign` is 1 or −1.
        private static func add(
            _ gamma: Double, times factor: Double, sign: Double, to value: inout Double, error: inout Double
        ) {
            let product = gamma * factor
            // γ·factor − product, exactly, where the product is large enough for it.
            var lost = abs((-product).addingProduct(gamma, factor))
            if abs(product) < Tableau.smallestCertifiedProduct, gamma != 0, factor != 0 {
                lost = Tableau.sumUpward(lost, Double.leastNonzeroMagnitude)
            }
            let sum = value + sign * product
            lost = Tableau.sumUpward(lost, abs(Tableau.sumRemainder(value, sign * product, sum: sum)))
            value = sum
            error = Tableau.sumUpward(error, lost)
        }

        /// Adds `sign·gamma·bound` to C, with what the product and the addition round away.
        private mutating func addToConstant(_ gamma: Double, times bound: Double, sign: Double) {
            var (value, error) = (constant, constantError)
            Self.add(gamma, times: bound, sign: sign, to: &value, error: &error)
            (constant, constantError) = (value, error)
        }

        /// §6.5 step 4 for the structural terms of `row`: each t_j on a structural column j
        /// replaced by `x_j − bound` (at lower) or `bound − x_j` (at upper), with the bound
        /// the term carries; the problem is not read. `±γ_j` goes to `coefficient[j]` and
        /// `±γ_j·bound` to `constant`, each with what it rounds away. The terms on logicals
        /// are left alone.
        ///
        /// **Guarantees** that after it `coefficient`, `constant` and the two errors are
        /// those of the terms substituted before and the structural terms of `row` together
        /// (the doc of the type). A coefficient that is one `±γ_j` is exact: its error is 0.
        /// A second term on a column is added like any other number, by the error-free sum.
        ///
        /// - Precondition: every structural term of `row` is on a column below
        ///   `coefficient.count`.
        mutating func substituteStructurals(of row: GomoryRow) {
            for term in row.terms where Int(term.column) < coefficient.count {
                let sign: Double = term.atUpper ? -1 : 1
                add(sign * term.gamma, toColumn: Int(term.column))
                addToConstant(term.gamma, times: term.bound, sign: sign)
            }
        }

        /// §6.5 step 4 for the terms of `row` on logicals: each t_j on the logical of a row
        /// i replaced by `s_i − bound` (at lower) or `bound − s_i` (at upper), with the bound
        /// the term carries and `s_i = Σ_k a_ik·x_k`. `±γ_j·a_ik` goes to `coefficient[k]` for
        /// every stored coefficient of row i, read through the transpose `lp.aT`, and
        /// `±γ_j·bound` to `constant`: every product and every addition with what it rounds
        /// away, in `coefficientError[k]` and in `constantError`. The problem is read for
        /// the coefficients of the row and for nothing else. The structural terms are left
        /// alone.
        ///
        /// **Guarantees** that after it `coefficient`, `constant` and the two errors are
        /// those of the terms substituted before and the terms of `row` on logicals together
        /// (the doc of the type; a term on a logical is in `F3a_substitution_identity` as
        /// `σ_j·γ_j·a_ik` on every column k of its row). A row without a coefficient gives
        /// its term to the constant alone: its logical is 0 at every point.
        ///
        /// The additions are made in the order of the terms and, within a row, of the
        /// transpose. A sum of doubles depends on its order: so do the coefficient and its
        /// error, and each order's error is a bound for that order's coefficient.
        ///
        /// Cost: O(Σ length of the rows of the terms).
        ///
        /// **Assumes** that `lp` is the problem the row was taken from and that `lp.aT` is
        /// the transpose of `lp.a`.
        /// - Precondition: `coefficient.count == lp.n`.
        mutating func substituteLogicals(of row: GomoryRow, lp: CompiledLP) {
            let n = lp.n
            precondition(coefficient.count == n, "Substitution: \(coefficient.count) columns for a problem of \(n)")
            for term in row.terms where Int(term.column) >= n {
                let sign: Double = term.atUpper ? -1 : 1
                for p in lp.aT.range(ofColumn: Int(term.column) - n) {
                    let k = Int(lp.aT.rowIndex[p])
                    var (value, error) = (coefficient[k], coefficientError[k])
                    Self.add(term.gamma, times: lp.aT.values[p], sign: sign, to: &value, error: &error)
                    (coefficient[k], coefficientError[k]) = (value, error)
                }
                addToConstant(term.gamma, times: term.bound, sign: sign)
            }
        }

        /// The structural columns of the substituted cut, ascending: those whose coefficient
        /// or whose coefficient error is not 0 (CUT-06.3). A column whose coefficient
        /// cancelled to 0 while its error did not is one of them: its true coefficient is
        /// within the error of 0, on either side. "Not 0" is `!= 0`, which a NaN satisfies:
        /// a coefficient or an error that is not a number keeps its column.
        var columns: [Int32] {
            coefficient.indices.filter { coefficient[$0] != 0 || coefficientError[$0] != 0 }.map { Int32($0) } } } }
struct Cut: Sendable {
    /// Structural columns, strictly ascending. Set by the initializers: see **Form**.
    var columns: [Int32]
    /// `coefficients[t]` multiplies `x[columns[t]]`; as many as `columns`. No entry is exactly
    /// zero after an initializer. Set by the initializers: see **Form**.
    var coefficients: [Double]
    /// The right-hand side: every cut is stored as `Σ a_j·x_j ≥ lower`.
    var lower: Double
    /// The separator the cut comes from.
    var family: CutFamily
    /// `(lower − a·x*) / ‖a‖₂` at the point the cut was separated from; 0 until
    /// `setEfficacy(at:)` or `clean(against:minEfficacy:at:lower:upper:)` has set it.
    var efficacy: Double

    /// The cut `Σ coefficients[t]·x[columns[t]] ≥ lower`.
    ///
    /// The columns may come in any order. A column listed more than once gets the sum of its
    /// coefficients, added in the order given (what `CompiledLP.appendingRows` does with such a
    /// row). A coefficient that is exactly zero, given or as such a sum, is not stored:
    /// `0·x_j` contributes nothing at any finite `x_j`, so the inequality is the same one;
    /// `appendingRows` would not store the entry either; and a stored zero would count as a
    /// term of the support and as the smallest magnitude of the dynamism test of `clean`.
    /// A coefficient that is NaN or infinite is stored as it is: `clean` rejects such a cut.
    ///
    /// - Precondition: `columns.count == coefficients.count`.
    init(columns: [Int32], coefficients: [Double], atLeast lower: Double, family: CutFamily) {
        precondition(
            columns.count == coefficients.count,
            "Cut: \(columns.count) columns and \(coefficients.count) coefficients")
        // By column, and by position among equal columns: the order of the sums is the order
        // given, whatever the sort does with equal keys.
        let order = columns.indices.sorted { columns[$0] != columns[$1] ? columns[$0] < columns[$1] : $0 < $1 }
        var sortedColumns: [Int32] = []
        var sums: [Double] = []
        sortedColumns.reserveCapacity(order.count)
        sums.reserveCapacity(order.count)
        var t = 0
        while t < order.count {
            let column = columns[order[t]]
            var sum = coefficients[order[t]]
            t += 1
            while t < order.count, columns[order[t]] == column {
                sum += coefficients[order[t]]
                t += 1
            }
            if sum != 0 {                               // a NaN sum is kept, for `clean` to reject
                sortedColumns.append(column)
                sums.append(sum)
            }
        }
        self.columns = sortedColumns
        self.coefficients = sums
        self.lower = lower
        self.family = family
        self.efficacy = 0
    }

    /// The cut `Σ coefficients[t]·x[columns[t]] ≤ upper`, stored in ≥ form as
    /// `Σ −coefficients[t]·x[columns[t]] ≥ −upper`. Negation is exact, so the two forms are the
    /// same inequality.
    ///
    /// - Precondition: `columns.count == coefficients.count`.
    init(columns: [Int32], coefficients: [Double], atMost upper: Double, family: CutFamily) {
        self.init(columns: columns, coefficients: coefficients.map { -$0 }, atLeast: -upper, family: family)
    }

    // MARK: Measures
    func violation(at x: [Double]) -> Double {
        var activity = 0.0
        for t in columns.indices { activity += coefficients[t] * x[Int(columns[t])] }
        return lower - activity
    }

    /// The form the type promises: as many coefficients as columns, columns strictly ascending.
    var isWellFormed: Bool {
        columns.count == coefficients.count && zip(columns, columns.dropFirst()).allSatisfy { $0 < $1 }
    }

    /// True when `lower` and every coefficient are finite: neither NaN nor infinite.
    var isFinite: Bool {
        lower.isFinite && coefficients.allSatisfy(\.isFinite)
    }

    /// The largest coefficient magnitude `largest`, and `‖a / largest‖₂`, a number between 1
    /// and the square root of the number of terms. The norm is their product; taking the
    /// largest magnitude out before squaring keeps the squares from underflowing (below about
    /// 1e-154) and from overflowing (above about 1e154). `(0, 0)` for a cut without a nonzero
    /// coefficient, and `(∞, 0)` when a coefficient is infinite.
    private var scaledLength: (largest: Double, length: Double) {
        var largest = 0.0
        for a in coefficients where abs(a) > largest { largest = abs(a) }
        guard largest > 0, largest.isFinite else { return (largest, 0) }
        var squares = 0.0
        for a in coefficients {
            let scaled = a / largest
            squares += scaled * scaled
        }
        return (largest, squares.squareRoot())
    }

    /// `‖a‖₂`, the Euclidean norm of the coefficients, computed with the largest magnitude
    /// divided out so that it neither underflows nor overflows where the norm itself is a
    /// double; 0 for a cut without a nonzero coefficient, `+∞` when a coefficient is infinite.
    /// O(terms): nothing is cached, because the fields can be written.
    var norm: Double {
        let (largest, length) = scaledLength
        return largest > 0 && largest.isFinite ? largest * length : largest
    }

    /// Stores `violation(at: x) / norm` in `efficacy`: the Euclidean distance from `x` to the
    /// cut's hyperplane, positive on the violated side. A cut without a nonzero coefficient
    /// has norm 0 and cuts nothing off: its efficacy is 0, not a division by zero.
    ///
    /// - Precondition: as `violation(at:)`.
    mutating func setEfficacy(at x: [Double]) {
        let length = norm
        efficacy = length > 0 ? violation(at: x) / length : 0
    }

}
