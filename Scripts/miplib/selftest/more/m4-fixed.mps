* m4-fixed.mps: m4.mps in the fixed layout (fields at columns 2, 5, 15, 25, 40 and 50), for
* Scripts/miplib/selftest-check.sh (row DEF-04.5). The set name of one BOUNDS line is blank.
NAME          m4
ROWS
 N  cost
 N  other
 G  big
COLUMNS
    a         cost                 1   other                7
    a         big                1D3
    b         cost                -2   other                5
    b         big                  1
RHS
    rhs       big            1000000   other                3
BOUNDS
 LO bnd       a                    1
 UP bnd       a                 1000
 FR           b
ENDATA
