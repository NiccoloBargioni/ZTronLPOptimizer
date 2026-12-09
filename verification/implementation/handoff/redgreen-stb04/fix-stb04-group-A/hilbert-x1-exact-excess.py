# How far x = 1 misses each row of the Hilbert models of NonConvergenceTests (orders 6 and 7),
# measured exactly. The generator (InstanceGenerator.hilbert) stores a_ij = 1/(i+j+1) rounded to
# double and b_i as the plain sum of the row in column order; this script rebuilds both the same
# way and compares b_i with the exact sum of the stored a_ij (Fractions), against the row's
# rounding floor 4*ulp(sum_j |a_ij * 1|) (CompiledLP.roundingFloors). Run: python3 -I <this file>
from fractions import Fraction
import math

for n in (6, 7):
    worst = 0.0
    worst_reported = 0.0
    for i in range(n):
        row = [1 / float(i + j + 1) for j in range(n)]
        b = 0.0
        for v in row:
            b += v                       # the generator's plain column-order sum
        exact = sum(Fraction(v) for v in row)
        excess = abs(float(exact - Fraction(b)))
        # what the compensated measure reports: the activity rounded once, then minus b
        reported = abs(float(exact) - b)
        floor = 4 * math.ulp(sum(abs(v) for v in row))
        worst = max(worst, excess)
        worst_reported = max(worst_reported, reported)
        print(f"order {n}, row {i}: b = {b!r}, exact excess of x = 1: {excess!r}, as the measure reports it: {reported!r}, floor {floor!r}, under the floor: {reported <= floor}")
    print(f"order {n}: largest exact excess {worst!r}, largest reported {worst_reported!r}")
