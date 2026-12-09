# tau = 0 requeue strictness (D-I) under D-O: find rl with implied lower exactly 2 (x >= rl,
# integer x in [-9, 9]) and ru with implied upper exactly -2, as the test's bisection does.
import sys, math
sys.dont_write_bytecode = True
sys.path.insert(0, '.')
import emu
A = emu.A
INF = math.inf
def implied(side, lower_side):
    if lower_side:
        return emu.implied([1.0], [True], [-9.0], [9.0], side, INF, 0.0, 0)[0]
    return emu.implied([1.0], [True], [-9.0], [9.0], -INF, side, 0.0, 0)[1]
for lower_side in (True, False):
    target = 2.0 if lower_side else -2.0
    lo, hi = target - 1e-5, target + 1e-5
    while math.nextafter(lo, INF) < hi:
        mid = lo + (hi - lo) / 2
        if mid <= lo or mid >= hi: break
        v = implied(mid, lower_side)
        if (v >= target) if lower_side else (v > target): hi = mid
        else: lo = mid
    side = hi if lower_side else lo
    print("lower" if lower_side else "upper", repr(side), implied(side, lower_side), implied(side, lower_side) == target)
    lp = A.Problem.one_row([1.0], side if lower_side else -INF, INF if lower_side else side, [-9.0], [9.0], [0])
    p = A.drained(lp, tolerances=A.Tolerances(0.0, 1e-6), rule="second", activity="swift", allowance="running", rounding="swift")
    p.tighten(0); print("   tighten", p.lower, p.upper, p.queue.rows)
lp = A.Problem.one_row([1.0], 0.0, INF, [-5.0], [5.0], [0])
p = A.drained(lp, tolerances=A.Tolerances(0.0, 1e-6), rule="second", activity="swift", allowance="running", rounding="swift")
print("x >= 0 implied", p.implied_bounds(0, 0), p.implied_bounds(0, 0)[0] / emu.TINY); p.tighten(0); print("   ", p.lower, math.copysign(1, p.lower[0]), p.queue.rows)
