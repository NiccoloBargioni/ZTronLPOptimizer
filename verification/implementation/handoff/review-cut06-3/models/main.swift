// Transcription of the tail of gomoryCut (the closure), on hand-made GomoryRow terms.
func tail(_ g: GomoryRow, lp: CompiledLP, x: [Double]) -> (Cut, GomoryCuts.Substitution) {
    var substitution = GomoryCuts.Substitution(structuralColumns: lp.n)
    substitution.substituteStructurals(of: g)
    substitution.substituteLogicals(of: g, lp: lp)
    let columns = substitution.columns
    var cut = Cut(columns: columns, coefficients: columns.map { substitution.coefficient[Int($0)] },
                  atLeast: 1 + substitution.constant, family: .gomory)
    cut.setEfficacy(at: x)
    return (cut, substitution)
}
// Textbook: rows (-1, 1) and (8, 2); transpose by row.
let tb = CompiledLP(n: 2, aT: AT(colStart: [0, 2, 4], rowIndex: [0, 1, 0, 1], values: [-1, 1, 8, 2]))
let g0 = (2.0 / 7).nextUp, g1 = (1.0 / 3).nextUp   // gamma rounded upward (CUT-05.12)
let (c, s) = tail(GomoryRow(terms: [(0, 0, false, 0), (2, g0, true, 2), (3, g1, true, 17)]), lp: tb, x: [1.3, 3.3])
print("textbook", c.columns, c.coefficients.map { $0 + 0 }, c.lower, c.efficacy, s.coefficientError, s.constantError)
print("  diffs", c.coefficients[0] + 50.0/21, c.coefficients[1] + 20.0/21, c.lower + 110.0/21)
// A coefficient that cancels to 0 with an error, on x0: logical of 3x0 + x1 with gamma 0.1, structural x0 term.
let r = CompiledLP(n: 2, aT: AT(colStart: [0, 2], rowIndex: [0, 1], values: [3, 1]))
let (c2, s2) = tail(GomoryRow(terms: [(0, 0x1.3333333333334p-2, false, 0), (2, 0.1, true, 0)]), lp: r, x: [1, 1])
print("cancel", s2.columns, s2.coefficient, s2.coefficientError, "cut", c2.columns, c2.coefficients)
// Every column cancels: an empty cut, lower 1 + C.
let (c3, _) = tail(GomoryRow(terms: [(0, 2, false, 1), (1, 2, false, 0)]), lp: CompiledLP(n: 1, aT: AT(colStart: [0, 1], rowIndex: [0], values: [-1])), x: [0])
print("empty", c3.columns, c3.lower, c3.efficacy)
// NaN coefficient alongside a finite one: efficacy
var nanCut = Cut(columns: [0, 1], coefficients: [.nan, 1], atLeast: 1, family: .gomory); nanCut.setEfficacy(at: [0, 0])
print("nan", nanCut.columns, nanCut.norm, nanCut.efficacy)
var infCut = Cut(columns: [0, 1], coefficients: [.infinity, 1], atLeast: 1, family: .gomory); infCut.setEfficacy(at: [0, 0])
print("inf", infCut.norm, infCut.efficacy)
var infCut2 = Cut(columns: [0, 1], coefficients: [.infinity, 1], atLeast: 1, family: .gomory); infCut2.setEfficacy(at: [1, 0])
print("inf at 1", infCut2.efficacy)
