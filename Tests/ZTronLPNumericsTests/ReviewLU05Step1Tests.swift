// Review of step LU-05.1 of specification v0.2 (the initializer of `SparseLU` from a basis and
// the stored factors), by claude-opus-5-6. The finding suite is red on the code as it is, one
// bare test per finding; the confirmation suite is green and pins what the review checked and
// the tests of the group do not.

import Foundation
import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

/// The problem whose structural columns are the columns of the square matrix `dense`, and the
/// basis of all of them in order.
private func r5Problem(_ dense: [[Double]]) -> (lp: CompiledLP, basic: [Int32]) {
    let m = dense.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for i in 0..<m {
        for j in 0..<m where dense[i][j] != 0 { entries.append((i, j, dense[i][j])) }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: m, entries), c: [Double](repeating: 0, count: m),
        xl: [Double](repeating: 0, count: m), xu: [Double](repeating: inf, count: m),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    return (lp, (0..<m).map { Int32($0) })
}

/// A basis like an LP's: a hidden triangle of short columns with a small denser nucleus at its
/// end, 40 % logicals in the triangle and 15 % in the nucleus. The rows, the names of the 2m
/// structural columns and the basis positions are each in a random order, so that a row and a
/// position of the same index have nothing to do with each other (in `matrixLP` with
/// `mixedBasis` the large entry of position p stands in row p).
private func r5Basis(order m: Int, seed: UInt64) -> (lp: CompiledLP, basic: [Int32]) {
    var rng = SeededGenerator(seed: seed)
    func permutation(_ count: Int) -> [Int] {
        var p = Array(0..<count)
        for i in stride(from: count - 1, to: 0, by: -1) { p.swapAt(i, rng.integer(in: 0...i)) }
        return p
    }
    func value() -> Double { [1.0, -1, 2, -3, 0.5, rng.uniform(in: 0.1...5)][rng.integer(in: 0...5)] }
    let n = 2 * m
    let rowOrder = permutation(m)
    let name = permutation(n)
    let nucleus = min(m, 2 + rng.integer(in: 0...(m / 4)))
    var entries: [(row: Int, col: Int, value: Double)] = []
    var basic: [Int32] = []
    for t in 0..<m {
        let inNucleus = t >= m - nucleus
        basic.append(rng.chance(inNucleus ? 0.15 : 0.4) ? Int32(n + rowOrder[t]) : Int32(name[t]))
        entries.append((rowOrder[t], name[t], value()))
        if inNucleus {
            for s in (m - nucleus)..<m where s != t && rng.chance(0.6) { entries.append((rowOrder[s], name[t], value())) }
        } else {
            for _ in 0..<3 where rng.chance(0.6) {
                entries.append((rowOrder[rng.integer(in: (t + 1)...(m - 1))], name[t], value()))
            }
        }
        for _ in 0..<2 { entries.append((rng.integer(in: 0...(m - 1)), name[m + t], value())) }
    }
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: 0, count: n),
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: inf, count: n),
        rl: [Double](repeating: 0, count: m), ru: [Double](repeating: 1, count: m))
    return (lp, permutation(m).map { basic[$0] })
}

/// Σ_t (e(i_t) + eta t) · (U row t): the matrix the stored factors stand for, by row and basis
/// position, written from the fields alone.
private func r5Expanded(_ lu: SparseLU) -> DenseMatrix {
    var b = DenseMatrix(rows: lu.m, cols: lu.m)
    for t in lu.pivots.indices {
        for entry in lu.uRows[t] {
            b[Int(lu.pivots[t].row), Int(entry.position)] += entry.value
            for (k, multiplier) in zip(lu.etas[t].rows, lu.etas[t].multipliers) {
                b[Int(k), Int(entry.position)] += multiplier * entry.value
            }
        }
    }
    return b
}

/// What the sparse initializer throws, `nil` when it factors. The `catch` compiles only while
/// the initializer throws `NumericalError` and nothing else.
private func r5Error(
    _ problem: (lp: CompiledLP, basic: [Int32]), threshold: Double = 0.1, drop: Double = 1e-14, singularity: Double = 1e-11
) -> NumericalError? {
    do throws(NumericalError) {
        _ = try SparseLU(
            basic: problem.basic, lp: problem.lp, pivotThreshold: threshold, dropTolerance: drop,
            singularityTolerance: singularity)
        return nil
    } catch {
        return error
    }
}

/// The dense factorization of the same basis, `nil` when it throws.
private func r5Dense(_ problem: (lp: CompiledLP, basic: [Int32])) -> DenseLUBasis? {
    var dense = DenseLUBasis()
    return (try? dense.refactor(basic: problem.basic, lp: problem.lp)) == nil ? nil : dense
}

// Read again after LU-06.2 (2026-12-22), which replaced the placeholder of LU-05.1: the throw
// now names the positions without a pivot and the rows still active. Written on LU-05's
// state, these tests compared the thrown error with
// `NumericalError.singular(positions: [], rows: [])` (then `r5Empty`); they now ask for
// `.singular` whatever its lists, which are the subject of LU-06's tests. Nothing else in an
// expectation was changed.
private func r5IsSingular(_ error: NumericalError?) -> Bool {
    if case .some(.singular) = error { return true }
    return false
}

/// The big-M pair x − M·y + s = 0, y = 1 with s and y basic: B = [[−1, M], [0, 1]], position 0
/// the logical of row 0 and position 1 the column (M, 1).
private func r5BigM(_ bigM: Double) -> (lp: CompiledLP, basic: [Int32]) {
    var problem = r5Problem([[1, bigM], [0, 1]])
    problem.basic = [2, 1]
    return problem
}

// MARK: - Findings

@Suite struct ReviewLU05Step1FindingTests {
    /// Finding 1 (high for LU-08, which puts this type behind the calls of `DenseLUBasis`; the
    /// step does what §5.2 says; it corrects the author's G2, "`DenseLUBasis` has the same
    /// rule"). The two rules are not the same: the sparse floor is 1e-11 times the largest
    /// ENTRY of B, the dense one 1e-11 times the largest PIVOT (`DenseLU.largestPivot`, the
    /// largest |U_kk|, whatever the comment on `DenseLUBasis.singularityTolerance` says). So on
    /// the triangular big-M basis [[−1, 1e12], [0, 1]] the dense factorization has the pivots
    /// −1 and 1, accepts, and solves exactly; the sparse initializer refuses both pivots (1 is
    /// below 10) and throws `.singular`.
    @Test func aBasisTheDenseFactorizationSolvesIsNotThrownAsSingular() throws {
        let problem = r5BigM(1e12)
        let dense = try #require(r5Dense(problem), "the dense factorization accepts the basis")
        var x: [Double] = [3, 2]
        dense.ftran(&x)
        #expect(x == [2e12 - 3, 2], "and its solution is exact")
        #expect(r5Error(problem) == nil, "the sparse initializer throws")
    }

    /// Finding 2 (medium by the brief's rule, a false sentence; small in effect): the doc of
    /// `init(basic:lp:…)` says that the throw "says that B is singular, or was made so by the
    /// tolerances". It is also thrown for two healthy bases that no tolerance touched:
    /// [[2, 1], [1, 2]] with a `pivotThreshold` above 1 or NaN (no entry passes it; the
    /// argument is not checked, and LU-07.1 makes it a public property), and
    /// 1e308 · [[1, 1], [−1, 1]], whose update overflows. Red while the sentence stands.
    @Test func theDocOfTheThrowNamesEveryCause() throws {
        let healthy = r5Problem([[2, 1], [1, 2]])
        #expect(r5Error(healthy) == nil)
        for threshold in [1.5, Double.nan] { #expect(r5IsSingular(r5Error(healthy, threshold: threshold))) }
        #expect(r5IsSingular(r5Error(r5Problem([[1e308, 1e308], [-1e308, 1e308]]))))
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPNumerics/SparseLU.swift"), encoding: .utf8)
        #expect(
            !source.contains("both lists empty, which says that\n    /// B is singular, or was made so by the tolerances, and not where"),
            "a threshold above 1 and an overflow throw it too")
    }
}

// MARK: - Confirmations

@Suite struct ReviewLU05Step1ConfirmationTests {
    /// The same basis is the same matrix for both factorizations, and the stored factors are
    /// that matrix by row and basis position. 60 LP-like bases of order 5 to 64: both accept or
    /// both refuse; the factors expanded from the fields alone give B to 1e-12; and both solves
    /// agree with the dense ones to 1e-8 (relative to the solution's largest entry), with most
    /// pivots off the diagonal, so an index taken by row where it stands by position shows.
    /// A structural or logical column named twice in the same basis is always refused.
    @Test func theSameBasisIsTheSameMatrixForBothFactorizations() throws {
        var factored = 0
        var offDiagonal = 0
        var pivots = 0
        var logicals = 0
        for s in 0..<60 {
            let m = 5 + s
            var problem = r5Basis(order: m, seed: UInt64(9_000 + s))
            let b = basisMatrix(problem.basic, problem.lp)
            let dense = r5Dense(problem)
            let sparse = try? SparseLU(basic: problem.basic, lp: problem.lp)
            #expect((dense == nil) == (sparse == nil), "basis \(s): one factorization refuses it")
            if let dense, let lu = sparse {
                factored += 1
                pivots += m
                logicals += problem.basic.count { Int($0) >= problem.lp.n }
                offDiagonal += lu.pivots.count { $0.row != $0.position }
                let largest = b.storage.reduce(0) { max($0, abs($1)) }
                #expect(maxDifference(r5Expanded(lu).storage, b.storage) <= 1e-12 * largest, "basis \(s): the factors")
                var rng = SeededGenerator(seed: UInt64(77 + s))
                let rhs = randomVector(m, &rng)
                for transpose in [false, true] {
                    var x = rhs
                    var reference = rhs
                    if transpose { lu.btran(&x) } else { lu.ftran(&x) }
                    if transpose { dense.btran(&reference) } else { dense.ftran(&reference) }
                    let size = reference.reduce(0) { max($0, abs($1)) }
                    #expect(x.allSatisfy { $0.isFinite }, "basis \(s)")
                    #expect(maxDifference(x, reference) <= 1e-8 * size, "basis \(s), transpose \(transpose)")
                }
            }
            problem.basic[s % m] = problem.basic[(s + 1) % m]
            #expect(Set(problem.basic).count == m - 1)
            #expect(r5IsSingular(r5Error(problem)), "basis \(s) with a column named twice")
        }
        #expect(factored >= 55, "\(factored) factored")
        #expect(logicals * 5 > pivots, "\(logicals) logicals of \(pivots)")
        #expect(offDiagonal * 10 > pivots * 9, "\(offDiagonal) of \(pivots) pivots off the diagonal")
    }

    /// The defaults are used at their exact values (no argument given): a pivot at 1e-11 times
    /// the largest entry is taken and the next number below is refused; an update of 2⁻⁴⁶
    /// (1.42e-14) is kept and one of 2⁻⁴⁷ (7.1e-15) is dropped, which leaves no pivot.
    @Test func theDefaultsAreTheRowsNumbers() {
        func throwsAtTheDefaults(_ dense: [[Double]]) -> Bool {
            let (lp, basic) = r5Problem(dense)
            return (try? SparseLU(basic: basic, lp: lp)) == nil
        }
        #expect(!throwsAtTheDefaults([[1, 0], [0, 1e-11]]))
        #expect(throwsAtTheDefaults([[1, 0], [0, (1e-11).nextDown]]))
        // Only the drop decides here: the pivot is 2⁻⁴², the one update is
        // (2⁻⁴⁶ + update) − 1/4 · 2⁻⁴⁴ = update, exactly, and the floor is far below it.
        func scaled(_ update: Double) -> (lp: CompiledLP, basic: [Int32]) {
            r5Problem([[0x1p-42, 0x1p-44], [0x1p-44, 0x1p-46 + update]])
        }
        for (update, refused) in [(0x1p-46, false), (0x1p-47, true)] {
            let (lp, basic) = scaled(update)
            #expect(((try? SparseLU(basic: basic, lp: lp)) == nil) == refused, "an update of \(update)")
            #expect((try? SparseLU(basic: basic, lp: lp, dropTolerance: 0)) != nil, "without drops")
        }
    }

    /// Arguments outside their range do not trap and give no wrong factors on
    /// [[2, 1], [1, 2]]: the factorization is exact or it throws.
    @Test func argumentsOutsideTheirRangeThrowOrFactorExactly() throws {
        let problem = r5Problem([[2, 1], [1, 2]])
        let b = basisMatrix(problem.basic, problem.lp)
        for value in [-1.0, 0, 1] { #expect(r5Error(problem, threshold: value) == nil) }
        for value in [1.5, .infinity, .nan] { #expect(r5IsSingular(r5Error(problem, threshold: value))) }
        for value in [-1.0, 0, .nan] { #expect(r5Error(problem, drop: value) == nil) }
        #expect(r5IsSingular(r5Error(problem, drop: .infinity)))
        for value in [-1.0, 0] { #expect(r5Error(problem, singularity: value) == nil) }
        for value in [1, .infinity, .nan] { #expect(r5IsSingular(r5Error(problem, singularity: value))) }
        for value in [-1.0, 0, .nan] {
            let lu = try SparseLU(basic: problem.basic, lp: problem.lp, dropTolerance: value)
            #expect(r5Expanded(lu).storage == b.storage)
        }
    }

    /// The author's G1 and G2 against the dense factorization, run. G2's own basis,
    /// diag(1e12, −1), is refused by both (its large entry is a pivot), and both change their
    /// mind between 1e11 and 1.1e11. G1's basis, 1e-15 · [[2, 1], [1, 2]], is factored by the
    /// dense one; at 1e-14 the sparse one factors it too.
    @Test func theAuthorsTwoRefusalsAgainstTheDenseFactorization() {
        func diagonal(_ large: Double) -> (lp: CompiledLP, basic: [Int32]) {
            var problem = r5Problem([[large, 0], [0, 1]])
            problem.basic = [0, 3]
            return problem
        }
        #expect(r5Dense(diagonal(1e12)) == nil && r5IsSingular(r5Error(diagonal(1e12))))
        #expect(r5Dense(diagonal(1.1e11)) == nil && r5IsSingular(r5Error(diagonal(1.1e11))))
        #expect(r5Dense(diagonal(1e11)) != nil && r5Error(diagonal(1e11)) == nil)
        func small(_ unit: Double) -> (lp: CompiledLP, basic: [Int32]) { r5Problem([[2 * unit, unit], [unit, 2 * unit]]) }
        #expect(r5Dense(small(1e-15)) != nil && r5IsSingular(r5Error(small(1e-15))))
        #expect(r5Dense(small(1e-14)) != nil && r5Error(small(1e-14)) == nil)
        // The big-M basis of finding 1 is factored by both up to a largest entry of 1e11.
        #expect(r5Dense(r5BigM(1e11)) != nil && r5Error(r5BigM(1e11)) == nil)
    }

    /// "The arrays move out of the workspace; no entry is copied": the arrays of the factors
    /// are the workspace's own buffers.
    @Test func theFactorsShareTheWorkspacesArrays() {
        let problem = r5Basis(order: 30, seed: 9_025)
        var workspace = SparseLU.Workspace(basic: problem.basic, lp: problem.lp)
        _ = workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11)
        let lu = SparseLU(factors: workspace)
        func address<T>(_ array: [T]) -> UnsafeRawPointer? { array.withUnsafeBytes { $0.baseAddress } }
        #expect(!lu.uRows.isEmpty)
        #expect(address(lu.pivots) == address(workspace.pivots))
        #expect(address(lu.etas) == address(workspace.lEtas))
        #expect(address(lu.uRows) == address(workspace.uRows))
        #expect(zip(lu.uRows, workspace.uRows).allSatisfy { address($0) == address($1) })
    }

    /// Factors of no matrix (`init(m:)`) and factors short of m pivots (`init(factors:)`), which
    /// only the module can make: the solves do not trap and give 0 where no pivot is, not a
    /// solution. `init(basic:lp:…)` never returns such factors.
    @Test func factorsShortOfMSolveToZerosWhereNoPivotIs() {
        var x: [Double] = [1, 2, 3]
        SparseLU(m: 3).ftran(&x)
        #expect(x == [0, 0, 0])
        x = [1, 2, 3]
        SparseLU(m: 3).btran(&x)
        #expect(x == [0, 0, 0])
        let problem = r5Problem([[2, 0, 0], [0, 0, 0], [0, 0, 4]])
        var workspace = SparseLU.Workspace(basic: problem.basic, lp: problem.lp)
        #expect(workspace.factorize(pivotThreshold: 0.1, dropTolerance: 1e-14, singularityTolerance: 1e-11) == 2)
        x = [2, 5, 4]
        SparseLU(factors: workspace).ftran(&x)
        #expect(x == [1, 0, 1])
        #expect(r5IsSingular(r5Error(problem)))
    }
}
