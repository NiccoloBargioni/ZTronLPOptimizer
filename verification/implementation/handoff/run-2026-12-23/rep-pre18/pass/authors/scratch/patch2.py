P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def sub(path, old, new, count=1):
    s=open(P+path).read()
    assert s.count(old)==count, (path, s.count(old), old[:80])
    s=s.replace(old,new)
    open(P+path,'w').write(s)
F='ZTronLPSimplex/Simplex.swift'
sub(F,'''            let certificate = mappedCertificate(of: mapped.analysis, by: outcome, presolve: pre, on: original)
''','''            let certificate = mappedCertificate(of: &mapped.analysis, by: outcome, presolve: pre, on: original)
''')
sub(F,'''    /// What `claim` is worth on `original`, the problem as given: the record that `postsolved` makes of `run`,
    /// the engine's run on the reduced problem of `pre`, with the ray mapped back.
    ///
''','''    /// What `claim` is worth on `original`, the problem as given: the record that `postsolved` makes of `run`,
    /// the engine's run on the reduced problem of `pre`, with the ray mapped back. Where presolve recorded a
    /// column that improves forever, an "unbounded" comes with that column's ray; where the ray of the run is the
    /// one that proves it, `claim` has that one afterwards.
    ///
''')
sub(F,'''    package func mappedCertificate(
        of claim: SimplexAnalysis, by run: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP
    ) -> MappedCertificate {
''','''    package func mappedCertificate(
        of claim: inout SimplexAnalysis, by run: SimplexOutcome, presolve pre: Presolve, on original: CompiledLP
    ) -> MappedCertificate {
''')
sub(F,'''            else { return .fails }
            return isMeasured && fallsBeyondTheTolerances(along: ray, on: original)
                && (original.wholeRay(near: ray) != nil
                    || hasRayWithNoTolerance(beside: ray, from: claim.basis, on: original))
                ? .proves : .passes
        default:
            return .fails
        }
    }
''','''            else { return .fails }
            guard isMeasured else { return .passes }
            func proves(_ ray: [Double]) -> Bool {
                fallsBeyondTheTolerances(along: ray, on: original)
                    && (original.wholeRay(near: ray) != nil
                        || hasRayWithNoTolerance(beside: ray, from: claim.basis, on: original))
            }
            if proves(ray) { return .proves }
            guard pre.unboundedColumn != nil, let own = run.primalRay.map({ pre.expandPrimalRay($0) }),
                original.rayCheck(own, tolerance: tolerances.dualFeasibility) == nil, proves(own)
            else { return .passes }
            claim = SimplexAnalysis(
                base: claim.base, method: claim.method, basis: claim.basis, iterations: claim.iterations,
                phase1Iterations: claim.phase1Iterations, refactorizations: claim.refactorizations,
                degeneracy: claim.degeneracy, primalRay: own, dualRay: nil)
            return .proves
        default:
            return .fails
        }
    }
''')
G='ZTronLPInteriorPoint/InteriorPoint.swift'
sub(G,'''        // reduced problem ended infeasible, unbounded, or so that neither can be told, the
        // claim needs its proof on the problem as given. `claim` is the crossover's record,
        // mapped back, and `run` its run on the reduced problem: where the ray proves the claim
        // there beyond the tolerances (`Simplex.mappedCertificate`), `claim` is the answer. Where
        // it does not, or there is none (the iterations' "infeasible or unbounded" without
        // crossover), the problem as given is solved again without
''','''        // reduced problem ended infeasible, unbounded, or so that neither can be told, the
        // claim needs its proof on the problem as given. `certificate` says what the
        // crossover's record, mapped back, is worth there (`Simplex.mappedCertificate`): where
        // its ray proves the claim beyond the tolerances, it is the answer. Where
        // it does not, or there is none (the iterations' "infeasible or unbounded" without
        // crossover), the problem as given is solved again without
''')
sub(G,'''        func certifiedOnTheOriginal(
            reducedEnded status: SolveStatus, claim: SimplexAnalysis? = nil, by run: SimplexOutcome? = nil
        ) async throws -> InteriorPointAnalysis? {
''','''        func certifiedOnTheOriginal(
            reducedEnded status: SolveStatus, certificate: () -> Simplex.MappedCertificate = { .fails }
        ) async throws -> InteriorPointAnalysis? {
''')
sub(G,'''            var certificate = Simplex.MappedCertificate.fails
            if let claim, let run {
                certificate = crossoverSimplex.mappedCertificate(of: claim, by: run, presolve: pre, on: original)
            }
            if certificate == .proves { return nil }
''','''            let certificate = certificate()
            if certificate == .proves { return nil }
''')
sub(G,'''            let (finished, reducedRun) = try await crossoverRun(
''','''            var (finished, reducedRun) = try await crossoverRun(
''')
sub(G,'''            if let again = try await certifiedOnTheOriginal(
                reducedEnded: finished.status, claim: finished, by: reducedRun) {
                return again
            }
''','''            if let again = try await certifiedOnTheOriginal(
                reducedEnded: finished.status,
                certificate: {
                    crossoverSimplex.mappedCertificate(of: &finished, by: reducedRun, presolve: pre, on: original)
                }) {
                return again
            }
''')
sub(G,'''        let (crossed, reducedRun) = try await crossoverRun(
''','''        var (crossed, reducedRun) = try await crossoverRun(
''')
sub(G,'''        if let again = try await certifiedOnTheOriginal(reducedEnded: crossed.status, claim: crossed, by: reducedRun) {
            return again
        }
''','''        if let again = try await certifiedOnTheOriginal(
            reducedEnded: crossed.status,
            certificate: {
                crossoverSimplex.mappedCertificate(of: &crossed, by: reducedRun, presolve: pre, on: original)
            }) {
            return again
        }
''')
