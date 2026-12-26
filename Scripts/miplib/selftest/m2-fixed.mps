* m2-fixed.mps: m2.mps in the fixed layout (fields at columns 2, 5, 15, 25, 40 and 50), for
* Scripts/miplib/selftest-check.sh (row DEF-04.5). OBJSENSE on two lines; the RHS set name is blank.
NAME          m2
OBJSENSE
    MAX
ROWS
 N  profit
 G  g1
 G  g2
 L  l1
 L  l2
 E  e1
 E  e2
COLUMNS
    x         profit               3   g1                   1
    x         l1                   4   e1                 1.5
    y         profit            -1.5   g2                   1
    y         l2                   4   e2                 0.4
RHS
              profit              -5   g1                   1
              g2                   4   l1                  10
              l2                  20   e1                 2.6
              e2                 2.5
RANGES
    rng       profit               9   g1                   2
    rng       g2                  -2   l1                   3
    rng       l2                  -3   e1                 0.7
    rng       e2               -0.75
ENDATA
