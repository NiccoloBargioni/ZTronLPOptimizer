// The switch of 2026-12-24 for an optimum whose point the checker of specification v0.2 §13.4
// refuses (the owner: "Make it a switch, keep optimal with warning as default"; §13.17 item
// 103): its types. What the strategies do with it is in the suites `BeyondTheCheckSwitch…` of
// their targets.

import Testing
@testable import ZTronLPCore

@Suite struct BeyondTheCheckSwitchTypeTests {
    static let own = SolveStatus.feasible(stoppedBy: .pointBeyondTheCheck)

    /// A context asks for the name that every answer had before the switch existed, unless it
    /// is told otherwise; the switch has the two ways and no third.
    @Test func theDefaultIsOptimalWithAWarning() {
        #expect(SolveContext().beyondTheCheck == .optimalWithWarning)
        #expect(BeyondTheCheck.allCases == [.optimalWithWarning, .statusOfItsOwn])
    }

    /// The status of its own comes with the point of the answer, is not called optimal, says
    /// why, and is no other status.
    @Test func theStatusOfItsOwnHasAPointAndIsNotOptimal() {
        let status = Self.own
        #expect(status.hasSolution && !status.isOptimal)
        #expect(status.stopReason == .pointBeyondTheCheck)
        #expect(status != .optimal && status != .feasible(stoppedBy: .searchExhausted))
        #expect(status != .noSolution(stoppedBy: .pointBeyondTheCheck))
        #expect("\(status)".contains("pointBeyondTheCheck"), "\(status)")
    }

    /// The name is given to `.optimal` alone, only where it was asked for and only where the
    /// point is beyond the check.
    @Test func onlyAnOptimumBeyondTheCheckIsRenamedAndOnlyWhereAsked() {
        #expect(SolveStatus.optimal.named(.statusOfItsOwn, isBeyondTheCheck: { true }) == Self.own)
        #expect(SolveStatus.optimal.named(.statusOfItsOwn, isBeyondTheCheck: { false }) == .optimal)
        #expect(SolveStatus.optimal.named(.optimalWithWarning, isBeyondTheCheck: { true }) == .optimal)
        let others: [SolveStatus] = [
            .infeasible, .unbounded, .infeasibleOrUnbounded, .feasible(stoppedBy: .timeLimit),
            .feasible(stoppedBy: .searchExhausted), .noSolution(stoppedBy: .nodeLimit), .numericalFailure("x"),
            Self.own,
        ]
        for status in others {
            for name in BeyondTheCheck.allCases {
                #expect(status.named(name, isBeyondTheCheck: { true }) == status, "\(status) \(name)")
            }
        }
    }

    /// Nothing is measured where the measure cannot change the answer: by the default, and for
    /// an answer that is not `.optimal`. A solve by the default does no work for the switch.
    @Test func theMeasureIsTakenOnlyWhereItDecides() {
        var measured = 0
        func measure() -> Bool {
            measured += 1
            return true
        }
        _ = SolveStatus.optimal.named(.optimalWithWarning, isBeyondTheCheck: measure)
        _ = SolveStatus.infeasible.named(.statusOfItsOwn, isBeyondTheCheck: measure)
        _ = SolveStatus.feasible(stoppedBy: .timeLimit).named(.statusOfItsOwn, isBeyondTheCheck: measure)
        _ = SolveStatus.numericalFailure("x").named(.statusOfItsOwn, isBeyondTheCheck: measure)
        #expect(measured == 0)
        _ = SolveStatus.optimal.named(.statusOfItsOwn, isBeyondTheCheck: measure)
        #expect(measured == 1)
    }

    /// What runs inside a solve is asked for the default, and nothing else of its context is
    /// changed. A context that is handed on as it is hands the name on with it: that is how a
    /// wrapper (`Conditioned`, `Automatic`) leaves the name to the strategy it wraps.
    @Test func whatRunsInsideASolveIsAskedForTheDefault() {
        var context = SolveContext()
        context.beyondTheCheck = .statusOfItsOwn
        context.timeLimit = 7
        context.threads = 3
        context.memoryBudgetBytes = 1 << 20
        context.metal = .off
        context.audit = [.cuts]
        context.referenceSolution = [1, 2]
        let (name, inside) = context.takingTheName()
        #expect(name == .statusOfItsOwn && inside.beyondTheCheck == .optimalWithWarning)
        #expect(inside.timeLimit == 7 && inside.threads == 3 && inside.memoryBudgetBytes == 1 << 20)
        #expect(inside.metal == .off && inside.audit == [.cuts] && inside.referenceSolution == [1, 2])
        #expect(context.nested().beyondTheCheck == .statusOfItsOwn)
        #expect(context.silenced().beyondTheCheck == .statusOfItsOwn)
        let plain = SolveContext().takingTheName()
        #expect(plain.name == .optimalWithWarning && plain.inside.beyondTheCheck == .optimalWithWarning)
    }
}
