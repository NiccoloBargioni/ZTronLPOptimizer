* m4-two-sets.mps: written by hand for the self-test of check_solution.py (row DEF-04.5): two
* sets of bounds, of which a solver takes one (the second starts on line 15). Exit 2, and the
* message names the line: neither the first set alone nor the second over it.
NAME m4-two-sets
ROWS
 N  cost
 L  c1
COLUMNS
    x  cost  1  c1  1
RHS
    rhs  c1  10
BOUNDS
 UP bnd x 5
* the next line belongs to another set
 UP other x 2
ENDATA
