* m3.mps: written by hand for the self-test of check_solution.py (SPECIFICATION-v0.2, row
* DEF-04.3). Free layout. One column per bound type: UP (below zero and the first bound line
* of its column, so the lower bound 0 goes too), LO, FX, FR (after UP 8, which it removes), MI
* (then UP 9), PL (after LO 2 and UP 9: it removes the 9 and leaves the 2), BV, LI, UI; with a
* set name and without one. The nine intervals are in m3.expected.
NAME m3
ROWS
 N  cost
 L  c1
COLUMNS
    up  cost  1  c1  1
    lo  cost  1  c1  1
    fx  cost  1  c1  1
    fr  cost  1  c1  1
    mi  cost  1  c1  1
    pl  cost  1  c1  1
    bv  cost  1  c1  1
    li  cost  1  c1  1
    ui  cost  1  c1  1
RHS
    rhs  c1  100
BOUNDS
 UP bnd up -4
 LO bnd lo 1.5
 FX bnd fx 2.5
 UP bnd fr 8
 FR fr
 MI bnd mi
 UP mi 9
 LO bnd pl 2
 UP bnd pl 9
 PL bnd pl
 BV bnd bv
 LI bnd li -3
 UI bnd ui 7     $ a comment after a full bound
ENDATA
