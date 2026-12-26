import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
import ZTronLPSimplex
@testable import ZTronLPBranchAndBound

/// Review of step TRE-01.2 (the global bounds of the tree).
private enum Step2 {
    static let inf = Double.infinity

    static func tree(columns: Int? = nil, lower: [Double]?, upper: [Double]?) -> SearchTree<Basis> {
        SearchTree<Basis>(
            columns: columns ?? lower?.count ?? 0, selection: .bestBound, deterministic: true, gap: Gap(),
            nodeLimit: nil, memoryBudget: .max, objectiveStep: 0, started: Deadline.now, lower: lower, upper: upper)
    }

    static func source(_ name: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(
            contentsOf: root.appendingPathComponent("Sources/ZTronLPBranchAndBound/\(name)"), encoding: .utf8)
    }

    /// Where an array keeps its elements: equal for two arrays that share their storage.
    static func storage(_ values: [Double]) -> UInt {
        values.withUnsafeBufferPointer { UInt(bitPattern: $0.baseAddress) }
    }
}

/// One failing test per finding of the review.
@Suite struct ReviewTRE01Step2FindingTests {
    /// Medium. The contract of `tightenGlobal(column:lower:upper:)` asks for bounds that hold
    /// for "every point of the search problem that is worth having". A bound valid only below
    /// a cutoff meets that wording, and written through this call it is recorded nowhere:
    /// `globalCutoff` stays +∞, whose own documentation says "+∞ while every write was valid
    /// for every point of the problem", and a node closed by it hands over +∞ where only the
    /// cutoff is proven (`aBoundThatHoldsBelowACutoffNeedsTheCallWithTheCutoff` below shows the
    /// two numbers, +∞ and 7). The call must ask for bounds that hold for every point, and
    /// send the others to `tightenGlobal(_:below:)`. No caller does it wrong today.
    @Test func theOneColumnCallAsksForBoundsThatHoldForEveryPoint() throws {
        let text = try Step2.source("SearchTree.swift")
            .replacingOccurrences(of: "///", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let stands = text.contains("every point of the search problem that is worth having lies inside it")
        #expect(!stands, "the contract still admits a bound that holds only below a cutoff")
    }
}

/// What the review checked and found sound, where the group's tests do not pin it.
@Suite struct ReviewTRE01Step2ConfirmationTests {
    /// "Tighter by any amount": one unit in the last place counts, on either side, and is
    /// stored as given, not rounded; zeros of either sign are the same bound.
    @Test func aBoundTighterByOneUlpIsAChangeAndIsStoredAsGiven() async {
        let tree = Step2.tree(lower: [1, 0], upper: [2, 0])
        #expect(await tree.tightenGlobal(column: 0, lower: 1.0.nextUp, upper: 2))
        #expect(await tree.tightenGlobal(column: 0, lower: 1, upper: 2.0.nextDown))
        #expect(await tree.globalVersion == 2)
        #expect(await tree.globalLower[0] == 1.0.nextUp)
        #expect(await tree.globalUpper[0] == 2.0.nextDown)
        #expect(await tree.tightenGlobal(column: 0, lower: 1.25, upper: 1.75))
        #expect(await tree.globalLower[0] == 1.25)
        #expect(await tree.globalUpper[0] == 1.75)
        #expect(await tree.tightenGlobal(column: 1, lower: -0.0, upper: -0.0) == false)
        #expect(await tree.globalVersion == 3)
    }

    /// `nil` for a version above the tree's, as the documentation says, not only for the
    /// current one.
    @Test func aVersionAboveTheTreesGetsNoSnapshot() async {
        let tree = Step2.tree(lower: [0], upper: [10])
        #expect(await tree.globalBounds(ifNewerThan: 1) == nil)
        await tree.tightenGlobal(column: 0, lower: 1, upper: 10)
        #expect(await tree.globalBounds(ifNewerThan: .max) == nil)
        #expect(await tree.globalBounds(ifNewerThan: .min)?.version == 1)
    }

    /// Bounds are taken only as a pair of the right length: with either array missing, short
    /// or long, both sides start without bounds.
    @Test func boundsOfAnotherLengthOnEitherSideAreNotTaken() async {
        let pairs: [([Double]?, [Double]?)] = [
            ([0, 0], [1]), ([0], [1, 1]), ([0, 0], [1, 1, 1]), ([0, 0], nil), (nil, [1, 1]),
        ]
        for (lower, upper) in pairs {
            let tree = Step2.tree(columns: 2, lower: lower, upper: upper)
            #expect(await tree.globalLower == [-Step2.inf, -Step2.inf])
            #expect(await tree.globalUpper == [Step2.inf, Step2.inf])
        }
    }

    /// A lower bound that passes the upper one is written like an upper one that passes the
    /// lower, and so is a lower bound of +∞, which leaves the column no value. A worker that
    /// reads either closes its node.
    @Test func aLowerBoundPastTheUpperOneIsWrittenAndClosesTheNode() async throws {
        // x binary, y ≥ x continuous, y in [0, top].
        for (top, lower) in [(10.0, 11.0), (Step2.inf, Step2.inf)] {
            let lp = NodePropagationTests.problem(
                c: [-1, 1], xl: [0, 0], xu: [1, top], integers: [0], rows: [([(0, -1), (1, 1)], 0, Step2.inf)])
            let rig = try await NodePropagationTests.rig(lp)
            var scratch = WorkerScratch()
            #expect(await rig.search.propagationCloses([], scratch: &scratch) == false)
            #expect(await rig.tree.tightenGlobal(column: 1, lower: lower, upper: Step2.inf))
            #expect(await rig.tree.globalLower == [0, lower])
            #expect(await rig.tree.globalUpper == [1, top])
            #expect(await rig.search.propagationCloses([], scratch: &scratch))
        }
    }

    /// What a bound valid only below a cutoff costs when it is written by the wrong call: the
    /// node it closes hands over +∞ through the one-column call and the cutoff through
    /// `tightenGlobal(_:below:)`. The bounds in the tree are the same.
    @Test func aBoundThatHoldsBelowACutoffNeedsTheCallWithTheCutoff() async throws {
        var handedOver: [Double] = []
        for withCutoff in [false, true] {
            let rig = try await NodePropagationTests.rig(NodePropagationTests.implication())
            if withCutoff {
                await rig.tree.tightenGlobal([BoundChange(column: 1, lower: 0, upper: 0)], below: 7)
            } else {
                await rig.tree.tightenGlobal(column: 1, lower: 0, upper: 0)
            }
            #expect(await rig.tree.globalUpper == [1, 0])
            var worker = rig.search.engine.makeWorker(lp: rig.lp, context: SolveContext())
            var gate = WorkGate(deadline: .none)
            var scratch = WorkerScratch()
            let expansion = try await rig.search.process(
                NodePropagationTests.node(NodePropagationTests.up), worker: &worker, gate: &gate, scratch: &scratch)
            #expect(expansion.closedByPropagation)
            handedOver.append(expansion.pruned)
        }
        #expect(handedOver == [Step2.inf, 7])
    }

    /// Eight tasks tighten and eight read at once. Every write moves both sides of one column
    /// together (lower k, upper −k), so a snapshot with sides of two versions would show it;
    /// the version counts the writes; a reader's snapshots only get newer and tighter.
    @Test func aSnapshotIsNeverHalfWritten() async {
        let columns = 8, steps = 200
        let tree = Step2.tree(
            lower: [Double](repeating: -1_000, count: columns), upper: [Double](repeating: 1_000, count: columns))
        let sound = await withTaskGroup(of: Bool.self) { group in
            for column in 0..<columns {
                group.addTask {
                    for k in 1...steps {
                        let bound = Double(1_000 - k)
                        await tree.tightenGlobal(column: column, lower: -bound, upper: bound)
                    }
                    return true
                }
                group.addTask {
                    var held = GlobalBounds(lower: [], upper: [], version: -1)
                    for _ in 0..<steps {
                        guard let new = await tree.globalBounds(ifNewerThan: held.version) else { continue }
                        let moved = new.upper.reduce(0) { $0 + (1_000 - $1) }
                        guard new.version > held.version, new.lower == new.upper.map({ -$0 }),
                            moved == Double(new.version), zip(new.upper, held.upper).allSatisfy({ $0 <= $1 })
                        else { return false }
                        held = new
                    }
                    return true
                }
            }
            return await group.reduce(true) { $0 && $1 }
        }
        #expect(sound)
        #expect(await tree.globalVersion == columns * steps)
    }

    /// The memory of a search without the option: the tree keeps the arrays it is given and
    /// copies neither. A snapshot shares them too; a tightening copies the side it writes.
    @Test func theTreeAndItsSnapshotsShareTheProblemsArrays() async throws {
        let lower = [Double](repeating: 0, count: 1_000), upper = [Double](repeating: 1, count: 1_000)
        let tree = Step2.tree(lower: lower, upper: upper)
        let first = try #require(await tree.globalBounds(ifNewerThan: -1))
        #expect(Step2.storage(first.lower) == Step2.storage(lower))
        #expect(Step2.storage(first.upper) == Step2.storage(upper))
        await tree.tightenGlobal(column: 3, lower: 0, upper: 0)
        let second = try #require(await tree.globalBounds(ifNewerThan: 0))
        #expect(Step2.storage(second.lower) == Step2.storage(lower))
        #expect(Step2.storage(second.upper) != Step2.storage(upper))
        #expect(first.upper[3] == 1 && second.upper[3] == 0 && upper[3] == 1)
    }

    /// The search hands its tree the bounds of the problem it searches. Read in the source: no
    /// seam shows the tree of a whole search, and a tree without them answers the same today
    /// (every worker intersects with the problem's bounds); rows such as TRE-04.1 read them.
    @Test func theSearchGivesItsTreeTheProblemsBounds() throws {
        #expect(try Step2.source("BranchAndBound.swift").contains("lower: lp.xl, upper: lp.xu)"))
    }
}
