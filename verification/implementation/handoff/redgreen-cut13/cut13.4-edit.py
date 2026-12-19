"""Step CUT-13.4 on CutLoop.swift and the two older test files. usage: edit.py <pkg> check|stub|final|tests"""
import pathlib, sys
pkg, mode = pathlib.Path(sys.argv[1]), sys.argv[2]
SRC = pkg / "Sources/ZTronLPBranchAndBound/Cuts/CutLoop.swift"
ROUNDS = pkg / "Tests/ZTronLPBranchAndBoundTests/CutTests+Rounds.swift"

signature = ("""        context: SolveContext, iterationLimit: Int? = nil,
        separator: (@Sendable (CutLoopResult) -> Separation)? = nil, gate: inout WorkGate
    ) async throws -> CutLoopResult {""",
"""        context: SolveContext, iterationLimit: Int? = nil,
        separator: (@Sendable (CutLoopResult) -> Separation)? = nil, keepingSlackCuts: Bool = false,
        gate: inout WorkGate
    ) async throws -> CutLoopResult {""")

ending = ("""            result.summary.rootBoundAfter = lp.reportedObjective(result.bound)
        }
        result.summary.seconds""",
"""            result.summary.rootBoundAfter = lp.reportedObjective(result.bound)
        }
        if !keepingSlackCuts { result = droppingSlackCuts(result, original: lp) }
        result.summary.kept = result.cuts.count
        result.summary.seconds""")

docs = [
("""/// What `CutLoop.runCutLoop` hands back (§6.3): the LP with the cuts of the rounds that
/// finished, and that LP's solution. `lp`, `x`, `basis` and `cuts` always belong together.""",
"""/// What `CutLoop.runCutLoop` hands back (§6.3): the LP with the cuts of the rounds that
/// finished, without those that are slack at the end (§6.4), and that LP's solution. `lp`,
/// `x`, `basis` and `cuts` always belong together."""),
("""    /// A lower bound on the optimum of `lp`, in its minimization form, and so on the integer
    /// optimum: the largest of the bound handed in and those of the rounds. It is as good as
    /// they are: `CutLoop.bound` says what the bound of a round stands on.
    var bound: Double""",
"""    /// A lower bound on the optimum of the LP with every cut of the rounds, in its minimization
    /// form, and so on the integer optimum: the largest of the bound handed in and those of the
    /// rounds. It is as good as they are: `CutLoop.bound` says what the bound of a round stands
    /// on. Of `lp`, which has lost the slack cuts, it is a lower bound in exact arithmetic
    /// (`D5b` of `verification/lean/DroppedCuts.lean`); `CutLoop.droppingSlackCuts` says what
    /// that leaves out.
    var bound: Double"""),
("""    /// **What comes back.** The last round that finished. A re-solve that uses up its budget,
    /// or that the simplex gives up on, leaves the LP, the point, the basis, the bound and the
    /// cuts of the round before: the cuts that made that LP are not in the result. A round
    /// that ends infeasible did finish: it is counted, its cuts are in `lp`, and `infeasible`
    /// says so.""",
"""    /// **What comes back.** The last round that finished, without its slack cuts. A re-solve
    /// that uses up its budget, or that the simplex gives up on, leaves the LP, the point, the
    /// basis, the bound and the cuts of the round before: the cuts that made that LP are not in
    /// the result. A round that ends infeasible did finish: it is counted, its cuts are in
    /// `lp`, and `infeasible` says so.
    ///
    /// **The slack cuts are dropped once, after the last round** (§6.4, `droppingSlackCuts`):
    /// a cut whose logical is basic in the basis the loop ends on is taken out of `lp`, `cuts`
    /// and `basis`, whichever round it came from and however the loop ended, a stop included.
    /// During the rounds every cut stays a row. An infeasible result keeps them all."""),
("""    /// and `applied` count the rounds that finished, so that `applied` is the number of rows
    /// added to `lp`; `lpIterations` has every re-solve that returned, also one that was thrown
    /// away (a stopped run takes its count with it).""",
"""    /// and `applied` count the rounds that finished, so that `applied` is the number of rows
    /// added over the rounds; `kept` is the number of them that `lp` still has, `cuts.count`;
    /// `lpIterations` has every re-solve that returned, also one that was thrown away (a
    /// stopped run takes its count with it)."""),
("""    ///   - separator: in the place of `separate`, for a test that needs certain cuts. It is given
    ///     the result so far; its cuts must hold at every integer point of `lp`.""",
"""    ///   - separator: in the place of `separate`, for a test that needs certain cuts. It is given
    ///     the result so far, with every cut of the rounds before; its cuts must hold at every
    ///     integer point of `lp`.
    ///   - keepingSlackCuts: `true` hands back every cut of the rounds, for a test that reads
    ///     them; `kept` is then `applied`."""),
]

helper = ("""            tolerances: .default, context: SolveContext(), iterationLimit: iterationLimit, separator: separator,
            gate: &gate)
    }""",
"""            tolerances: .default, context: SolveContext(), iterationLimit: iterationLimit, separator: separator,
            keepingSlackCuts: keepingSlackCuts, gate: &gate)
    }""")
helperSignature = ("""    /// The loop on a solved relaxation, from its objective, without a deadline.
    func roundsRun(
        _ solved: SolvedLP, _ options: Cuts = .default
        , iterationLimit: Int? = nil
        , separator: (@Sendable (CutLoopResult) -> CutLoop.Separation)? = nil
    ) async throws -> CutLoopResult {""",
"""    /// The loop on a solved relaxation, from its objective, without a deadline. It hands back
    /// every cut of its rounds (CUT-13.4): the tests of the rounds read them all. The loop as
    /// the search calls it, which ends by dropping the slack ones, is `droppingRun`.
    func roundsRun(
        _ solved: SolvedLP, _ options: Cuts = .default
        , iterationLimit: Int? = nil
        , separator: (@Sendable (CutLoopResult) -> CutLoop.Separation)? = nil
        , keepingSlackCuts: Bool = true
    ) async throws -> CutLoopResult {""")
stopped = ("""                    tolerances: .default)
            }, gate: &gate)
        let two = try await roundsRun(solved, Cuts(maxRounds: 2))
        #expect(stopped.summary.rounds == 2 && stopped.x == two.x && stopped.basis == two.basis)""",
"""                    tolerances: .default)
            }, keepingSlackCuts: true, gate: &gate)
        let two = try await roundsRun(solved, Cuts(maxRounds: 2))
        #expect(stopped.summary.rounds == 2 && stopped.x == two.x && stopped.basis == two.basis)""")

def apply(path, pairs, write):
    text = path.read_text()
    for old, new in pairs:
        count = text.count(old)
        if count != 1:
            sys.exit(f"{path.name}: {count} matches for: {old[:60]!r}")
        text = text.replace(old, new)
    if write:
        path.write_text(text)

if mode == "check":
    apply(SRC, [signature, ending] + docs, False)
    apply(ROUNDS, [helper, helperSignature, stopped], False)
    print("every replacement matches once")
elif mode == "stub":      # the parameter is there and nothing is dropped or counted
    apply(SRC, [signature], True)
elif mode == "final":
    apply(SRC, [signature, ending] + docs, True)
elif mode == "final-after-stub":
    apply(SRC, [ending] + docs, True)
elif mode == "tests":
    apply(ROUNDS, [helper, helperSignature, stopped], True)
else:
    sys.exit("mode?")
