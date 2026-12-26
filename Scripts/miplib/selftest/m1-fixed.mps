* m1-fixed.mps: m1.mps in the fixed layout (fields at columns 2, 5, 15, 25, 40 and 50), for
* Scripts/miplib/selftest-check.sh (SPECIFICATION-v0.2, row DEF-04.5).
NAME          m1
OBJSENSE
    MIN
ROWS
 N  cost
 L  c1
 G  c2
 E  c3
COLUMNS
    M1        'MARKER'                 'INTORG'
    x1        cost                 1   c1                   1
    x1        c3                   1
    x2        cost                 2   c2                   1
    x2        c3                -0.3
    M2        'MARKER'                 'INTEND'
    y1        cost                10   c1                   1
    y1        c3                   1
    y2        cost                20   c1                  -1
    y2        c2                   1   c3                   1
ENDATA
