* m3-fixed.mps: m3.mps in the fixed layout (fields at columns 2, 5, 15, 25, 40 and 50), for
* Scripts/miplib/selftest-check.sh (row DEF-04.5). The set name of three BOUNDS lines is blank.
NAME          m3
ROWS
 N  cost
 L  c1
COLUMNS
    up        cost                 1   c1                   1
    lo        cost                 1   c1                   1
    fx        cost                 1   c1                   1
    fr        cost                 1   c1                   1
    mi        cost                 1   c1                   1
    pl        cost                 1   c1                   1
    bv        cost                 1   c1                   1
    li        cost                 1   c1                   1
    ui        cost                 1   c1                   1
RHS
    rhs       c1                 100
BOUNDS
 UP           up                  -4
 LO bnd       lo                 1.5
 FX bnd       fx                 2.5
 UP bnd       fr                   8
 FR           fr
 MI bnd       mi
 UP bnd       mi                   9
 LO bnd       pl                   2
 UP bnd       pl                   9
 PL bnd       pl
 BV           bv
 LI bnd       li                  -3
 UI bnd       ui                   7
ENDATA
