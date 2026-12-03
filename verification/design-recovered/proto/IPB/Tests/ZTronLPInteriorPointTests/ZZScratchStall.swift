import Testing
import Foundation
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPInteriorPoint
import ZTronLPSimplex
import ZTronLPTestSupport

/// Block-diagonal LP: a Hilbert equality block (makes the IPM stall) plus a degenerate
/// assignment block with tied costs (makes the crossover from the last iterate take pivots).
func scratchStallPlusAssignment(hilbert order: Int, assignment size: Int) -> (CompiledLP, Double) {
    var entries: [(row: Int, col: Int, value: Double)] = []
    var c: [Double] = []
    var rl: [Double] = []
    var ru: [Double] = []
    var objective = 0.0
    for i in 0..<order {
        var b = 0.0
        for j in 0..<order {
            let v = 1 / Double(i + j + 1)
            entries.append((i, j, v))
            b += v
        }
        rl.append(b); ru.append(b)
        objective += b
    }
    for j in 0..<order {
        var cj = 0.0
        for i in 0..<order { cj += 1 / Double(i + j + 1) }
        c.append(cj)
    }
    let base = order
    for i in 0..<size {
        for j in 0..<size {
            let col = order + i * size + j
            c.append(Double((i * 7 + j * 3) % 4))
            entries.append((base + i, col, 1))
            entries.append((base + size + j, col, 1))
        }
    }
    for _ in 0..<(2 * size) { rl.append(1); ru.append(1) }
    let n = c.count
    let lp = CompiledLP(
        a: SparseCSC.fromTriplets(rows: order + 2 * size, cols: n, entries), c: c,
        xl: [Double](repeating: 0, count: n), xu: [Double](repeating: .infinity, count: n), rl: rl, ru: ru)
    return (lp, objective)
}

@Suite struct ZZScratchStall {
    @Test func trace() async throws {
        for (order, size) in [(8, 30), (8, 20), (8, 12), (6, 30), (8, 40)] {
            let (lp, _) = scratchStallPlusAssignment(hilbert: order, assignment: size)
            let reference = try await Simplex(.dual).solve(lp)
            let recorder = EventRecorder()
            let a = try await InteriorPoint().solve(lp, context: recorder.context)
            let events = await recorder.finish()
            var lines: [String] = []
            for e in events {
                switch e {
                case .warning(let t): lines.append("W(\(t.prefix(40)))")
                case .simplexIteration(let it, let obj, let inf, let phase): lines.append("S(\(it),p\(phase),obj=\(String(format: "%.4f", obj)),inf=\(String(format: "%.2e", inf)))")
                case .ipmIteration(let it, _, _, _): if it % 5 == 0 { lines.append("I\(it)") }
                default: break
                }
            }
            print("PROBE stall order=\(order) size=\(size) m=\(lp.m) n=\(lp.n) ref=\(reference.objectiveValue ?? .nan) -> \(a.status) obj=\(a.objectiveValue ?? .nan) ipmIt=\(a.iterations) xo=\(a.crossover.map { "\($0.status)/\($0.iterations)/p1=\($0.phase1Iterations)" } ?? "nil") seconds=\(a.seconds)")
            print("PROBE stall events: \(lines.joined(separator: " "))")
        }
    }

    @Test func cancelInPhase2() async throws {
        for (order, size) in [(8, 30), (8, 20), (8, 12), (8, 40)] {
            let (lp, _) = scratchStallPlusAssignment(hilbert: order, assignment: size)
            let reference = try await Simplex(.dual).solve(lp)
            for run in 0..<3 {
                var context = SolveContext()
                context.progress = { event in
                    if case .simplexIteration(_, _, _, let phase) = event, phase == 2 {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
                let a = try await Task { try await InteriorPoint().solve(lp, context: context) }.value
                var extra = ""
                if let x = a.primal { extra = " viol=\(lp.maxViolation(at: x))" }
                print("PROBE cancel order=\(order) size=\(size) run=\(run) ref=\(reference.objectiveValue ?? .nan) -> \(a.status) obj=\(a.objectiveValue.map { "\($0)" } ?? "nil") bound=\(a.bound.map { "\($0)" } ?? "nil") xo=\(a.crossover.map { "\($0.status)/\($0.iterations)/p1=\($0.phase1Iterations)" } ?? "nil")\(extra) warnings=\(a.warnings.map { String($0.prefix(50)) }) basis=\(a.finalBasis != nil)")
            }
        }
    }
}
