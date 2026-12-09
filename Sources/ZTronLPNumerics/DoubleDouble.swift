// Sums and products of doubles that keep what their rounding leaves out (specification §4.3).
//
// The residual of §4.3 is accumulated, in the specification's words, in double-double: each
// product by an error-free transformation, each sum by two-sum. This file holds the two
// transformations and the sum made of them. The pair that sum keeps is not a normalized
// double-double: its low part is a plain sum beside the high one.

/// `a + b` in two doubles: the rounded sum, and what the rounding left out of it (Knuth's
/// two-sum: six operations, no branch on the sizes of the two).
///
/// For finite `a` and `b`, `sum + error` is `a + b` exactly unless an operation in here
/// overflows. An operand that is not finite, or a sum that overflows, has an `error` that is
/// not a number. With a finite sum an overflow can still happen at the very top of the range,
/// where taking `a` back out of the sum passes the largest double:
/// `twoSum(-3 * 0x1p970, .greatestFiniteMagnitude)` has a finite sum and an `error` that is
/// not a number, and the same two in the other order have the exact one.
package func twoSum(_ a: Double, _ b: Double) -> (sum: Double, error: Double) {
    let sum = a + b
    // What the sum holds of `b`; the sum without it is what it holds of `a`.
    let shadow = sum - a
    return (sum, (a - (sum - shadow)) + (b - shadow))
}

/// `a · b` in two doubles: the rounded product, and what the rounding left out of it, by one
/// fused multiply-add.
///
/// `product + error` is `a · b`, with nothing lost, whenever `product` is finite and at least
/// 2^-968 in magnitude, and whenever one factor is zero and the other finite. That floor is
/// the one `CompiledLP.dualBound` reads, and it is on the safe side: 2^-969 would do, and a
/// smaller product can be exact as well (2^-500 · 2^-500 is). Below 2^-969 a product can round
/// away an amount that is no double, and `error` is then that amount rounded, zero included.
/// A product that overflows has the opposite infinity as its `error`.
package func twoProduct(_ a: Double, _ b: Double) -> (product: Double, error: Double) {
    let product = a * b
    return (product, (-product).addingProduct(a, b))
}

/// A running sum that keeps what each of its additions and each of its products rounds away:
/// the terms are summed in `high` as a plain loop sums them, and what each step left out is
/// summed in `low`. For sums that is Ogita, Rump and Oishi's Sum2. For products it is their
/// Dot2 but for the order: here a product's error and the error of adding the product go to
/// `low` one after the other, there the two are added together first. Some results differ in
/// the last digit, so the paper's error bound is not this sum's to the letter.
///
/// On 1e16 + 1 − 1e16 that gives 1, where the plain loop gives 0. It is not exact in general:
/// `low` is itself a plain sum, and what its own additions round away is lost. A term that is
/// not finite, or a sum or product that overflows, leaves a `value` that is not a number; a
/// plain loop has an infinity there, or no number either (a term that is not a number, the
/// two infinities together). So does a term for which `twoSum` has an `error` that is not a
/// number, over finite terms whose plain sum is finite: −3·2^970, then the largest double.
package struct CompensatedSum: Sendable {
    private var high = 0.0
    private var low = 0.0

    package init() {}

    /// Adds `x`.
    package mutating func add(_ x: Double) {
        let (sum, error) = twoSum(high, x)
        high = sum
        low += error
    }

    /// Adds `a · b`: the rounded product, and what its rounding left out.
    package mutating func addProduct(_ a: Double, _ b: Double) {
        let (product, error) = twoProduct(a, b)
        low += error
        add(product)
    }

    /// The sum of what was added so far, both parts together.
    package var value: Double { high + low }
}
