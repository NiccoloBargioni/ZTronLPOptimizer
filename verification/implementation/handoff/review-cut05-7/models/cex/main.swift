let g = Double.greatestFiniteMagnitude
let a = 0x1.8p971
print("a + (-g) =", a + (-g), " finite:", (a + (-g)).isFinite)
print("measuredDot([0x1.8p971, -greatest], [1, 1]) =", measuredDot([a, -g], [1, 1]))
print("measuredDot([-greatest, 0x1.8p971], [1, 1]) =", measuredDot([-g, a], [1, 1]))
print("renormalized(high: 0x1.8p971, low: -greatest, error: 0) =", renormalized(high: a, low: -g, error: 0))
print("sumRemainder(0x1.8p971, -greatest) =", sumRemainder(a, -g, sum: a + (-g)))
