* m1.mps: written by hand for the self-test of check_solution.py (SPECIFICATION-v0.2, row
* DEF-04.1). Free layout. 3 rows, 4 columns (x1 and x2 integer: between the markers, and with
* no BOUNDS line), 9 entries in the rows; the objective row is `cost`.
NAME m1
OBJSENSE
    MIN
ROWS
 N  cost
 L  c1    $ a comment in field 3
 G  c2
 E  c3
COLUMNS
    M1  'MARKER'  'INTORG'
    x1  cost  1     c1  1
    x1  c3    1
    x2  cost  2     c2  1
    x2  c3    -0.3
    M2  'MARKER'  'INTEND'
    y1  cost  10    c1  1
    y1  c3    1     $ a comment in field 5
    y2  cost  20    c1  -1
    y2  c2    1     c3  1
ENDATA
