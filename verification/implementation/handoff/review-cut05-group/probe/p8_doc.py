# The example in the doc comment of Tableau.row(ofBasicColumn:) (new/Tableau.swift l.472-473), with the
# correctly rounded row of the inverse (the package's LU could not be run): entry, bound, exact entry.
from fractions import Fraction as F
b = 1 + 1e-4
det = F(b) - 1
rho = (float(F(b) / det), float(F(-1) / det))
col = (1e6, 1000100.0000000006)
p0, p1 = rho[0] * col[0], rho[1] * col[1]
entry = p0 + p1
bound = 2 * 2.0 ** -52 * (abs(p0) + abs(p1)) + 2 * 5e-324
exact = F(rho[0]) * F(col[0]) + F(rho[1]) * F(col[1])
print("rho", rho, "entry", entry, "bound", bound, "exact entry for this rho", float(exact), "entry of the exact inverse", float((F(b) * F(col[0]) - F(col[1])) / det))
