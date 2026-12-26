p='Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift'
s=open(p).read()
def rep(old,new):
    global s
    assert s.count(old)==1, old
    s=s.replace(old,new,1)
rep('''    /// What a search did: the candidates it kept, in the order it found them, and its runs
    /// in the order it made them.
    struct SearchRecord: Sendable, Equatable {
        /// The candidates kept: each better than the one before it (`improves(_:on:)`).
        var candidates: [Candidate]
''','''    /// What a search did: the candidates it kept, the best first, and its runs in the order
    /// it made them.
    struct SearchRecord: Sendable, Equatable {
        /// The candidates kept, in the order of their objectives, the lowest first: each
        /// improves on the one after it (`improves(_:on:)`), so no two are as good, and each
        /// was found before the one in front of it.
        var candidates: [Candidate]
''')
rep('''    /// The candidates a search finds on `lp`: those of `searchRecord`, which describes the
    /// search.
''','''    /// The candidates a search finds on `lp`, the best first: those of `searchRecord`, which
    /// describes the search. Each has passed `IncumbentRule.admits` on `lp`.
''')
rep('''    /// A candidate of a run is kept when it improves on every candidate kept before it, in
    /// this run or an earlier one (`improves(_:on:)`): a restart finds its start point again
    /// and it is not kept twice. A stop signal of the gate ends the run it arrives in and the
    /// search with it; what was kept until then is returned. With a budget of 0 no run is
    /// made. The result depends on the problem, the tolerances, the seed and the effort, and,
    /// through the moment of a stop alone, on the gate.
''','''    /// A candidate of a run is kept when it improves on every candidate kept before it, in
    /// this run or an earlier one (`improves(_:on:)`), and `IncumbentRule.admits` holds for
    /// its point on `lp` at the feasibility tolerance of `tolerances`. A restart finds its
    /// start point again and it is not kept twice; a point the rule refuses is dropped and
    /// does not stand in the way of a later one. The rule is asked once for each candidate
    /// that improves, and its pass over the matrix is not counted in any run's work. The
    /// candidates are returned in the order of their objectives, the lowest first, which is
    /// the reverse of the order found.
    ///
    /// A stop signal of the gate ends the run it arrives in and the search with it; what was
    /// kept until then is returned. With a budget of 0 no run is made. The result depends on
    /// the problem, the tolerances, the seed and the effort, and, through the moment of a
    /// stop alone, on the gate.
''')
rep('''            for found in engine.candidates where improves(found.objective, on: best) {
                record.candidates.append(found)
                best = found.objective
            }
            if end == .stopped { break }
''','''            for found in engine.candidates
            where improves(found.objective, on: best)
                && IncumbentRule.admits(found.values, on: lp, feasibility: tolerances.primalFeasibility)
            {
                record.candidates.append(found)
                best = found.objective
            }
            if end == .stopped { break }
''')
rep('''            index += 1
        }
        return record
    }
''','''            index += 1
        }
        record.candidates.reverse()
        return record
    }
''')
open(p,'w').write(s)

p='Tests/ZTronLPBranchAndBoundTests/FeasibilityJumpTests.swift'
s=open(p).read()
old='''                    for found in engine.candidates where FeasibilityJump.improves(found.objective, on: best) {
                        expected.append(found)
                        best = found.objective
                    }
'''
assert s.count(old)==1
s=s.replace(old,'''                    for found in engine.candidates
                    where FeasibilityJump.improves(found.objective, on: best)
                        && IncumbentRule.admits(found.values, on: lp, feasibility: Tolerances.default.primalFeasibility)
                    {
                        expected.append(found)
                        best = found.objective
                    }
''',1)
old='''                #expect(record.candidates == expected, "'''
assert s.count(old)==1
s=s.replace(old,'''                #expect(record.candidates == Array(expected.reversed()), "''',1)
open(p,'w').write(s)
