S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/authors/kit-sources/Sources/ZTronLPSimplex/'
p=S+'Simplex+ProvedAnswers.swift'; t=open(p).read()
def rep(old,new,count=1):
    global t
    assert t.count(old)==count,(t.count(old),old[:90]); t=t.replace(old,new)
rep('''        if var (run, further) = try await provedRun(
            after: &ended, first: first, on: lp, context: context, sink: sink, gate: &gate) {
''','''        let limit = Swift.max(
            SimplexConstants.checkedRunIterations, SimplexConstants.furtherRunFactor * first.iterations)
        if var (run, further) = try await provedRun(
            after: &ended, first: first, on: lp, limit: limit, context: context, sink: sink, gate: &gate) {
''')
rep('''    /// Each run takes at most `furtherRunFactor` times the iterations of `first`, or `checkedRunIterations` if that
    /// is more. `ended` gets the counts, the warnings and the events of every run that is made, and what comes back
    /// has them on top of those of `ended`.
    private func provedRun(
        after ended: inout SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, context: SolveContext,
        sink: EventSink?, gate: inout WorkGate
    ) async throws -> (run: SimplexOutcome, further: FurtherRun)? {
        let limit = Swift.min(
            iterationCap(rows: lp.m, columns: lp.n),
            Swift.max(SimplexConstants.checkedRunIterations, SimplexConstants.furtherRunFactor * first.iterations))
''','''    /// Each run takes at most `limit` iterations. `ended` gets the counts, the warnings and the events of every run
    /// that is made, and what comes back has them on top of those of `ended`.
    private func provedRun(
        after ended: inout SimplexOutcome, first: SimplexOutcome, on lp: CompiledLP, limit: Int,
        context: SolveContext, sink: EventSink?, gate: inout WorkGate
    ) async throws -> (run: SimplexOutcome, further: FurtherRun)? {
        let limit = Swift.min(iterationCap(rows: lp.m, columns: lp.n), limit)
''')
rep('''    /// Where nothing contradicts `ended` it is the answer as it was, with the work and the warnings of the runs
    /// that were made, and a warning that says so.''','''    /// The runs that an "infeasible" is held against have the limit of those for a lost answer. An optimum is as a
    /// rule right, and no solve becomes a multiple of itself to say so: each of its runs takes at most
    /// `checkedRunIterations`.
    ///
    /// Where nothing contradicts `ended` it is the answer as it was, with the work and the warnings of the runs
    /// that were made, and a warning that says so.''')
rep('''        let proved = try await provedRun(
            after: &ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
''','''        let few = SimplexConstants.checkedRunIterations
        let limit = ended.status == .optimal ? few : Swift.max(few, SimplexConstants.furtherRunFactor * first.iterations)
        let proved = try await provedRun(
            after: &ended, first: first, on: lp, limit: limit, context: context, sink: sink, gate: &gate)
''')
open(p,'w').write(t)
p='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/Tests/ZTronLPSimplexTests/ProofBesideAnAnswerTests.swift'; t=open(p).read()
rep('''    // MARK: Seeded families
''','''    /// An optimum costs no more than four runs of 500 iterations to be held against, however long the scaled run was:
    /// on 24242, by the primal method without presolve, the fourth run goes on for as long as it may.
    @Test func anOptimumIsHeldAgainstShortRunsOnly() async throws {
        let found = try await DoubtedPlace(ReviewDEF01Group.healthy(24242).lp, .primal, presolved: false)
        var place = try #require(found)
        place.first.iterations = 10_000
        #expect(!Simplex.isProved(place.first, on: place.lp, tolerances: .default))
        let held = try await place.held(place.first)
        let taken = held.iterations - place.first.iterations
        #expect(isTheSame(held, place.first) && taken >= 500 && taken <= 2_000, "\\(held.status), \\(taken)")
    }

    // MARK: Seeded families
''')
open(p,'w').write(t)
