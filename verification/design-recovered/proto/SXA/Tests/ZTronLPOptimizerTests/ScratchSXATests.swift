import Testing
import ZTronLPOptimizer
import ZTronLPTestSupport

private let inf = Double.infinity

private func dense(
    c: [Double], rows: [[Double]], rl: [Double], ru: [Double], xl: [Double], xu: [Double],
    integer: [Int32] = [], sense: ObjectiveSense = .minimize
) -> CompiledLP {
    let n = c.count
    var entries: [(row: Int, col: Int, value: Double)] = []
    for (i, row) in rows.enumerated() {
        for (j, v) in row.enumerated() where v != 0 { entries.append((i, j, v)) }
    }
    let flip: Double = sense == .maximize ? -1 : 1
    return CompiledLP(
        a: SparseCSC.fromTriplets(rows: rows.count, cols: n, entries), c: c.map { flip * $0 }, sense: sense,
        xl: xl, xu: xu, rl: rl, ru: ru, integerColumns: integer)
}

@Suite struct ScratchSXATests {
    @Test func crossedEverywhere() async throws {
        var cases: [(String, CompiledLP)] = []
        cases.append(("col[2,1] no rows", CompiledLP(a: SparseCSC(rows: 0, cols: 1), c: [1], xl: [2], xu: [1], rl: [], ru: [])))
        cases.append(("col[2,1] in row", dense(c: [1, 1], rows: [[1, 1]], rl: [0], ru: [10], xl: [0, 2], xu: [5, 1])))
        cases.append(("row[3,1]", dense(c: [1, 1], rows: [[1, 1]], rl: [3], ru: [1], xl: [0, 0], xu: [5, 5])))
        cases.append(("row[3,1] free cols", dense(c: [1, 1], rows: [[1, 1], [1, -1]], rl: [3, 0], ru: [1, 0], xl: [-inf, -inf], xu: [inf, inf])))
        cases.append(("INT col[2,1] in row", dense(c: [1, 1], rows: [[1, 1]], rl: [0], ru: [10], xl: [0, 2], xu: [5, 1], integer: [0, 1])))
        cases.append(("INT row[5,3]", dense(c: [1, 0], rows: [[1, 1]], rl: [5], ru: [3], xl: [0, 0], xu: [10, 10], integer: [0, 1])))
        cases.append(("INT row[3,1] 2 rows", dense(c: [1, 1], rows: [[1, 1], [1, -1]], rl: [3, -4], ru: [1, 4], xl: [0, 0], xu: [5, 5], integer: [0, 1])))
        for (name, lp) in cases {
            var strategies: [(String, any SolverStrategy)] = []
            strategies.append(("Simplex(.dual)", Simplex(.dual)))
            strategies.append(("Simplex(.primal)", Simplex(.primal)))
            strategies.append(("Simplex(.dual, presolve: false)", Simplex(.dual, presolve: false)))
            strategies.append(("Simplex(.primal, presolve: false)", Simplex(.primal, presolve: false)))
            strategies.append(("InteriorPoint()", InteriorPoint()))
            strategies.append(("InteriorPoint(presolve: false)", InteriorPoint(presolve: false)))
            strategies.append(("InteriorPoint(crossover: .none)", InteriorPoint(crossover: .none)))
            strategies.append(("InteriorPoint(crossover: .none, presolve: false)", InteriorPoint(crossover: .none, presolve: false)))
            strategies.append(("Automatic()", Automatic()))
            strategies.append(("BranchAndBound()", BranchAndBound()))
            strategies.append(("BranchAndBound(engine: Simplex(.dual))", BranchAndBound(engine: Simplex(.dual))))
            strategies.append(("BranchAndBound(engine: InteriorPoint())", BranchAndBound(engine: InteriorPoint())))
            if lp.hasIntegerColumns {
                strategies.append(("CPSAT()", CPSAT()))
                strategies.append(("CPSAT(lpPropagator: false)", CPSAT(lpPropagator: false)))
            }
            for (label, strategy) in strategies {
                var context = SolveContext()
                context.timeLimit = 20
                do {
                    let analysis = try await strategy.solve(lp, context: context)
                    let violation = analysis.primal.map { lp.maxViolation(at: $0) }
                    var ray = ""
                    if let simplex = analysis as? SimplexAnalysis { ray = " dualRay=\(String(describing: simplex.dualRay))" }
                    print("SXA1 | \(name) | \(label) | \(analysis.status) | x=\(String(describing: analysis.primal)) viol=\(String(describing: violation))\(ray) | warnings=\(analysis.warnings)")
                } catch {
                    print("SXA1 | \(name) | \(label) | THREW \(error)")
                }
            }
        }
    }

    @Test func readerPath() async throws {
        let text = "Minimize\n obj: x\nSubject To\n c1: 5 <= x + y <= 3\nEnd\n"
        do {
            let lp = try LPFormat.read(text)
            print("SXA2 | LP reader accepted: rl=\(lp.rl) ru=\(lp.ru) xl=\(lp.xl) xu=\(lp.xu)")
            for (label, strategy) in [("Simplex(.dual)", Simplex(.dual) as any SolverStrategy), ("Simplex(.primal)", Simplex(.primal)), ("InteriorPoint()", InteriorPoint()), ("Automatic()", Automatic())] {
                let analysis = try await strategy.solve(lp)
                print("SXA2 | \(label) | \(analysis.status) | x=\(String(describing: analysis.primal)) viol=\(String(describing: analysis.primal.map { lp.maxViolation(at: $0) })) | warnings=\(analysis.warnings)")
            }
        } catch {
            print("SXA2 | LP reader THREW \(error)")
        }
        let bounds = "Minimize\n obj: x\nSubject To\n c1: x + y >= 1\nBounds\n 5 <= x <= 3\nEnd\n"
        do {
            let lp = try LPFormat.read(bounds)
            print("SXA2 | LP reader accepted crossed column: xl=\(lp.xl) xu=\(lp.xu)")
        } catch {
            print("SXA2 | LP reader crossed column THREW \(error)")
        }
    }
}
