"""Conforming variants of the second build (sound, spec-literal), applied to clone c3."""
import sys
C3 = "/private/tmp/claude-501/s/998976848963/scratchpad/prp01/clones/c3/Sources/ZTronLPCore/Model/"
V = {
 # V1: magnitude part as RU(gamma*S) + RU(3r*S), summed upward after the tau part (order tau, gamma, 3r).
 "V1": ("Propagation.swift",
  """            let relative = Rounded.sum(
                Rounded.product(tauFactor, continuous, up: true), Rounded.product(magnitudeFactor, magnitude, up: true),
                up: true)""",
  """            let g = LinearPropagator.gamma(storedEntries: Int(absolute / Double.leastNonzeroMagnitude) - 3)
            let relative = Rounded.sum(
                Rounded.sum(Rounded.product(tauFactor, continuous, up: true), Rounded.product(g, magnitude, up: true), up: true),
                Rounded.product(LinearPropagator.threeRoundoff, magnitude, up: true), up: true)"""),
 # V2: a product with coefficient +-1 is the bound itself, exact: no underflow allowance.
 "V2": ("RowActivity.swift",
  "if Swift.abs(product) < smallestExactProduct && a != 0 && bound != 0 {",
  "if Swift.abs(product) < smallestExactProduct && a != 0 && bound != 0 && Swift.abs(a) != 1 {"),
 # V3: E' of each entry taken in one pass (the reference value, no D-L excess); O(n^2).
 "V3": ("Propagation.swift",
  """                allowanceAtMinimum: sums.allowance(
                    atMinimum: true, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),
                allowanceAtMaximum: sums.allowance(
                    atMinimum: false, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),""",
  """                allowanceAtMinimum: allowanceSums(row: row, without: entry).allowance(atMinimum: true),
                allowanceAtMaximum: allowanceSums(row: row, without: entry).allowance(atMinimum: false),"""),
  # V4: the allowance sums taken over the row's entries in reverse order.
 "V4": ("Propagation.swift",
  "        for entry in entries where entry != excluded {\n            let a = lp.aT.values[entry]\n            if a == 0 { continue }",
  "        for entry in entries.reversed() where entry != excluded {\n            let a = lp.aT.values[entry]\n            if a == 0 { continue }"),
}
name = sys.argv[1]
f, old, new = V[name]
p = C3 + f
s = open(p).read()
assert s.count(old) == 1, (name, s.count(old))
open(p, "w").write(s.replace(old, new))
print("applied", name, "to", f)
