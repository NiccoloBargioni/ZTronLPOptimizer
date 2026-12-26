// What the author of group CUT-23 (clique cuts) found (2026-12-22): one finding in code that
// is not the group's, and one in the group's own separator, measured after its last kit.
// Each test states what should hold and fails on the package as it stands: red on purpose,
// nothing repaired.

import Foundation
import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPBranchAndBound

@Suite struct CliqueCutFindingTests {
    /// The panel runner's manifest (`Scripts/miplib/Package.swift`) depends on the solver by
    /// path, `.package(path: "../..")`, and its target asks for the product of the package
    /// `"ZTronLPOptimizer"`. A dependency by path has the name of its folder, so the runner
    /// builds only in a checkout whose folder is named `ZTronLPOptimizer`. Measured in a
    /// copy of the package in a folder named `pkg`: `swift build` in `Scripts/miplib` ends
    /// with "unknown package 'ZTronLPOptimizer' in dependencies of target 'Runner'; valid
    /// packages are: 'pkg'", in debug and in release; the runner's tests then run whatever
    /// binary is left there, or are skipped. A symbolic link of that name to the folder does
    /// not help (the path is resolved first). With the dependency written
    /// `.package(name: "ZTronLPOptimizer", path: "../..")` the same sources build there.
    /// What should hold: the manifest gives the dependency its name itself, or does not name
    /// it by the folder.
    @Test func theRunnersManifestDoesNotDependOnTheNameOfTheCheckoutsFolder() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Scripts/miplib/Package.swift"), encoding: .utf8)
        #expect(text.contains(".package(name:") || !text.contains("package: \"ZTronLPOptimizer\""))
    }

    /// A set-packing model of `n` binaries and `3n` rows `Σ x ≤ 1` over two or three of them
    /// each, built sparse: a literal has about fifteen neighbours, whatever `n` is.
    static func packing(columns n: Int, seed: UInt64) -> CompiledLP {
        var rng = SeededGenerator(seed: seed)
        let m = 3 * n
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            var picked: [Int] = []
            let size = rng.integer(in: 2...3)
            while picked.count < size {
                let j = rng.integer(in: 0...(n - 1))
                if !picked.contains(j) { picked.append(j) }
            }
            for j in picked { entries.append((i, j, 1)) }
        }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: [Double](repeating: -1, count: n), sense: .maximize,
            xl: [Double](repeating: 0, count: n), xu: [Double](repeating: 1, count: n),
            rl: [Double](repeating: -.infinity, count: m), ru: [Double](repeating: 1, count: m),
            integerColumns: (0..<n).map { Int32($0) })
    }

    /// The group's own separator, `CliqueCuts.cliqueCuts` (row CUT-23.4, built to the row's
    /// letter): each literal above the floor is a seed, and each seed's clique is grown by a
    /// walk over all of those literals, so a round costs the square of their number, however
    /// few neighbours a literal has. Measured in a debug build on set-packing models of 500,
    /// 1,000 and 2,000 binaries at the point 0.4 (every literal above the floor): 0.30 s,
    /// 1.25 s and 4.8 s a call, for 59, 71 and 56 cuts; building the table took 6, 15 and
    /// 24 ms. No gate is looked at inside the call, so a stop waits for it. Only a neighbour
    /// of the seed can join its clique, so the same cliques come of a walk over the seed's
    /// neighbours alone, in the same order, which costs their number.
    ///
    /// What should hold: four times the literals cost about four times the time. Here they
    /// cost about sixteen times; the test allows eight.
    @Test func theCliqueSeparatorsCostGrowsWithItsLiteralsNotWithTheirSquare() {
        func seconds(_ n: Int) -> (time: Double, cuts: Int) {
            let lp = Self.packing(columns: n, seed: 1)
            var table = CliqueTable()
            table.addRows(of: lp)
            let x = [Double](repeating: 0.4, count: n)
            var cuts = 0
            let elapsed = ContinuousClock().measure {
                cuts = CliqueCuts.cliqueCuts(lp: lp, x: x, table: table, limit: 100).count
            }
            return (Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18, cuts)
        }
        let small = seconds(300)
        let large = seconds(1200)
        print("theCliqueSeparatorsCostGrowsWithItsLiteralsNotWithTheirSquare: 300 binaries \(small.time) s (\(small.cuts) cuts), 1200 binaries \(large.time) s (\(large.cuts) cuts), ratio \(large.time / small.time)")
        #expect(small.cuts > 0 && large.cuts > 0)
        #expect(large.time <= 8 * small.time, "300 binaries: \(small.time) s, 1200 binaries: \(large.time) s")
    }
}
