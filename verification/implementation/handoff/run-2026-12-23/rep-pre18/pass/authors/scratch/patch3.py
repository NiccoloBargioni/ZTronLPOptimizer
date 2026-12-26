P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def sub(path, old, new, count=1):
    s=open(P+path).read()
    assert s.count(old)==count, (path, s.count(old), old[:80])
    s=s.replace(old,new)
    open(P+path,'w').write(s)
F='ZTronLPSimplex/Simplex.swift'
sub(F,'''    private func fallsBeyondTheTolerances(along ray: [Double], on lp: CompiledLP) -> Bool {
        var fall = CompensatedSum()
        var sizes = 0.0
        for j in 0..<lp.n where ray[j] != 0 {
            fall.addProduct(-lp.c[j], ray[j])
            sizes += Swift.max(1, Swift.abs(lp.c[j])) * Swift.abs(ray[j])
        }
        for activity in lp.compensatedRowActivity(at: ray) { sizes += Swift.abs(activity) }
        return fall.value > Swift.max(SimplexConstants.checkTolerance, tolerances.dualFeasibility) * sizes
    }
''','''    private func fallsBeyondTheTolerances(along ray: [Double], on lp: CompiledLP) -> Bool {
        var fall = CompensatedSum()
        var sizes = 0.0
        for j in 0..<lp.n where ray[j] != 0 {
            fall.addProduct(-lp.c[j], ray[j])
            var terms = Swift.max(1, Swift.abs(lp.c[j]))
            for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] { terms += Swift.abs(lp.a.values[p]) }
            sizes += terms * Swift.abs(ray[j])
        }
        return fall.value > Swift.max(SimplexConstants.checkTolerance, tolerances.dualFeasibility) * sizes
    }
''')
