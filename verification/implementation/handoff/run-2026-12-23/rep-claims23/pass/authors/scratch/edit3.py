S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:90]); t=t.replace(old,new)
rep('''            var mapped = Self.postsolvedWithRoundingFloorWarning(
                outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
                infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                rayTolerance: tolerances.dualFeasibility)
            let certificate''','''            func record() -> (analysis: SimplexAnalysis, roundingFloorWarning: String?) {
                Self.postsolvedWithRoundingFloorWarning(
                    outcome, presolve: pre, original: original, seconds: secondsSince(started), warnings: warnings,
                    infeasiblePointViolation: infeasiblePointViolation, relativeRule: tolerances,
                    rayTolerance: tolerances.dualFeasibility)
            }
            var mapped = record()
            let certificate''')
old=t[t.index("                if let scaledRun, case .infeasible = outcome.status {\n"):t.index("            if case .optimal = outcome.status {} else { claim = mapped }\n")]
rep(old,'''                if let scaledRun, case .infeasible = outcome.status {
                    outcome = try await unlessAProofContradicts(
                        outcome, first: scaledRun, on: reduced, context: context, sink: sink, gate: &gate)
                    mapped = record()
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
''')
open(p,'w').write(t)
