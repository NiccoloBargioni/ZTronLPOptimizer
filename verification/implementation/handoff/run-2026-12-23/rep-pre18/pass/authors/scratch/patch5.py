P='/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg/Sources/'
def sub(path, old, new, count=1):
    s=open(P+path).read()
    assert s.count(old)==count, (path, s.count(old), old[:80])
    s=s.replace(old,new)
    open(P+path,'w').write(s)
F='ZTronLPSimplex/Simplex.swift'
sub(F,'''            let holds = Self.withEveryBoundMovedOut(original).farkasCheck(ray).certifies
                && !Self.leavesOutAColumn(ray, of: original)
            return isMeasured && (holds || Self.proofThatNonePasses(ray, on: original, exactZeros: true) != nil)
                ? .proves : .passes
''','''            guard isMeasured, let x = claim.primal else { return .passes }
            let widened = withBoundsMovedOut(original, beside: x)
            let holds = widened.farkasCheck(ray).certifies && !Self.leavesOutAColumn(ray, of: original)
            return holds || Self.proofThatNonePasses(ray, on: widened, exactZeros: true) != nil ? .proves : .passes
''')
sub(F,'''    /// Whether the objective of `lp` falls along `ray` by more than reduced costs''','''    /// `lp` with the sides of every row and the bounds of every column moved out by as much as an optimal answer
    /// may miss them at a point of the size of `x`: by the share of the checker, or `nearMissFactor` times the
    /// feasibility tolerance where that is more, of the largest of 1, the bound, and the row's terms or the
    /// column's value at `x`.
    private func withBoundsMovedOut(_ lp: CompiledLP, beside x: [Double]) -> CompiledLP {
        let share = Swift.max(SimplexConstants.checkTolerance, Self.nearMissFactor * tolerances.primalFeasibility)
        func moved(_ bounds: [Double], by direction: Double, beside sizes: [Double]) -> [Double] {
            zip(bounds, sizes).map { $0 + direction * share * Swift.max(1, Swift.abs($0), $1) }
        }
        let (values, terms) = (x.map { Swift.abs($0) }, lp.rowTermMagnitudes(at: x))
        return lp.withColumnBounds(xl: moved(lp.xl, by: -1, beside: values), xu: moved(lp.xu, by: 1, beside: values))
            .withRowBounds(rl: moved(lp.rl, by: -1, beside: terms), ru: moved(lp.ru, by: 1, beside: terms))
    }

    /// Whether the objective of `lp` falls along `ray` by more than reduced costs''')
