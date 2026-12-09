// Specification §4.3, step STB-04.5: two-sum, two-product and the compensated sum made of
// them. The two tests on random numbers compare in `Int`: their numbers are whole numbers that
// an `Int` holds. The others compare doubles with `==`, which rounds nothing either.

import Testing
import ZTronLPNumerics
import ZTronLPTestSupport

/// A whole number of at most `bits` bits with a random sign, as the double nearest to it.
private func wholeNumber(bits: Int, _ rng: inout SeededGenerator) -> Double {
    let magnitude = rng.integer(in: 0...(1 << bits) - 1)
    return Double(rng.chance(0.5) ? magnitude : -magnitude)
}

/// `x + y` as a whole number; `nil` when one of the two is not a whole number an `Int` holds.
private func wholeSum(_ x: Double, _ y: Double) -> Int? {
    guard let x = Int(exactly: x), let y = Int(exactly: y) else { return nil }
    return x + y
}

@Suite("Error-free sums and products")
struct DoubleDoubleTests {
    private static let largest = Double.greatestFiniteMagnitude
    /// 1 + 2^-52. Its square is 1 + 2^-51 + 2^-104, and a double keeps the first two.
    private static let x = 1 + Double.ulpOfOne

    // MARK: The row's test

    @Test func errorFreeSums() {
        var sum = CompensatedSum()
        var plain = 0.0
        for term in [1e16, 1, -1e16] {
            sum.add(term)
            plain += term
        }
        #expect(sum.value == 1)
        #expect(plain == 0)

        var dot = CompensatedSum()
        var plainDot = 0.0
        for (a, b) in zip([1e8, 1, -1e8], [1e8, 1, 1e8]) {
            dot.addProduct(a, b)
            plainDot += a * b
        }
        #expect(dot.value == 1)
        #expect(plainDot == 0)
    }

    // MARK: The two transformations

    @Test func twoSumReturnsWhatTheAdditionRoundedAway() {
        // 1 is below the last digit of 1e16, whichever of the two comes first.
        let largeFirst = twoSum(1e16, 1)
        #expect(largeFirst.sum == 1e16)
        #expect(largeFirst.error == 1)
        let smallFirst = twoSum(1, 1e16)
        #expect(smallFirst.sum == 1e16)
        #expect(smallFirst.error == 1)

        var rng = SeededGenerator(seed: 0x5B04_0501)
        var rounded = 0
        var wrong: [String] = []
        for _ in 0..<2000 {
            let a = wholeNumber(bits: rng.integer(in: 1...61), &rng)
            let b = wholeNumber(bits: rng.integer(in: 1...61), &rng)
            let exact = Int(a) + Int(b)
            let (sum, error) = twoSum(a, b)
            if sum != a + b || wholeSum(sum, error) != exact { wrong.append("\(a) + \(b)") }
            if Int(a + b) != exact { rounded += 1 }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 2000, the first \(wrong.first ?? "")")
        // Counted on the numbers, not on the function: the additions that round.
        #expect(rounded >= 200, "\(rounded)")
    }

    @Test func twoProductReturnsWhatTheProductRoundedAway() {
        // (1e8 + 1)² = 1e16 + 2e8 + 1, and doubles of that size are 2 apart.
        let square = twoProduct(1e8 + 1, 1e8 + 1)
        #expect(square.product == 1e16 + 2e8)
        #expect(square.error == 1)

        var rng = SeededGenerator(seed: 0x5B04_0502)
        var rounded = 0
        var wrong: [String] = []
        for _ in 0..<2000 {
            let a = wholeNumber(bits: rng.integer(in: 16...31), &rng)
            let b = wholeNumber(bits: rng.integer(in: 16...31), &rng)
            let exact = Int(a) * Int(b)
            let (product, error) = twoProduct(a, b)
            if product != a * b || wholeSum(product, error) != exact { wrong.append("\(a) · \(b)") }
            if Int(a * b) != exact { rounded += 1 }
        }
        #expect(wrong.isEmpty, "\(wrong.count) of 2000, the first \(wrong.first ?? "")")
        #expect(rounded >= 100, "\(rounded)")
    }

    @Test func aSumOfProductsKeepsWhatEachProductRoundedAway() {
        // (1e8 + 1)² − 1e8·1e8 − 2·1e8 = 1; only the first product rounds.
        var sum = CompensatedSum()
        var plain = 0.0
        for (a, b) in zip([1e8 + 1, -1e8, -2], [1e8 + 1, 1e8, 1e8]) {
            sum.addProduct(a, b)
            plain += a * b
        }
        #expect(sum.value == 1)
        #expect(plain == 0)
    }

    @Test func anEmptySumIsZero() {
        #expect(CompensatedSum().value == 0)
    }

    // MARK: Where the sentences of the file end

    /// The file says a product of at least 2^-968 has an exact error, and a smaller one can
    /// lose it: the same digits at three sizes.
    @Test func belowTheFloorAProductLosesWhatItRoundsAway() {
        let x = Self.x
        #expect(twoProduct(x, x).error == 0x1p-104)

        let atTheFloor = twoProduct(x * 0x1p-484, x * 0x1p-484)
        #expect(atTheFloor.product == (1 + 2 * Double.ulpOfOne) * 0x1p-968)
        #expect(atTheFloor.error == 0x1p-1072)

        // 2^-1104 is not a double, and the nearest one is zero.
        let below = twoProduct(x * 0x1p-500, x * 0x1p-500)
        #expect(below.product == (1 + 2 * Double.ulpOfOne) * 0x1p-1000)
        #expect(below.error == 0)
    }

    /// The file says the sum is not exact in general: what `low` rounds away is lost.
    @Test func whatTheLowPartRoundsAwayIsLost() {
        let x = Self.x
        let terms = [0x1p60, x, 0x1p-60, -0x1p60, -x]
        // Taken in the pairs that cancel, every addition is exact: the sum is 2^-60.
        #expect((terms[0] + terms[3]) + (terms[1] + terms[4]) + terms[2] == 0x1p-60)

        var sum = CompensatedSum()
        var plain = 0.0
        for term in terms {
            sum.add(term)
            plain += term
        }
        #expect(sum.value == 0)
        #expect(plain == -x)
    }

    /// The file says what is not finite leaves no number, where a plain loop has an infinity.
    @Test func whatIsNotFiniteIsNotANumber() {
        let largest = Self.largest
        let overflow = twoSum(largest, largest)
        #expect(overflow.sum == .infinity)
        #expect(overflow.error.isNaN)
        let product = twoProduct(1e200, 1e200)
        #expect(product.product == .infinity)
        #expect(product.error == -.infinity)

        var overflowing = CompensatedSum()
        overflowing.add(largest)
        overflowing.add(largest)
        #expect(overflowing.value.isNaN)
        #expect(largest + largest == .infinity)

        var infinite = CompensatedSum()
        infinite.add(1)
        infinite.add(.infinity)
        #expect(infinite.value.isNaN)

        var products = CompensatedSum()
        products.addProduct(1e200, 1e200)
        #expect(products.value.isNaN)
        #expect(1e200 * 1e200 == .infinity)
    }

    /// The file says a finite sum can have no error at the very top of the range. The exact
    /// sum, the largest double less 3·2^970, is halfway between two doubles and rounds up by
    /// 2^970; with the first operand taken back out, that is the largest double and 2^970,
    /// which rounds to infinity.
    @Test func atTheTopOfTheRangeAFiniteSumCanHaveNoError() {
        let largest = Self.largest
        let (sum, error) = twoSum(-3 * 0x1p970, largest)
        #expect(sum == largest - 0x1p971)
        #expect(error.isNaN)

        let otherOrder = twoSum(largest, -3 * 0x1p970)
        #expect(otherOrder.sum == largest - 0x1p971)
        #expect(otherOrder.error == -0x1p970)
    }

    // MARK: After the review of the step (handoff/review-stb04-5/report.md)

    /// Finding 1: every rounding error the tests above hand to the sum is positive or zero.
    @Test func aNegativeRoundingErrorKeepsItsSign() {
        // 1e16 − 1 rounds to 1e16: the addition rounds away −1.
        var sum = CompensatedSum()
        var plain = 0.0
        for term in [1e16, -1, -1e16] {
            sum.add(term)
            plain += term
        }
        #expect(sum.value == -1)
        #expect(plain == 0)

        // −(1e8 + 1)² + (1e16 + 2e8) = −1: the first product rounds away −1.
        var products = CompensatedSum()
        var plainProducts = 0.0
        for (a, b) in zip([1e8 + 1, 1e16 + 2e8], [-(1e8 + 1), 1]) {
            products.addProduct(a, b)
            plainProducts += a * b
        }
        #expect(products.value == -1)
        #expect(plainProducts == 0)
    }

    /// Finding 2: the file says a product with a factor of zero leaves nothing out, beside a
    /// finite factor; beside an infinite one there is no number.
    @Test func aFactorOfZeroLeavesNothingOut() {
        for other in [5, -1e300, 0x1p-1074, Self.largest] {
            let left = twoProduct(0, other)
            #expect(left.product == 0, "\(other)")
            #expect(left.error == 0, "\(other)")
            let right = twoProduct(other, 0)
            #expect(right.product == 0, "\(other)")
            #expect(right.error == 0, "\(other)")
        }
        let infinite = twoProduct(0, .infinity)
        #expect(infinite.product.isNaN)
        #expect(infinite.error.isNaN)

        var sum = CompensatedSum()
        sum.add(3)
        sum.addProduct(0, 1e300)
        sum.addProduct(-7, 0)
        #expect(sum.value == 3)
    }

    /// Finding 3: below the floor the error is the amount rounded, and not only where that is
    /// zero. For u = 1 + 2^-52 and v = 1 + 3·2^-52, u·v = 1 + 2^-50 + 3·2^-104.
    @Test func belowTheFloorTheErrorIsTheAmountRounded() {
        let u = 1 + Double.ulpOfOne
        let v = 1 + 3 * Double.ulpOfOne
        #expect(twoProduct(u, v).error == 3 * 0x1p-104)

        // Under the floor the amount can still be a double, 3·2^-1073, and comes back whole.
        let whole = twoProduct(u * 0x1p-485, v * 0x1p-484)
        #expect(whole.product == (1 + 4 * Double.ulpOfOne) * 0x1p-969)
        #expect(whole.error == 3 * 0x1p-1073)

        // Two sizes down it is 3·2^-1075, halfway between two doubles: 2^-1073 comes back.
        let rounded = twoProduct(u * 0x1p-486, v * 0x1p-485)
        #expect(rounded.product == (1 + 4 * Double.ulpOfOne) * 0x1p-971)
        #expect(rounded.error == 0x1p-1073)
    }

    /// Finding 4: the file says the floor is on the safe side, that 2^-969 would do, and that a
    /// smaller product can be exact. With every digit set, (2 − 2^-52)² = 4 − 2^-50 + 2^-104.
    @Test func theFloorIsOnTheSafeSide() {
        let ones = 2 - Double.ulpOfOne
        // Under 2^-968 and not under 2^-969: what is rounded away is the smallest double.
        let under = twoProduct(ones * 0x1p-485, ones * 0x1p-485)
        #expect(under.product == (2 - 2 * Double.ulpOfOne) * 0x1p-969)
        #expect(under.product < 0x1p-968)
        #expect(under.error == 0x1p-1074)

        // One size down, under 2^-969: 2^-1075 is no double, and nothing comes back.
        let lost = twoProduct(ones * 0x1p-486, ones * 0x1p-485)
        #expect(lost.product == (2 - 2 * Double.ulpOfOne) * 0x1p-970)
        #expect(lost.product < 0x1p-969)
        #expect(lost.error == 0)

        // Far under the floor a product of two powers of two rounds nothing away.
        let power = twoProduct(0x1p-500, 0x1p-500)
        #expect(power.product == 0x1p-1000)
        #expect(power.error == 0)
    }

    /// Finding 5: the file says the sum can be no number over finite terms whose plain sum is
    /// finite, where `twoSum` has no error (`atTheTopOfTheRangeAFiniteSumCanHaveNoError`).
    @Test func aSumCanBeNoNumberWhereAPlainLoopHasOne() {
        let largest = Self.largest
        var sum = CompensatedSum()
        var plain = 0.0
        for term in [-3 * 0x1p970, largest] {
            sum.add(term)
            plain += term
        }
        #expect(sum.value.isNaN)
        #expect(plain == largest - 0x1p971)

        var otherOrder = CompensatedSum()
        for term in [largest, -3 * 0x1p970] { otherOrder.add(term) }
        #expect(otherOrder.value == largest - 0x1p971)
    }

    /// Finding 5: the file says a plain loop has no number either for a term that is not a
    /// number and for the two infinities together.
    @Test func whereAPlainLoopHasNoNumberTheSumHasNoneEither() {
        for terms in [[1, Double.nan, 2], [Double.infinity, -Double.infinity]] {
            var sum = CompensatedSum()
            var plain = 0.0
            for term in terms {
                sum.add(term)
                plain += term
            }
            #expect(sum.value.isNaN, "\(terms)")
            #expect(plain.isNaN, "\(terms)")
        }
    }

    /// Finding 6: the file says its sum of products is the paper's Dot2 but for the order in
    /// which the two errors of a step reach the low part, and that some results differ in the
    /// last digit. The paper's order, written out with the file's two transformations.
    @Test func theSumOfProductsIsNotThePapersDot2ToTheLetter() {
        let xs = [-0x1.1a26f88742522p+0, -0x1.5675f6a68a3a0p+0, -0x1.a16fcd4758f59p+11]
        let ys = [-0x1.7abec53d1828ep+11, 0x1.ccb573d4948bep-25, 0x1.0p+0]

        var ours = CompensatedSum()
        var high = 0.0
        var low = 0.0
        for (x, y) in zip(xs, ys) {
            ours.addProduct(x, y)
            let (product, productError) = twoProduct(x, y)
            let (sum, sumError) = twoSum(high, product)
            high = sum
            low += sumError + productError
        }
        let papers = high + low
        #expect(ours.value != papers)
        #expect(ours.value == papers.nextUp)
    }
}
