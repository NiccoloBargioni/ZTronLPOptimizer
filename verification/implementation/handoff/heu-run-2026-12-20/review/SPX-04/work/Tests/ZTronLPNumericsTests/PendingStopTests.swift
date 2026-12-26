// `WorkGate.pendingStop`: what `check()` would throw, asked without suspending (RT-01).

import Testing
import ZTronLPCore
import ZTronLPNumerics

@Suite struct PendingStopTests {
    @Test func itSaysWhatCheckWouldThrow() {
        let free = WorkGate(deadline: .after(seconds: 3_600))
        #expect(free.pendingStop == nil)
        #expect(free.checks == 0 && free.yields == 0)          // asking is not a check
        #expect(WorkGate(deadline: Deadline(uptimeNanoseconds: 1)).pendingStop == .deadline)
        let flag = StopFlag()
        var flagged = WorkGate(deadline: Deadline(uptimeNanoseconds: 1))
        flagged.stopFlag = flag
        #expect(flagged.pendingStop == .deadline)
        flag.set()
        #expect(flagged.pendingStop == .cancelled)             // the flag comes first, as in check()
        let copy = flagged
        #expect(copy.pendingStop == .cancelled)                // a copy asks the same flag
    }
}
