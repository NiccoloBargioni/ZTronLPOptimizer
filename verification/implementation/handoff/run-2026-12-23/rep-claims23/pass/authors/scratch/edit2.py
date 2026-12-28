S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex+ProvedAnswers.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:90]); t=t.replace(old,new)
rep('let moved = SimplexEngine.withMovedSides(','let moved = withMovedSides(')
rep('''    /// "the run without scaling ended …": what the two warnings of `unlessAProofContradicts` say of `ended`.
    private static func doubted(_ ended: SimplexOutcome) -> String {
        ended.status == .infeasible
            ? "the run without scaling called the problem infeasible by a certificate that leaves room for a point"
            : "the run without scaling ended at an optimum that its own duals do not prove"
    }
''','''    /// What the two warnings of `unlessAProofContradicts` say of `ended`.
    private static func doubted(_ ended: SimplexOutcome) -> String {
        ended.status == .infeasible
            ? "the run without scaling called the problem infeasible by a certificate that leaves room for a point"
            : "the answer after the run without scaling is an optimum that its own duals do not prove"
    }
''')
rep('''        guard lp.scaling == nil, isOpenToDoubt(ended, on: lp) else { return ended }
        var ended = ended
        let proved''','''        guard lp.scaling == nil, gate.pendingStop == nil, isOpenToDoubt(ended, on: lp) else { return ended }
        var ended = ended
        let proved''')
rep('''    /// that were made, and a warning that says so. An "unbounded" is not asked: none of the 46,560 solves of the
    /// two samples below ends in a wrong one. A problem that arrived with scale factors is left alone.
''','''    /// that were made, and a warning that says so. An "unbounded" is not asked: none of the 46,560 solves of the
    /// two samples below ends in a wrong one. A problem that arrived with scale factors is left alone, and so is the
    /// answer of a solve that is told to stop.
''')
open(p,'w').write(t)
p=S+'Simplex.swift'; t=open(p).read()
rep('''        // specification v0.2 §4.2 chooses between the two (`secondRun`). Where it leaves no answer,
        // further runs on the scaled problem are asked for one that is proved (`provedAnswer`).
        if scaling''','''        // specification v0.2 §4.2 chooses between the two (`secondRun`). Where it leaves no answer,
        // or an optimum that its own duals do not prove, further runs on the scaled problem are asked for
        // one that is proved (`provedAnswer`, `unlessAProofContradicts`).
        var scaledRun: SimplexOutcome? = nil
        if scaling''')
rep('''            await sink.warn(text)
            outcome = try await secondRunOrProvedAnswer(''','''            await sink.warn(text)
            scaledRun = outcome
            outcome = try await secondRunOrProvedAnswer(''')
rep('''        // ends without an answer, at the deadline as a rule, takes no claim away that passes the
        // engine's checks: that claim is the answer then, and a warning says so.
''','''        // ends without an answer, at the deadline as a rule, takes no claim away that passes the
        // engine's checks: that claim is the answer then, and a warning says so. An "infeasible" of the run
        // without scaling, after a scaled run that had ended optimal, is asked for its proof before that: an
        // optimum of the reduced problem that contradicts it is the answer in its place
        // (`unlessAProofContradicts`).
''')
rep('''                guard certificate == .passes, case .noSolution = second.status else { return second }
                let note = Self.mappedClaimStandsWarning(secondSolveEnded: second.status)
                await sink.warn(note)
                mapped.analysis = Self.standing(
                    mapped.analysis, after: second, warning: note, seconds: secondsSince(started))
            }
            claim = mapped
        }
''','''                guard certificate == .passes, case .noSolution = second.status else { return second }
                if let scaledRun, case .infeasible = outcome.status {
                    let claimed = outcome
                    outcome = try await unlessAProofContradicts(
                        claimed, first: scaledRun, on: reduced, context: context, sink: sink, gate: &gate)
                    mapped.analysis = Self.asked(mapped.analysis, claimed, further: outcome)
                }
                if case .optimal = outcome.status {
                    warnings = second.warnings
                    outcome.iterations += second.iterations
                    outcome.phase1Iterations += second.phase1Iterations
                    outcome.refactorizations += second.refactorizations
                    for event in second.defenses { outcome.defenses.record(event.kind, event.detail) }
                } else {
                    let note = Self.mappedClaimStandsWarning(secondSolveEnded: second.status)
                    await sink.warn(note)
                    mapped.analysis = Self.standing(
                        mapped.analysis, after: second, warning: note, seconds: secondsSince(started))
                }
            }
            if case .optimal = outcome.status {} else { claim = mapped }
        }
''')
open(p,'w').write(t)
