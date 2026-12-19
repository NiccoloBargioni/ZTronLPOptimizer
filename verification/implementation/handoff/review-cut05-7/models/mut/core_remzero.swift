let smallestCertifiedProduct = 0x1p-968
@inline(never) func sumRemainder(_ x: Double, _ y: Double, sum s: Double) -> Double {
    let yPart = s - x
    let xPart = s - yPart
    return (x - xPart) + (y - yPart)
}
@inline(never) func sumUpward(_ x: Double, _ y: Double) -> Double {
    let s = x + y
    return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s
}
@inline(never) func addProduct(_ x: Double, _ y: Double, high: inout Double, low: inout Double, error: inout Double) {
    let product = x * y
    if product == 0 && (x == 0 || y == 0) { return }
    let remainder = abs(product) < smallestCertifiedProduct ? 0 : (-product).addingProduct(x, y)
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
func renormalized(high: Double, low: Double, error: Double) -> (value: Double, low: Double, error: Double) {
    let value = high + low
    let rest = sumRemainder(high, low, sum: value)
    return (value, rest, rest.isFinite && error.isFinite ? error : .infinity)
}
func measuredDot(_ rho: [Double], _ col: [Double]) -> (value: Double, low: Double, error: Double) {
    var (high, low, error) = (0.0, 0.0, 0.0)
    for i in col.indices { addProduct(rho[i], col[i], high: &high, low: &low, error: &error) }
    return renormalized(high: high, low: low, error: error)
}
