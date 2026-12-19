let ulp = Double.ulpOfOne, tiny = Double.leastNonzeroMagnitude
func show(_ s: String, _ r: (value: Double, low: Double, error: Double)) { print(s, r.value.debugDescription, r.low.debugDescription, r.error.debugDescription) }
show("A [1,2^-60,-2^-120].[1,1,1]  expect (1, 2^-60, 2^-120):", measuredDot([1, 0x1p-60, -0x1p-120], [1, 1, 1]))
show("B [2^60,1+ulp].[1,-(1+ulp)] expect (2^60, -(1+2ulp), 2^-104):", measuredDot([0x1p60, 1 + ulp], [1, -(1 + ulp)]))
show("C [2^-60,1].[1,1]           expect (1, 2^-60, 0):", measuredDot([0x1p-60, 1], [1, 1]))
let y = (1 + 0x1p-27) * 0x1p-969
show("D [1+2^-27].[(1+2^-27)2^-969] expect (p, 2^-1023, tiny):", measuredDot([1 + 0x1p-27], [y]))
print("   p =", ((1 + 0x1p-27) * y).debugDescription, "  2^-1023 =", (0x1p-1023).debugDescription)
