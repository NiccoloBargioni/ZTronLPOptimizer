// Which worker `CPSATAnalysis.winningWorker` names (finding A5-04): a worker that completed
// the proof, otherwise the worker whose solution is the one returned.

import Testing
import ZTronLPCore
import ZTronLPTestSupport
@testable import ZTronLPCPSAT

@Suite struct WinningWorkerTests {
    private func report(_ index: Int, _ outcome: WorkerOutcome) -> WorkerReport {
        WorkerReport(
            index: index, outcome: outcome, conflicts: 0, decisions: 0, propagations: 0, restarts: 0,
            learnedClauses: 0, reductions: 0, renumberings: 0, recorded: [])
    }

    @Test func theRuleNamesTheWorkerWhoseSolutionIsReturned() {
        // The finding: workers 0 and 2 both found a solution; the store kept worker 2's.
        let race = [report(0, .satisfied), report(1, .stopped(.cancelled)), report(2, .satisfied)]
        #expect(CPSAT.winningWorker(reports: race, incumbentWorker: 2) == 2)
        // A proof wins over the incumbent's finder; of two provers, the lower index.
        let proof = [report(0, .stopped(.cancelled)), report(1, .exhausted), report(3, .exhausted)]
        #expect(CPSAT.winningWorker(reports: proof, incumbentWorker: 0) == 1)
        #expect(CPSAT.winningWorker(reports: proof, incumbentWorker: nil) == 1)
        // The gap or a limit ended the search: the worker of the reported incumbent, if any.
        let stopped = [report(0, .stopped(.timeLimit)), report(1, .stopped(.timeLimit))]
        #expect(CPSAT.winningWorker(reports: stopped, incumbentWorker: 1) == 1)
        #expect(CPSAT.winningWorker(reports: stopped, incumbentWorker: nil) == nil)
        #expect(CPSAT.winningWorker(reports: [], incumbentWorker: nil) == nil)
        // The control: one worker.
        #expect(CPSAT.winningWorker(reports: [report(0, .satisfied)], incumbentWorker: 0) == 0)
    }

    /// The field and the `.newIncumbent` event of a solved feasibility model name one worker.
    @Test func theEventSourceAndTheFieldAgree() async throws {
        // Thirty binaries, at least one of them 1, no objective.
        let n = 30
        let lp = CompiledLP(
            a: SparseCSC.fromTriplets(rows: 1, cols: n, (0..<n).map { (row: 0, col: $0, value: 1.0) }),
            c: [Double](repeating: 0, count: n), xl: [Double](repeating: 0, count: n),
            xu: [Double](repeating: 1, count: n), rl: [1], ru: [.infinity], integerColumns: (0..<n).map { Int32($0) })
        for run in 0..<10 {
            let recorder = EventRecorder()
            var context = SolveContext()
            context.progress = recorder.callback
            let analysis = try await CPSAT(workers: 4).solve(lp, context: context)
            let events = await recorder.finish()
            let sources = events.compactMap { event -> String? in
                if case .newIncumbent(_, _, let source) = event { return source }
                return nil
            }
            #expect(analysis.status == .optimal, "run \(run)")
            #expect(sources.count == 1, "run \(run): \(sources)")
            #expect(analysis.winningWorker.map { "cpsat[\($0)]" } == sources.first, "run \(run)")
        }
    }
}
