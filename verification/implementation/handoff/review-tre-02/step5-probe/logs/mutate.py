f='tree/Sources/ZTronLPCore/Model/Propagation.swift'
s=open(f).read()
i=s.index("    public mutating func tightenExtra(")
h,t=s[:i],s[i:]
def r(a,b):
    global t
    assert t.count(a)>=1,a; t=t.replace(a,b,1)
r("        work += columns.count\n        if crossedColumns > 0 { return false }","        if MUT != 7 { work += columns.count }\n        if MUT != 8 && crossedColumns > 0 { return false }")
r("total = Rounded.sum(total, Rounded.product(a, bound, up: true), up: true)","total = MUT == 5 ? total + a * bound : Rounded.sum(total, Rounded.product(a, bound, up: true), up: true)")
r("let slack = tau > 0 ?","let slack = MUT == 1 ? 0 : MUT == 6 ? tau : tau > 0 ?")
r("if missing > 1 { return true }","if MUT != 9 && missing > 1 { return true }")
r("let terms = missing == 1 ?","let terms = MUT != 2 && missing == 1 ?")
r("            let residual =\n                missing == 1\n","            let residual =\n                missing >= 1\n")
r("                let implied = Rounded.quotient(least, a, up: false)\n","                var implied = Rounded.quotient(least, a, up: false)\n                if MUT == 3 && isInteger[column] { implied = implied.rounded(.down) }\n                if MUT == 10 && isInteger[column] { implied = (implied + 1e-6).rounded(.up) }\n")
r("                    setBounds(column: column, lower: bound, upper: .infinity)","                    if MUT == 4 { lower[column] = bound } else { setBounds(column: column, lower: bound, upper: .infinity) }")
r("                    setBounds(column: column, lower: -.infinity, upper: bound)","                    if MUT == 4 { upper[column] = bound } else { setBounds(column: column, lower: -.infinity, upper: bound) }")
r("        return crossedColumns == 0\n    }","        return MUT == 11 || crossedColumns == 0\n    }")
s=h+t+'\nimport Foundation\nprivate let MUT = Int(ProcessInfo.processInfo.environment["TRE_MUT"] ?? "0") ?? 0\n'
open(f,'w').write(s)
