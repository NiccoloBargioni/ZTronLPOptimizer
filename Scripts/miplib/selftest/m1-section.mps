* m1-section.mps: written by hand for the self-test of check_solution.py (SPECIFICATION-v0.2,
* row DEF-04.1): m1.mps cut to one column, with a right-hand side on line 13 that starts in its
* first character, after a set named RHS. Exit 2 and the line: not a section line with the 5 lost.
NAME m1-section
ROWS
 N  cost
 G  c2
COLUMNS
    y2  cost  20  c2  1
RHS
    set  cost  0
* the next line is one of data and not one of a section
RHS  c2  5
ENDATA
