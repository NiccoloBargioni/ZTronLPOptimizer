\ The chain of the follow-up to finding 1 of the closing review of PRE-08 (2026-12-24):
\ x + y <= 1000 + 9e-11, w <= 1000 y, v <= 1e9 w, min -v. Exact optimum -90.04 (y = 9.004e-11 as a double).
Minimize
 obj: - v
Subject To
 r0: x + y <= 1000.00000000009
 r1: 1000 y - w >= 0
 r2: 1000000000 w - v >= 0
Bounds
 1000 <= x <= 2000
 0 <= y <= 1
 0 <= w <= 1
 0 <= v <= 100
End
