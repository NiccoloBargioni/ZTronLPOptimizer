* m4.mps: written by hand for the self-test of check_solution.py (SPECIFICATION-v0.2, row
* DEF-04.5). Free layout. Two N rows: the first is the objective, the second is dropped with its
* entries and its right-hand side. The coefficient 1D3 is a thousand, its exponent written with
* a D. The row `big` has the side 1000000 and the column `a` the bounds [1, 1000]: what a value or
* an activity may miss them by is relative to that side and to that bound, and to nothing else.
NAME m4
ROWS
 N  cost
 N  other
 G  big
COLUMNS
    a  cost  1        other  7
    a  big   1D3
    b  cost  -2       other  5
    b  big   1
RHS
    rhs  big  1000000  other  3
BOUNDS
 LO bnd a 1
 UP bnd a 1000
 FR bnd b
ENDATA
