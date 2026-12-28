# fix-out: Simplex.swift as it was, and Simplex+ProvedAnswers.swift with everything that the tests name still declared and nothing asked
import os
R='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-claims23/'
d=R+'authors/mutants/fix-out/Sources/ZTronLPSimplex/'; os.makedirs(d,exist_ok=True)
s=open(R+'base/Sources/ZTronLPSimplex/Simplex.swift').read()
assert s.count('    private static func standing(')==1
open(d+'Simplex.swift','w').write(s.replace('    private static func standing(','    static func standing('))   # named by a test
t=open(R+'authors/kit-sources/Sources/ZTronLPSimplex/Simplex+ProvedAnswers.swift').read()
a=t.index('        if isPresolved, ended.status == .infeasible || '); b=t.index("    /// `ended`, what the second run of a solve came to, unless it is no answer")
t=t[:a]+'''        if isPresolved, ended.status == .numericalFailure(Self.unverifiedRay) { return ended }
        return try await provedAnswer(
            inPlaceOf: ended, first: first, on: lp, context: context, sink: sink, gate: &gate)
    }

'''+t[b:]
old='''        guard lp.scaling == nil, gate.pendingStop == nil, isOpenToDoubt(ended, on: lp) else { return ended }
'''
assert t.count(old)==1
a=t.index(old); b=t.index("    /// Whether nothing proves `ended`, an answer of a solve of `lp`")
t=t[:a]+'''        return ended
    }

'''+t[b:]
open(d+'Simplex+ProvedAnswers.swift','w').write(t)
print('fix-out written')
