// Stand-alone copy of GomoryCuts.shifted (CUT-05.11) with stub types; eliminate stubbed to false.
enum BasisStatus: Int { case basic = 0, atLower, atUpper, free, fixed }
struct Basis { var status: [BasisStatus] }
struct SparseT { var n: Int; var m: Int; var dense: [[Double]]
  func range(ofColumn i: Int) -> Range<Int> { (i*n)..<(i*n+n) }
  var values: [Double] { dense.flatMap { $0 } }
  var rowIndex: [Int32] { (0..<(m*n)).map { Int32($0 % n) } }
}
struct CompiledLP { var n: Int; var m: Int; var aT: SparseT; var scaling: Int? = nil }
struct Bounds { var lower: [Double]; var upper: [Double] }
enum Tableau {
  static let smallestCertifiedProduct = 0x1p-968
  struct Row { var structural: [(column: Int32, entry: Double, low: Double, error: Double)]
               var logical: [(row: Int32, entry: Double, low: Double, error: Double)] }
  static func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
    let yPart = s - x; let xPart = s - yPart; return (x - xPart) + (y - yPart) }
  static func sumUpward(_ x: Double, _ y: Double) -> Double {
    let s = x + y; return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s }
  static func productUpward(_ x: Double, _ y: Double) -> Double {
    let p = x * y; if x == 0 || y == 0 { return p }
    return ((-p).addingProduct(x, y) > 0 || p < smallestCertifiedProduct) ? p.nextUp : p }
  static func addProduct(_ x: Double, _ y: Double, high: inout Double, low: inout Double, error: inout Double) {
    let product = x * y
    if product == 0 && (x == 0 || y == 0) { return }
    let remainder = (-product).addingProduct(x, y)
    let sum = high + product
    let rest = sumRemainder(high, product, sum: sum)
    let gathered = rest + remainder
    let tail = low + gathered
    error = sumUpward(error, abs(sumRemainder(rest, remainder, sum: gathered)))
    error = sumUpward(error, abs(sumRemainder(low, gathered, sum: tail)))
    if abs(product) < smallestCertifiedProduct { error = sumUpward(error, Double.leastNonzeroMagnitude) }
    if !error.isFinite { error = .infinity }
    (high, low) = (sum, tail)
  }
  static func renormalized(high: Double, low: Double, error: Double) -> (value: Double, low: Double, error: Double) {
    let value = high + low
    let rest = sumRemainder(high, low, sum: value)
    return (value, rest, rest.isFinite && error.isFinite ? error : .infinity)
  }
}
enum Refusal: Error { case fraction, unbounded(column: Int32), crossedBounds(column: Int32), notFinite }
struct Term { var column: Int32; var coefficient: Double; var error: Double; var bound: Double; var atUpper: Bool
  var isInteger: Bool; var isBasic: Bool; var range: Double; var distance: Double }
struct Shifted { var terms: [Term]; var fraction: Double; var valueError: Double }
func gomoryFraction(_ value: Double) -> Double? {
  guard value.isFinite else { return nil }
  let fraction = value - value.rounded(.down)
  guard fraction >= 0.01 - 1e-9, fraction <= 0.99 + 1e-9 else { return nil }
  return fraction
}
func eliminate(column k: Int, in row: inout Tableau.Row, lp: CompiledLP, bounds: Bounds) -> Bool { false }

func shifted(_ row: Tableau.Row, lp: CompiledLP, basis: Basis, x: [Double], bounds: Bounds, integer flags: [Bool]) -> Result<Shifted, Refusal> {
        let (n, _) = (lp.n, lp.m)
        typealias Entry = (column: Int, entry: Double, low: Double, error: Double)
        func entries(of row: Tableau.Row) -> [Entry] {
            row.structural.map { (Int($0.column), $0.entry, $0.low, $0.error) }
                + row.logical.map { (n + Int($0.row), $0.entry, $0.low, $0.error) }
        }
        func hasBound(_ c: Int) -> Bool { bounds.lower[c].isFinite || bounds.upper[c].isFinite }
        func value(_ c: Int) -> Double {
            if c < n { return x[c] }
            let vals = lp.aT.values; let ri = lp.aT.rowIndex
            return lp.aT.range(ofColumn: c - n).reduce(0) { $0 + vals[$1] * x[Int(ri[$1])] }
        }
        func takesNoPart(_ e: Entry) -> Bool {
            flags[e.column] && !hasBound(e.column) && e.entry == e.entry.rounded() && e.low == 0 && e.error == 0
        }
        func crossed(in row: Tableau.Row) -> Int? {
            entries(of: row).first { bounds.lower[$0.column] > bounds.upper[$0.column] }?.column
        }
        var row = row
        for e in entries(of: row) {
            guard e.entry.isFinite, e.low.isFinite, e.error.isFinite, e.error >= 0 else { return .failure(.notFinite) }
        }
        if let column = crossed(in: row) { return .failure(.crossedBounds(column: Int32(column))) }
        for e in entries(of: row) where !hasBound(e.column) && !takesNoPart(e) {
            guard e.column < n, eliminate(column: e.column, in: &row, lp: lp, bounds: bounds) else {
                return .failure(.unbounded(column: Int32(e.column)))
            }
        }
        if let column = crossed(in: row) { return .failure(.crossedBounds(column: Int32(column))) }
        var terms: [Term] = []
        var (high, low, lost) = (0.0, 0.0, 0.0)
        var entryError = 0.0
        for e in entries(of: row) where !takesNoPart(e) {
            let (c, status) = (e.column, basis.status[e.column])
            let (lower, upper) = (bounds.lower[c], bounds.upper[c])
            let isFixed = status == .fixed && lower == upper && lower.isFinite
            let atNamedBound = (status == .atLower || status == .atUpper) && !isFixed
            let atUpper: Bool
            var distance = 0.0
            if isFixed {
                atUpper = false
            } else if atNamedBound {
                atUpper = status == .atUpper ? upper.isFinite : !lower.isFinite
            } else {
                let value = value(c)
                atUpper = !lower.isFinite || (upper.isFinite && abs(upper - value) < abs(value - lower))
                let away = atUpper ? upper - value : value - lower
                distance = away > 0 ? away : 0
            }
            let bound = atUpper ? upper : lower
            Tableau.addProduct(e.entry, -bound, high: &high, low: &low, error: &lost)
            Tableau.addProduct(e.low, -bound, high: &high, low: &low, error: &lost)
            entryError = Tableau.sumUpward(entryError, Tableau.productUpward(e.error, abs(bound)))
            if isFixed { continue }
            let range = lower.isFinite && upper.isFinite ? Tableau.sumUpward(upper, -lower) : Double.infinity
            terms.append(Term(
                column: Int32(c), coefficient: e.entry == 0 ? 0 : (atUpper ? -e.entry : e.entry),
                error: Tableau.sumUpward(abs(e.low), e.error), bound: bound, atUpper: atUpper,
                isInteger: flags[c] && bound == bound.rounded(), isBasic: status == .basic, range: range,
                distance: distance))
        }
        let beta = Tableau.renormalized(high: high, low: low, error: lost)
        let floor = beta.value.rounded(.down)
        let aboveFloor = beta.value - floor
        let first = Tableau.sumRemainder(beta.value, -floor, sum: aboveFloor)
        let withLow = aboveFloor + beta.low
        let second = Tableau.sumRemainder(aboveFloor, beta.low, sum: withLow)
        let whole = withLow.rounded(.down)
        let inRange = withLow - whole
        let third = Tableau.sumRemainder(withLow, -whole, sum: inRange)
        var valueError = Tableau.sumUpward(beta.error, entryError)
        valueError = Tableau.sumUpward(valueError, abs(first)); valueError = Tableau.sumUpward(valueError, abs(second)); valueError = Tableau.sumUpward(valueError, third)
        guard valueError.isFinite else { return .failure(.notFinite) }
        guard let fraction = gomoryFraction(inRange) else { return .failure(.fraction) }
        return .success(Shifted(terms: terms, fraction: fraction, valueError: valueError))
}

func d(_ s: Substring) -> Double { Double(bitPattern: UInt64(s, radix: 16)!) }
func h(_ v: Double) -> String { String(v.bitPattern, radix: 16) }
while let line = readLine() {
  var t = line.split(separator: " ")[...]
  func next() -> Substring { t.popFirst()! }
  let n = Int(next())!, m = Int(next())!
  var st: [BasisStatus] = [], lo: [Double] = [], up: [Double] = [], fl: [Bool] = []
  for _ in 0..<(n+m) { st.append(BasisStatus(rawValue: Int(next())!)!); lo.append(d(next())); up.append(d(next())); fl.append(next() == "1") }
  var x: [Double] = []; for _ in 0..<n { x.append(d(next())) }
  var dense: [[Double]] = []; for _ in 0..<m { var r: [Double] = []; for _ in 0..<n { r.append(d(next())) }; dense.append(r) }
  let k = Int(next())!
  var row = Tableau.Row(structural: [], logical: [])
  for _ in 0..<k { let c = Int(next())!; let (e, l, er) = (d(next()), d(next()), d(next()))
    if c < n { row.structural.append((Int32(c), e, l, er)) } else { row.logical.append((Int32(c - n), e, l, er)) } }
  let lp = CompiledLP(n: n, m: m, aT: SparseT(n: n, m: m, dense: dense))
  switch shifted(row, lp: lp, basis: Basis(status: st), x: x, bounds: Bounds(lower: lo, upper: up), integer: fl) {
  case .failure(let r): print("FAIL \(r)")
  case .success(let s):
    var out = "OK \(h(s.fraction)) \(h(s.valueError)) \(s.terms.count)"
    for q in s.terms { out += " \(q.column) \(h(q.coefficient)) \(h(q.error)) \(h(q.bound)) \(q.atUpper ? 1:0) \(q.isInteger ? 1:0) \(q.isBasic ? 1:0) \(h(q.range)) \(h(q.distance))" }
    print(out)
  }
}
