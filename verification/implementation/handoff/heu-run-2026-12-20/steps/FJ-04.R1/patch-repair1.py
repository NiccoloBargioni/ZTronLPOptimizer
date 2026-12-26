p='Sources/ZTronLPBranchAndBound/Heuristics/FeasibilityJump.swift'
s=open(p).read()
def rep(old,new):
    global s
    assert s.count(old)==1, old
    s=s.replace(old,new,1)

# Repair 1: a candidate's objective is c·x of its point, computed anew.
rep('''            candidate = Candidate(values: values, objective: objective)
''','''            var cost = 0.0
            for column in 0..<lp.n { cost += lp.c[column] * values[column] }
            candidate = Candidate(values: values, objective: cost)
''')
rep('''    /// With no violated row (`violatedRows.isEmpty`) the point is a candidate: its values and
    /// its `objective` are stored as `candidate`, in place of the one stored before,
''','''    /// With no violated row (`violatedRows.isEmpty`) the point is a candidate: its values and
    /// its cost c·x, summed anew over the columns and not read from the running `objective`
    /// (which keeps the rounding of every move made), are stored as `candidate`, in place of
    /// the one stored before,
''')
open(p,'w').write(s)
