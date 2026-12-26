P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def sub(path, old, new, count=1):
    s=open(P+path).read()
    assert s.count(old)==count, (path, s.count(old), old[:80])
    s=s.replace(old,new)
    open(P+path,'w').write(s)
F='ZTronLPSimplex/Simplex.swift'
sub(F,'''            return isMeasured && Self.proofThatNonePasses(ray, on: original, exactZeros: true) != nil
                ? .proves : .passes
''','''            let holds = Self.withEveryBoundMovedOut(original).farkasCheck(ray).certifies
                && !Self.leavesOutAColumn(ray, of: original)
            return isMeasured && (holds || Self.proofThatNonePasses(ray, on: original, exactZeros: true) != nil)
                ? .proves : .passes
''')
