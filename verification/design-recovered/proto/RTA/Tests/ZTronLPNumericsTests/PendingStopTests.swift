// Rule L1 for code that cannot suspend: `WorkGate.pendingStop` answers, without yielding,
// what `check()` would throw.

import Testing
import ZTronLPCore
import ZTronLPNumerics

@Suite("WorkGate.pendingStop")
struct PendingStopTests {
    @Test func nothingIsPendingOnAFreeGate() {
        let gate = WorkGate(deadline: .none)
        #expect(gate.pendingStop == nil)
        #expect(WorkGate(deadline: .after(seconds: 3_600)).pendingStop == nil)
        // Asking is not a check: the counters of the gate do not move.
        #expect(gate.checks == 0 && gate.yields == 0)
    }

    @Test func aPassedDeadlineIsPending() {
        #expect(WorkGate(deadline: .after(seconds: 0)).pendingStop == .deadline)
        #expect(WorkGate(deadline: Deadline(uptimeNanoseconds: 1)).pendingStop == .deadline)
    }

    @Test func aRaisedFlagIsPendingAsACancellation() {
        let flag = StopFlag()
        var gate = WorkGate(deadline: .none)
        gate.stopFlag = flag
        #expect(gate.pendingStop == nil)
        flag.set()
        #expect(gate.pendingStop == .cancelled)
        // A copy of the gate asks the same flag: this is how synchronous code is handed one.
        let copy = gate
        #expect(copy.pendingStop == .cancelled)
        // Cancellation comes first, as in `check()`.
        var both = WorkGate(deadline: .after(seconds: 0))
        both.stopFlag = flag
        #expect(both.pendingStop == .cancelled)
    }

    @Test func theCancellationOfTheCurrentTaskIsPending() async {
        let task = Task { () -> (StopSignal?, StopSignal?) in
            let gate = WorkGate(deadline: .none)
            let before = gate.pendingStop
            withUnsafeCurrentTask { $0?.cancel() }
            return (before, gate.pendingStop)
        }
        let (before, after) = await task.value
        #expect(before == nil)
        #expect(after == .cancelled)
    }

    @Test func itAgreesWithWhatCheckThrows() async {
        let flag = StopFlag()
        flag.set()
        var gates = [WorkGate(deadline: .none), WorkGate(deadline: .after(seconds: 0)), WorkGate(deadline: .none)]
        gates[2].stopFlag = flag
        for index in gates.indices {
            let pending = gates[index].pendingStop
            var thrown: StopSignal? = nil
            do throws(StopSignal) {
                try await gates[index].check()
            } catch {
                thrown = error
            }
            #expect(pending == thrown)
        }
    }
}
