@testable import ZTronLPCore
func m12c() {
    var t = Tolerances(); t.integrality = 1.5
    var p = LinearPropagator(problem([[1]], rl: [2e7 + 0.2], ru: [.infinity], xl: [0], xu: [4e7], integerColumns: [0]), tolerances: t)
    _ = p.nextRow()
    p.setBounds(column: 0, lower: -.infinity, upper: 2e7 - 1.5)
    _ = p.nextRow()
    p.tighten(row: 0)
    print("M12c probe:", p.lower, p.upper)
}
