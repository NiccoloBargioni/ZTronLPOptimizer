* Golden file of group IO-02 (specification section 9.3): an indicator constraint.
*
*   minimize   x + y - 3 z
*   cap:       x + 2 y <= 6     must hold when z = 1  (IF cap z 1)
*   need:      x +   y >= 2
*   0 <= x <= 5,  0 <= y <= 5,  z binary
*
* The reader rewrites cap as a big-M row. The M by hand: over the bounds x + 2 y is at
* most 5 + 2 * 5 = 15, so M = 15 - 6 = 9, and the row is read as
*   cap:       x + 2 y + 9 z <= 15                     (b + M = 6 + 9)
* With z = 0 it holds for every x and y in the bounds; with z = 1 it is x + 2 y <= 6.
NAME          INDICATOR
ROWS
 N  COST
 L  cap
 G  need
COLUMNS
    x         COST      1              cap       1
    x         need      1
    y         COST      1              cap       2
    y         need      1
    MARKER1   'MARKER'                 'INTORG'
    z         COST      -3
    MARKER2   'MARKER'                 'INTEND'
RHS
    RHS       cap       6              need      2
BOUNDS
 UP BND       x         5
 UP BND       y         5
 BV BND       z
INDICATORS
 IF cap       z         1
ENDATA
