import Foundation
// stdin lines: mut fam n  a(n)  L  xl(n) xu(n) x(n)
while let line = readLine() {
    let f = line.split(separator: " ").map(String.init)
    if f.isEmpty { continue }
    MUT = Int(f[0])!
    let fam: CutFamily = f[1] == "g" ? .gomory : .knapsackCover
    let n = Int(f[2])!
    var i = 3
    func take(_ k: Int) -> [Double] { let r = f[i..<i+k].map { Double($0)! }; i += k; return r }
    let a = take(n); let L = take(1)[0]; let xl = take(n); let xu = take(n); let x = take(n)
    var cut = Cut(columns: (0..<Int32(n)).map { $0 }, coefficients: a, atLeast: L, family: fam)
    // keep stored zeros if any were given: write the coefficients directly
    cut.columns = (0..<Int32(n)).map { $0 }; cut.coefficients = a
    let lp = box(xl: xl, xu: xu)
    if let c = cut.clean(against: lp, minEfficacy: -.infinity, at: x) {
        var out = "\(c.lower)"
        var k = 0
        for j in 0..<n { if k < c.columns.count && Int(c.columns[k]) == j { out += " \(c.coefficients[k])"; k += 1 } else { out += " 0" } }
        print(out)
    } else { print("nil") }
}
