NAME          FIXEDCHARGE4
ROWS
 N  COST
 G  DEMAND
 L  VUB1
 L  VUB2
 L  VUB3
 L  VUB4
COLUMNS
    X1        DEMAND    1.0   VUB1      1.0
    X2        DEMAND    1.0   VUB2      1.0
    X3        DEMAND    1.0   VUB3      1.0
    X4        DEMAND    1.0   VUB4      1.0
    MARKER    'MARKER'  'INTORG'
    Y1        COST      1.0   VUB1      -2.0
    Y2        COST      1.0   VUB2      -2.0
    Y3        COST      1.0   VUB3      -2.0
    Y4        COST      1.0   VUB4      -2.0
    MARKER    'MARKER'  'INTEND'
RHS
    RHS       DEMAND    5.0
BOUNDS
 UP BND       Y1        1.0
 UP BND       Y2        1.0
 UP BND       Y3        1.0
 UP BND       Y4        1.0
ENDATA
