* m2.mps: written by hand for the self-test of check_solution.py (SPECIFICATION-v0.2, row
* DEF-04.2). Free layout, OBJSENSE on one line. A G, an L and an E row with a range of each
* sign, a range on the objective row (which does nothing) and the objective's constant 5
* (the right-hand side -5 of the objective row). The six intervals and the constant are in
* m2.expected; those of e1 (2.6 and 0.7) are values that no double holds. The last RHS line has
* no set name.
NAME m2
OBJSENSE MAX
ROWS
 N  profit
 G  g1
 G  g2
 L  l1
 L  l2
 E  e1
 E  e2
COLUMNS
    x  profit  3     g1  1
    x  l1      4     e1  1.5
    y  profit  -1.5  g2  1
    y  l2      4     e2  0.4
RHS
    rhs  profit  -5   g1  1
    rhs  g2      4    l1  10
    rhs  l2      20   e1  2.6
    e2   2.5
RANGES
    rng  profit  9    g1  2
    rng  g2      -2   l1  3
    rng  l2      -3   e1  0.7    $ a comment after two pairs
    rng  e2      -0.75
ENDATA
