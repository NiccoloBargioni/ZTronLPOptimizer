p='Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift'
s=open(p).read()
def rep(old,new):
    global s
    assert s.count(old)==1, old
    s=s.replace(old,new,1)

# Repair 2: the gate is made to look in proportion to the work done.
rep('''        let patience = budget / Self.stallDivisor
        while work < budget {
            if work - workAtBest > patience { return .stalled }
            do { try await gate.tick() } catch { return .stopped }
''','''        let patience = budget / Self.stallDivisor
        // What `work` was when the gate was last made to look; the start's work counts.
        var checkedAt = 0
        while work < budget {
            if work - workAtBest > patience { return .stalled }
            do {
                if work - checkedAt >= Self.checkInterval {
                    checkedAt = work
                    try await gate.check()
                } else {
                    try await gate.tick()
                }
            } catch { return .stopped }
''')
rep('''    /// - A stop: `gate.tick()` is called before every step, and a signal it throws ends the
    ///   run there. The signal is not thrown on and the state is that of the last step.
''','''    /// - A stop: the gate is asked before every step, and a signal it throws ends the run
    ///   there. `gate.tick()` asks it; the gate counts those calls and reads the clock only
    ///   every so many of them, more the cheaper the last ones were. So once `checkInterval`
    ///   work has been done since the gate was last made to look, or since the run's start
    ///   was built, `gate.check()` makes it look whatever its count: between two looks the
    ///   run does less than `checkInterval` work and one step more, however the costs of its
    ///   steps differ. A step is not cut short. The signal is not thrown on and the state is
    ///   that of the last step.
''')
rep('''    /// The part of its budget a run may spend without progress: the budget divided by this.
    static var stallDivisor: Int { BranchAndBoundConstants.feasibilityJumpStallDivisor }
''','''    /// The part of its budget a run may spend without progress: the budget divided by this.
    static var stallDivisor: Int { BranchAndBoundConstants.feasibilityJumpStallDivisor }
    /// The work after which a run makes its gate look at the clock and the stop flag.
    static var checkInterval: Int { BranchAndBoundConstants.feasibilityJumpCheckInterval }
''')
open(p,'w').write(s)

p='Sources/ZTronLPBranchAndBound/Constants.swift'
s=open(p).read()
old='''    static let feasibilityJumpMinimumImprovement = 1e-4
}'''
assert s.count(old)==1
s=s.replace(old,'''    static let feasibilityJumpMinimumImprovement = 1e-4

    /// `FeasibilityJump.checkInterval`: the work a run does at most, and one step more,
    /// between two looks of its gate at the clock and the stop flag (§3.2, liveness).
    /// Protects: the stop of a run whose steps differ in cost by orders of magnitude. The
    /// gate counts calls, not work: after a stretch of cheap steps it reads the clock only
    /// every 64th call, and 64 costly steps then pass before a deadline is seen. HiGHS
    /// spaces its own check by work in the same way (`CALLBACK_EFFORT`, `feasibilityjump.hh`,
    /// line 787), every 500,000. That number is not taken: 500,000 work is about 20 ms in an
    /// optimized build and about 2 s in an unoptimized one (a step of 250,515 work on a model
    /// of 200,257 nonzeros was measured at 10.4 ms and at about 1 s), above the 0.8 s the
    /// liveness tests give a stop there. 10,000 work is under half a millisecond optimized,
    /// within the gate's own aim of a look about every millisecond, and about 40 ms
    /// unoptimized. That it suits another machine is an inference.
    static let feasibilityJumpCheckInterval = 10_000
}''',1)
open(p,'w').write(s)
