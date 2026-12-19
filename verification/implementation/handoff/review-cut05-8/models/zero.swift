let smallestCertifiedProduct = 0x1p-968
func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double { let yPart = s - x; let xPart = s - yPart; return (x - xPart) + (y - yPart) }
func sumUpward(_ x: Double, _ y: Double) -> Double { let s = x + y; return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s }
func addProduct(_ x: Double, _ y: Double, high: inout Double, low: inout Double, error: inout Double) {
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
func renormalized(high: Double, low: Double, error: Double) -> (Double, Double, Double) {
    let value = high + low; let rest = sumRemainder(high, low, sum: value)
    return (value, rest, rest.isFinite && error.isFinite ? error : .infinity)
}
func measuredDot(_ rho: [Double], _ col: [Double]) -> (Double, Double, Double) {
    var (h, l, e) = (0.0, 0.0, 0.0)
    for i in col.indices { addProduct(rho[i], col[i], high: &h, low: &l, error: &e) }
    return renormalized(high: h, low: l, error: e)
}
let a = 1 + 0x1p-52, b = 0x1p-75 * (1 + 0x1p-52)
let tail = 0x1.0000000000001p-104 // placeholder, recomputed below
var (h, l, e) = (0.0, 0.0, 0.0)
addProduct(a, a, high: &h, low: &l, error: &e); addProduct(b, b, high: &h, low: &l, error: &e); addProduct(-1, 1 + 0x1p-51, high: &h, low: &l, error: &e)
let t = h + l
print("partial", h, l, e, t, tail)
let r = measuredDot([a, b, -1, -1], [a, b, 1 + 0x1p-51, t])
print("cancelled", r, String(r.2.bitPattern, radix: 16))
print("underflow", measuredDot([1e-300], [1e-300]))
