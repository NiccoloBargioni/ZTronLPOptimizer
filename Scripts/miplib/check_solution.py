#!/usr/bin/env python3
"""The independent checker of returned points (SPECIFICATION-v0.2 §13.4, group DEF-04).

    python3 -I Scripts/miplib/check_solution.py --dump <model.mps>
    python3 -I Scripts/miplib/check_solution.py <model.mps> <point.sol>

It imports nothing from the package and shares no code with it: its own reader of MPS files,
the standard library only, and every number a `fractions.Fraction` made from its text, so
nothing here is rounded.

This is the reader (rows DEF-04.1 to DEF-04.3). A line is split into fields at blanks and
tabs, so the free layout and the fixed one read alike as long as no name holds a blank. An
empty line and a line that starts with `*` are comments. A line that starts in its first
character is a section line; every other line is data of the section it stands in. The
sections read: NAME, OBJSENSE (`MAX`, `MAXIMIZE`, `MIN` or `MINIMIZE` on the next line, or on
the section line itself), ROWS, COLUMNS with the lines `<name> 'MARKER' 'INTORG'` and
`<name> 'MARKER' 'INTEND'` around its integer columns, RHS, RANGES, BOUNDS, and ENDATA, which
every file must have. Any other section is not read: exit 2. A section line is the section's
name and nothing after it but a `$` comment (NAME takes a name, OBJSENSE a sense): a line such
as `RHS g 5`, a data line that starts in its first character after a set named RHS, is refused
(exit 2) and not passed over, and so is a NAME line after the first of the other sections
(`NAME g 5`, a set named NAME).

`$` fields: in a data line a field that starts with `$` starts a comment that runs to the end
of the line, where it stands after the type and the name of a ROWS line, after the first
field of a COLUMNS, RHS or RANGES line and is not the name of a row of the file (a row may be
named `$r`), or after the type of a BOUNDS line and is not the name of a column.

The first N row is the objective. An N row after it constrains nothing: it is dropped with its
entries. A row given twice, a column that comes back after another column, two entries of one
column in one row, an entry in a row that ROWS does not have: exit 2.

RHS and RANGES: a line is one or two pairs of a row and a number, after a set name or without
one (a line with an odd number of fields has the set name). The right-hand side of the
objective row is minus the constant of the objective. A row without a right-hand side has 0.
A range r does nothing on an N row; it makes [rhs, rhs + |r|] of a G row, [rhs - |r|, rhs] of
an L row, and of an E row [rhs, rhs + |r|] for r >= 0 and [rhs - |r|, rhs] for r < 0. A row
given twice in one of the two sections: exit 2.

Sets: a file may hold several sets of right-hand sides, of ranges and of bounds, of which a
solver takes one. Here the first name of a set that a section gives is the section's only one:
a line with another name is refused (exit 2) in RHS, in RANGES and in BOUNDS, whatever row or
column it names, and is neither read over the first set nor merged with it. A line without the
name of a set belongs to the section's set.

BOUNDS: a line is a type, a set name or none, a column, and for UP, LO, FX, LI and UI a number
(FR, MI, PL and BV take none; one that is written is not read). A column starts at [0, inf).
UP sets the upper bound, LO the lower, FX both; FR removes both, MI the lower, PL the upper;
BV makes the column integer with [0, 1]; LI and UI make it integer and set its lower or its
upper bound. `inf` and `infinity`, with a sign or without, are read where they remove a bound
(the upper bound +inf, the lower bound -inf). Every other number is taken as written: a bound
of 1e30 is the number 1e30 (the package's reader takes 1e20 and more for no bound; no point
that is checked here is that large). A UP bound below zero that is the first bound line of its
column also removes the lower bound 0 (a UI bound does not): the MPS convention that the
package's reader documents. Any other type (SC and the like), a column that COLUMNS does not
have: exit 2.
An integer column of the markers that no BOUNDS line names gets the default that the
package's reader documents, [0, 1] ("Integer columns declared between markers and given no
bound are binary"), and `--dump` prints how many there are.

`--dump` prints what was read:

    name m1
    sense min
    objective cost
    constant 0
    rows 3
    columns 4 (2 integer)
    entries 9
    integer columns without a BOUNDS line, set to [0, 1]: 2
    row c1 L (-inf, 0]
    row c2 G [0, inf)
    row c3 E [0, 0]
    column x1 [0, 1] integer
    column x2 [0, 1] integer
    column y1 [0, inf)
    column y2 [0, inf)

`rows` counts the G, L and E rows, `entries` the coefficients written in them (a written zero
is one), `integer` the integer columns (of the markers, or of a BV, LI or UI bound). Each
`row` line has the row's type and its interval, each `column` line the column's bounds;
every number is printed exactly, as an integer or as a fraction in lowest terms (`5/2`).

A point (row DEF-04.4) is a `.sol` file: the lines `# objective <value>` and `# status <text>`,
then one line `<name> <value>` per column. Any other line whose first field is `#` is a
comment, but not one whose next field is the word `objective` (or that word with `:` or `=`
behind it): with no value, or with more than the value (`# objective 5 (best)`), it is
refused, because the objective it reports would go untested. A name given twice, a value that
is not a number, a second `# objective` line: exit 2. Without a `# objective` line the point
has no reported objective.

With a model and a point the checker evaluates the point exactly and prints one JSON line:

    {"accepted": true, "reasons": [], "objective": 7, "reported": 7, "status": "feasible",
     "sense": "min", "bound": 0, "boundAt": null, "row": 0, "rowAt": null, "integrality": 0,
     "integralityAt": null, "unknownNames": 0, "firstUnknownName": null, "missingColumns": 0,
     "firstMissingColumn": null}

A point is accepted (row DEF-04.5) when no reason rejects it; `reasons` lists those that do,
in this order:

    bound           a value outside a bound of its column by more than 1e-6 * max(1, |bound|)
    row             an activity outside a side of its row by more than 1e-6 * max(1, |side|)
    integrality     an integer column's value more than 1e-6 from an integer
    objective       `objective` and `reported` more than 1e-6 * max(1, |reported|) apart
                    (not tested without a `# objective` line)
    unknown name    a name of the point that is no column of the model
    missing column  a column of the model that the point does not give

`objective` is the objective of the model at the point, its constant included; `reported` and
`status` are the point's own header lines (null without them). `bound` is the largest excess
of a value over a bound of its column, `row` the largest excess of a row's activity over a
side of its interval, `integrality` the largest distance of an integer column's value from an
integer; each is 0 where nothing is exceeded, and `boundAt`, `rowAt` and `integralityAt` name
the column or row of the largest (null at 0). `unknownNames` counts the names of the point
that are no columns of the model, `missingColumns` the columns the point does not give; a
missing column counts as 0 in the objective and the rows, and its bounds and integrality are
not tested. Every number of the line is written with every digit (`0.1`, never
`0.1000000000000000055`): each is a sum of products of decimal texts, so its expansion ends.

A number of a file (a coefficient, a bound, a value, an objective) is at most 500 characters
long and its exponent at most 500, up or down: a longer or a larger one is exit 2 with its line,
before anything is computed from it (`1e999999999` alone would fill the memory). The bounds keep
every number the checker prints, at most a sum of products of two, below 4,010 digits, under
the 4,300 at which Python stops converting; a double needs 17 digits and an exponent of 324.

Exit code: 0 for an accepted point (and for `--dump`), 1 for a rejected one, 2 for a file that
is not read or a wrong command line, with one line on stderr that names the file and the line,
and says which of the two files it is: `check_solution: the point <path> line 3: ...` for a
point that is not read (`the model ...` for a model), `check_solution: cannot open the point
<path>: ...` for one that is not there. An error that nobody expected is exit 2 too, with the
line `check_solution: internal error, ...`: 1 is the answer of a checker that judged the point.
"""
import json
import re
import sys
from fractions import Fraction

FIELD = re.compile(r"[^ \t\r\n\f\v]+")
NUMBER = re.compile(r"[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eEdD]([+-]?[0-9]+))?")
LONGEST = 500  # characters of a number that is read, and the largest exponent, in both directions
INFINITE = re.compile(r"([+-]?)(?:inf|infinity)", re.IGNORECASE)
SENSES = {"MAX": "max", "MAXIMIZE": "max", "MIN": "min", "MINIMIZE": "min"}
USAGE = "usage: check_solution.py --dump <model.mps>\n       check_solution.py <model.mps> <point.sol>"
OBJECTIVE = -1  # the key of the objective row in `Model.rhs` and `Model.ranges`
TOLERANCE = Fraction(1, 10 ** 6)  # of the acceptance: 1e-6, exactly
REASONS = ("bound", "row", "integrality", "objective", "unknown name", "missing column")


class Unreadable(Exception):
    """A file the checker does not read: exit code 2, and the message names the line."""


class Model:
    def __init__(self):
        self.name = ""
        self.sense = "min"
        self.objective = None  # the name of the first N row
        self.dropped = set()  # the names of the N rows after it
        self.rows = []  # (name, type) of the G, L and E rows, in the order of the file
        self.row_index = {}
        self.columns = []  # names, in the order of the file
        self.column_index = {}
        self.integer = set()  # the indices of the integer columns
        self.cost = {}  # column -> its coefficient in the objective row
        self.entries = []  # per column: {row: coefficient}
        self.rhs = {}  # row -> its right-hand side as written; OBJECTIVE -> the objective row's
        self.ranges = {}  # row -> its range as written; OBJECTIVE -> the objective row's, which does nothing
        self.lower = []  # per column; None is no bound
        self.upper = []
        self.bounded = set()  # the columns that a BOUNDS line names
        self.sets = {}  # RHS, RANGES or BOUNDS -> the name of its set, once a line has given one
        self.defaulted = 0  # how many integer columns of the markers got [0, 1] for want of a BOUNDS line

    def is_row(self, name):
        return name == self.objective or name in self.row_index or name in self.dropped

    def constant(self):
        """The constant of the objective: minus the right-hand side of the objective row."""
        return -self.rhs.get(OBJECTIVE, Fraction(0))

    def sides(self, i):
        """The interval (lower, upper) of row `i`; None is no bound on that side."""
        kind, b, r = self.rows[i][1], self.rhs.get(i, Fraction(0)), self.ranges.get(i)
        if kind == "G":
            return b, (None if r is None else b + abs(r))
        if kind == "L":
            return (None if r is None else b - abs(r)), b
        if r is None:
            return b, b
        return (b, b + r) if r >= 0 else (b + r, b)


_numbers = {}


def number(text, where):
    """The exact value of a decimal text such as `-0.3`, `.5`, `2.5e-3` or `1D2`. The size of the
    text and of its exponent are looked at before anything is computed from them."""
    value = _numbers.get(text)
    if value is None:
        shown = text if len(text) <= 60 else text[:40] + "..."
        match = NUMBER.fullmatch(text)
        if not match:
            raise Unreadable(f"{where}: '{shown}' is not a number")
        if len(text) > LONGEST:
            raise Unreadable(f"{where}: the number '{shown}' has {len(text)} characters, more than the {LONGEST} that are read")
        if abs(int(match.group(1) or 0)) > LONGEST:
            raise Unreadable(f"{where}: the exponent of '{shown}' is beyond the {LONGEST} that is read")
        value = _numbers[text] = Fraction(text.replace("d", "e").replace("D", "e"))
    return value


def without_comment(fields, first, is_name):
    """`fields` cut before its first field, from position `first` on, that starts with `$`
    and is not a name by `is_name`."""
    for k in range(first, len(fields)):
        if fields[k].startswith("$") and not is_name(fields[k]):
            return fields[:k]
    return fields


def sense(text, where):
    if text.upper() not in SENSES:
        raise Unreadable(f"{where}: '{text}' is not a sense (MAX, MAXIMIZE, MIN or MINIMIZE)")
    return SENSES[text.upper()]


def read_row(m, fields, where):
    """One ROWS line: a type and a name."""
    if len(fields) != 2 or fields[0].upper() not in ("N", "G", "L", "E"):
        raise Unreadable(f"{where}: a ROWS line is a type (N, G, L or E) and a name")
    kind, name = fields[0].upper(), fields[1]
    if m.is_row(name):
        raise Unreadable(f"{where}: the row {name} is given twice")
    if kind != "N":
        m.row_index[name] = len(m.rows)
        m.rows.append((name, kind))
    elif m.objective is None:
        m.objective = name
    else:
        m.dropped.add(name)


def read_column(m, fields, integer, where):
    """One COLUMNS line: a column and one or two pairs of a row and a number."""
    if len(fields) not in (3, 5):
        raise Unreadable(f"{where}: a COLUMNS line is a column and one or two pairs of a row and a number")
    name = fields[0]
    j = m.column_index.get(name)
    if j is None:
        j = m.column_index[name] = len(m.columns)
        m.columns.append(name)
        m.entries.append({})
        m.lower.append(Fraction(0))
        m.upper.append(None)
        if integer:
            m.integer.add(j)
    elif j != len(m.columns) - 1:
        raise Unreadable(f"{where}: the column {name} comes back after another column")
    for k in range(1, len(fields), 2):
        row, value = fields[k], number(fields[k + 1], where)
        if row == m.objective:
            target, key = m.cost, j
        elif row in m.row_index:
            target, key = m.entries[j], m.row_index[row]
        elif row in m.dropped:
            continue
        else:
            raise Unreadable(f"{where}: the row {row} is not in ROWS")
        if key in target:
            raise Unreadable(f"{where}: the column {name} has two entries in the row {row}")
        target[key] = value


def one_set(m, section, name, where):
    """Refuses the set `name` (None for a line without the name of a set) when another set of
    `section` has been read: one of them is meant, and nothing here says which."""
    if name is not None and m.sets.setdefault(section, name) != name:
        raise Unreadable(f"{where}: a second set in {section}: {name} after {m.sets[section]}")


def read_side(m, section, fields, where):
    """One RHS or RANGES line: one or two pairs of a row and a number, after a set name or
    without one."""
    given = fields[0] if len(fields) % 2 == 1 else None
    if len(fields) % 2 == 1:
        fields = fields[1:]  # the set name
    if len(fields) not in (2, 4):
        raise Unreadable(f"{where}: a {section} line is one or two pairs of a row and a number, with or without a set name")
    target = m.rhs if section == "RHS" else m.ranges
    for k in range(0, len(fields), 2):
        row, value = fields[k], number(fields[k + 1], where)
        if row in m.dropped:
            continue
        if not m.is_row(row):
            raise Unreadable(f"{where}: the row {row} is not in ROWS")
        key = m.row_index.get(row, OBJECTIVE)
        if key in target:
            raise Unreadable(f"{where}: the row {row} is given twice in {section}")
        target[key] = value
    one_set(m, section, given, where)


def bound(text, side, where):
    """The number of an upper bound (`side` +1) or a lower one (-1); None for an infinity on
    that side."""
    match = INFINITE.fullmatch(text)
    if not match:
        return number(text, where)
    if (match.group(1) == "-") != (side < 0):
        raise Unreadable(f"{where}: the bound {text} is infinite on the wrong side")
    return None


def read_bound(m, fields, where):
    """One BOUNDS line: a type, a set name or none, a column, and for UP, LO, FX, LI and UI a
    number."""
    kind = fields[0].upper()
    if kind in ("UP", "LO", "FX", "LI", "UI"):
        if len(fields) not in (3, 4):
            raise Unreadable(f"{where}: a {kind} bound is a column and a number, after a set name or without one")
        column, text = fields[-2], fields[-1]
        given = fields[1] if len(fields) == 4 else None
    elif kind in ("FR", "MI", "PL", "BV"):
        if not 2 <= len(fields) <= 4:
            raise Unreadable(f"{where}: a {kind} bound is a column, after a set name or without one")
        # `type column`, `type set column`, `type column number` or `type set column number`
        third_is_column = len(fields) == 4 or (len(fields) == 3 and fields[2] in m.column_index)
        column = fields[2] if third_is_column else fields[1]
        given = fields[1] if third_is_column else None
    else:
        raise Unreadable(f"{where}: the bound type {fields[0]} is not read")
    j = m.column_index.get(column)
    if j is None:
        raise Unreadable(f"{where}: the column {column} is not in COLUMNS")
    one_set(m, "BOUNDS", given, where)
    first = j not in m.bounded
    m.bounded.add(j)
    if kind in ("BV", "LI", "UI"):
        m.integer.add(j)
    if kind in ("UP", "UI"):
        m.upper[j] = bound(text, +1, where)
        if kind == "UP" and first and m.upper[j] is not None and m.upper[j] < 0:
            m.lower[j] = None
    elif kind in ("LO", "LI"):
        m.lower[j] = bound(text, -1, where)
    elif kind == "FX":
        m.lower[j] = m.upper[j] = number(text, where)
    elif kind == "FR":
        m.lower[j] = m.upper[j] = None
    elif kind == "MI":
        m.lower[j] = None
    elif kind == "PL":
        m.upper[j] = None
    else:
        m.lower[j], m.upper[j] = Fraction(0), Fraction(1)


def read_model(path):
    """The model of the MPS file at `path`. Raises Unreadable, or OSError for a file that cannot be opened."""
    m = Model()
    section = None
    integer = False  # between 'INTORG' and 'INTEND'
    ended = False
    with open(path, encoding="utf-8", errors="surrogateescape") as f:
        for n, line in enumerate(f, 1):
            where = f"{path} line {n}"
            fields = FIELD.findall(line)
            if not fields or line[0] == "*":
                continue
            if line[0] not in " \t":
                before, section = section, fields[0].upper()
                if section == "NAME":
                    if before not in (None, "NAME", "OBJSENSE"):
                        raise Unreadable(f"{where}: a NAME line after the section {before}")
                    m.name = " ".join(fields[1:])
                    continue
                fields = without_comment(fields, 1, lambda name: m.is_row(name) or name in m.column_index)
                if section == "OBJSENSE":
                    if len(fields) > 1:
                        m.sense = sense(fields[1], where)
                elif section not in ("ROWS", "COLUMNS", "RHS", "RANGES", "BOUNDS", "ENDATA"):
                    raise Unreadable(f"{where}: the section {fields[0]} is not read")
                further = fields[2:] if section == "OBJSENSE" else fields[1:]
                if further:
                    raise Unreadable(f"{where}: '{further[0]}' after the name of the section {section}: "
                                     "a line of data starts with a blank")
                if section == "ENDATA":
                    ended = True
                    break
            elif section == "OBJSENSE":
                m.sense = sense(fields[0], where)
            elif section == "ROWS":
                read_row(m, without_comment(fields, 2, lambda name: False), where)
            elif section == "COLUMNS":
                fields = without_comment(fields, 1, m.is_row)
                if len(fields) >= 3 and fields[1].upper() == "'MARKER'":
                    if fields[2].upper() not in ("'INTORG'", "'INTEND'"):
                        raise Unreadable(f"{where}: the marker {fields[2]} is not 'INTORG' or 'INTEND'")
                    integer = fields[2].upper() == "'INTORG'"
                else:
                    read_column(m, fields, integer, where)
            elif section in ("RHS", "RANGES"):
                read_side(m, section, without_comment(fields, 1, m.is_row), where)
            elif section == "BOUNDS":
                read_bound(m, without_comment(fields, 1, lambda name: name in m.column_index), where)
            else:
                raise Unreadable(f"{where}: a data line outside the sections that have data")
    if not ended:
        raise Unreadable(f"{path}: the file ends without ENDATA")
    for j in m.integer - m.bounded:  # of the markers: BV, LI and UI are bound lines
        m.upper[j] = Fraction(1)
        m.defaulted += 1
    return m


def interval(lower, upper):
    """`[1, 3]`, `(-inf, 10]`, `[5/2, inf)`: an end that is None is no bound."""
    return ("(-inf" if lower is None else f"[{lower}") + ", " + ("inf)" if upper is None else f"{upper}]")


def dump(m):
    print(f"name {m.name}")
    print(f"sense {m.sense}")
    print(f"objective {m.objective if m.objective is not None else '(no N row)'}")
    print(f"constant {m.constant()}")
    print(f"rows {len(m.rows)}")
    print(f"columns {len(m.columns)} ({len(m.integer)} integer)")
    print(f"entries {sum(len(e) for e in m.entries)}")
    print(f"integer columns without a BOUNDS line, set to [0, 1]: {m.defaulted}")
    for i, (name, kind) in enumerate(m.rows):
        print(f"row {name} {kind} {interval(*m.sides(i))}")
    for j, name in enumerate(m.columns):
        print(f"column {name} {interval(m.lower[j], m.upper[j])}" + (" integer" if j in m.integer else ""))


def read_point(path):
    """The point of the `.sol` file at `path`: (the value of its `# objective` line or None,
    the text of its `# status` line or None, {name: value}). Raises Unreadable or OSError."""
    reported, status, values = None, None, {}
    with open(path, encoding="utf-8", errors="surrogateescape") as f:
        for n, line in enumerate(f, 1):
            where = f"{path} line {n}"
            fields = FIELD.findall(line)
            if not fields:
                continue
            if fields[0] == "#":
                if len(fields) > 1 and fields[1].rstrip(":=") == "objective":
                    if len(fields) != 3 or fields[1] != "objective":
                        raise Unreadable(f"{where}: the line of the reported objective is `# objective <value>` and nothing else")
                    if reported is not None:
                        raise Unreadable(f"{where}: a second `# objective` line")
                    reported = number(fields[2], where)
                elif len(fields) >= 3 and fields[1] == "status":
                    status = " ".join(fields[2:])
                continue
            if len(fields) != 2:
                raise Unreadable(f"{where}: a line of a point is a name and a value")
            if fields[0] in values:
                raise Unreadable(f"{where}: {fields[0]} is given twice")
            values[fields[0]] = number(fields[1], where)
    return reported, status, values


def excess(value, lower, upper):
    """How far `value` lies outside [lower, upper]: 0 inside; None is no bound."""
    below = lower - value if lower is not None else Fraction(0)
    above = value - upper if upper is not None else Fraction(0)
    return max(below, above, Fraction(0))


def beyond(value, lower, upper):
    """Whether `value` lies outside [lower, upper] by more than TOLERANCE * max(1, |bound|) of
    the bound it is outside of."""
    return ((lower is not None and lower - value > TOLERANCE * max(1, abs(lower)))
            or (upper is not None and value - upper > TOLERANCE * max(1, abs(upper))))


def evaluate(m, reported, values):
    """The point `values` ({name: value}) with the reported objective `reported` (or None) on
    the model, exactly: the pairs of the JSON line, without the point's header."""
    worst = {"bound": (Fraction(0), None), "row": (Fraction(0), None), "integrality": (Fraction(0), None)}
    rejected = set()

    def note(kind, amount, name, reject):
        if amount > worst[kind][0]:
            worst[kind] = (amount, name)
        if reject:
            rejected.add(kind)

    activity = [Fraction(0)] * len(m.rows)
    objective = m.constant()
    for j, name in enumerate(m.columns):
        x = values.get(name)
        if x is None:
            continue  # a missing column: 0 in the sums below, its bounds and integrality not tested
        note("bound", excess(x, m.lower[j], m.upper[j]), name, beyond(x, m.lower[j], m.upper[j]))
        if j in m.integer:
            distance = abs(x - round(x))
            note("integrality", distance, name, distance > TOLERANCE)
        if x:
            objective += m.cost.get(j, 0) * x
            for i, a in m.entries[j].items():
                activity[i] += a * x
    for i, (name, _) in enumerate(m.rows):
        lower, upper = m.sides(i)
        note("row", excess(activity[i], lower, upper), name, beyond(activity[i], lower, upper))
    unknown = [name for name in values if name not in m.column_index]
    missing = [name for name in m.columns if name not in values]
    if reported is not None and abs(objective - reported) > TOLERANCE * max(1, abs(reported)):
        rejected.add("objective")
    if unknown:
        rejected.add("unknown name")
    if missing:
        rejected.add("missing column")
    return [("accepted", not rejected), ("reasons", [reason for reason in REASONS if reason in rejected]),
            ("objective", objective),
            ("bound", worst["bound"][0]), ("boundAt", worst["bound"][1]),
            ("row", worst["row"][0]), ("rowAt", worst["row"][1]),
            ("integrality", worst["integrality"][0]), ("integralityAt", worst["integrality"][1]),
            ("unknownNames", len(unknown)), ("firstUnknownName", unknown[0] if unknown else None),
            ("missingColumns", len(missing)), ("firstMissingColumn", missing[0] if missing else None)]


def decimal(value):
    """A Fraction whose denominator has no prime factor but 2 and 5, as a number with every
    digit: `7`, `-0.3`, `0.000001`."""
    n, d = abs(value.numerator), value.denominator
    twos = fives = 0
    while d % 2 == 0:
        d //= 2
        twos += 1
    while d % 5 == 0:
        d //= 5
        fives += 1
    if d != 1:
        raise ValueError(f"{value} has no finite decimal expansion")
    places = max(twos, fives)
    digits = str(n * 10 ** places // value.denominator).rjust(places + 1, "0")
    text = digits[:len(digits) - places] + ("." + digits[len(digits) - places:] if places else "")
    return ("-" if value < 0 else "") + text


def json_line(pairs):
    """One JSON object on one line, in the order of `pairs`; a Fraction is a number with every digit."""
    return "{" + ", ".join(
        json.dumps(key) + ": " + (decimal(value) if isinstance(value, Fraction) else json.dumps(value))
        for key, value in pairs) + "}"


def told(error, reading):
    """The text on stderr for an error met while `reading`, a pair such as ("model", path) or
    None after both files were read."""
    if not isinstance(error, (Unreadable, OSError)):
        return f"internal error, {type(error).__name__}: {' '.join(str(error).split())}"
    if reading is None:
        return f"{error}"
    kind, path = reading
    if isinstance(error, OSError):
        return f"cannot open the {kind} {path}: {error.strerror or error}"
    return f"the {kind} {error}"


def main(argv):
    reading = None
    try:
        if len(argv) == 3 and argv[1] == "--dump":
            reading = ("model", argv[2])
            m = read_model(argv[2])
            reading = None
            dump(m)
            return 0
        if len(argv) == 3 and not argv[1].startswith("-"):
            reading = ("model", argv[1])
            m = read_model(argv[1])
            reading = ("point", argv[2])
            reported, status, values = read_point(argv[2])
            reading = None
            pairs = evaluate(m, reported, values)
            print(json_line(pairs[:3] + [("reported", reported), ("status", status), ("sense", m.sense)] + pairs[3:]))
            return 0 if pairs[0][1] else 1
    except Exception as e:
        print(f"check_solution: {told(e, reading)}", file=sys.stderr)
        return 2
    print(USAGE, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")  # a name that is not UTF-8 still prints
    sys.exit(main(sys.argv))
