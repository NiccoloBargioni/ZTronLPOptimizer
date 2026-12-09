# Mutant catalogue 2 for the PRP-01 fix pass: the second build of Propagation.swift (D-A ... D-T).
# Re-mapped 2026-12-04 to the third build (D-U): M19, M213, M232 and ASSEMBLED re-mapped (text changed);
# M280-M292 added for D-U. The second build's catalogue is kept as mutants2.v2build.py.
# M00-M115: the catalogue of mutants.py (same id and clause), re-mapped to the second build's text
# where the code changed (each such entry says so). M200 on: the clauses this build added or changed.
# Each mutant: id, clause, edits [(old, new)], every old must occur exactly once in the pristine file
# (the repository's Propagation.swift).

M = []


def mut(mid, clause, *edits):
    M.append(dict(id=mid, clause=clause, edits=list(edits)))


mut("M00", "baseline (no edit)")

# ---- D-A: gamma, n_i, factors -------------------------------------------------------------
mut("M01", "D-A gamma_i in E's tau factor",
    # remapped: the factor is now the `factor` of allowanceSums; this is its tau >= 0 branch, as
    # before (the tau < 0 branch is M204)
    (": Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: true)", ": Self.onePlusThreeRoundoff"))
mut("M02", "D-A gamma_i in E's magnitude factor",
    ("magnitudeFactor: Rounded.sum(Self.threeRoundoff, gamma, up: true),",
     "magnitudeFactor: Self.threeRoundoff,"))
mut("M03", "D-A gamma_i in the widening",
    # remapped: the argument is no longer the last one
    ("widening: Rounded.sum(Self.twoRoundoff, gamma, up: true),", "widening: Self.twoRoundoff,"))
mut("M04", "D-A gamma_i's n_i + 3 -> n_i",
    ("let share = Double(count + 3) * 0x1p-53", "let share = Double(count) * 0x1p-53"))
mut("M05", "D-A n_i counts the entry left out (one-pass E', impliedBounds/rowAllowance)",
    ("let gamma = Self.gamma(storedEntries: entries.count)",
     "let gamma = Self.gamma(storedEntries: excluded == nil ? entries.count : entries.count - 1)"))
mut("M06", "D-A n_i counts stored entries, zeros included",
    ("let gamma = Self.gamma(storedEntries: entries.count)",
     "let gamma = Self.gamma(storedEntries: entries.filter { lp.aT.values[$0] != 0 }.count)"))
mut("M07", "D-D u_i = min(1, largest)",
    ("units[row] = largest > 0 ? Swift.min(1, largest) : 1", "units[row] = largest > 0 ? largest : 1"))
mut("M08", "D-D u_i 'else 1'",
    ("units[row] = largest > 0 ? Swift.min(1, largest) : 1", "units[row] = Swift.min(1, largest)"))
mut("M09", "D-C E' over stored entries, not columns (one-pass path)",
    ("for entry in entries where entry != excluded {",
     "for entry in entries where excluded.map({ lp.aT.rowIndex[$0] != lp.aT.rowIndex[entry] }) ?? true {"))
mut("M10", "D-C a column held twice is two entries in E's sums (tighten path)",
    ("for entry in entries where entry != excluded {",
     "for entry in entries where entry != excluded && (entry == entries.lowerBound || lp.aT.rowIndex[entry - 1] != lp.aT.rowIndex[entry]) {"))
mut("M11", "D-A (1 + 3r) factor -> 1",
    # remapped: tau >= 0 branch of `factor` (tau < 0: M205)
    (": Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: true)", ": Rounded.sum(1, gamma, up: true)"))
mut("M12", "D-A 3r factor -> 2r",
    ("magnitudeFactor: Rounded.sum(Self.threeRoundoff, gamma, up: true),",
     "magnitudeFactor: Rounded.sum(Self.twoRoundoff, gamma, up: true),"))
mut("M13", "D-A widening 2r -> r",
    # remapped: the argument is no longer the last one
    ("widening: Rounded.sum(Self.twoRoundoff, gamma, up: true),",
     "widening: Rounded.sum(Self.roundoff, gamma, up: true),"))
mut("M14", "widening of the upper numerator removed",
    ("if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: true), up: true) }",
     "if most.isFinite { most = Rounded.sum(most, 0, up: true) }"))
mut("M15", "widening of the lower numerator removed",
    ("least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: true), up: false)",
     "least = Rounded.difference(least, 0, up: false)"))
# ---- upward vs nearest sums of E ----------------------------------------------------------
mut("M16", "E: magnitude sum at minimum nearest, not upward",
    ("atMinimum = Rounded.sum(atMinimum, term, up: true)", "atMinimum = atMinimum + term"))
mut("M17", "E: each term put in rounded down, not up",
    ("if let term = Self.term(a, a > 0 ? lower : upper, up: true) {",
     "if let term = Self.term(a, a > 0 ? lower : upper, up: false) {"))
mut("M18", "E: continuous sum nearest, not upward",
    ("continuous = Rounded.sum(continuous, Swift.abs(a), up: true)", "continuous = continuous + Swift.abs(a)"))
mut("M19", "E: assembled in nearest arithmetic",
    # remapped: the relative part (what `assembled` was) in nearest arithmetic; D-O's absolute term
    # is still added upward after it (its own mutants: M230-M236)
    # remapped to the third build: the tau part is its own line (D-U); both lines in nearest, the
    # D-U zero kept
    ("""            let tauPart = vanishingTolerance ? 0 : Rounded.product(tauFactor, continuous, up: true)
            let relative = Rounded.sum(tauPart, Rounded.product(magnitudeFactor, magnitude, up: true), up: true)""",
     """            let tauPart = vanishingTolerance ? 0 : tauFactor * continuous
            let relative = tauPart + magnitudeFactor * magnitude"""))
mut("M20", "D-A gamma quotient rounded down",
    ("return Rounded.quotient(share, 1 - share, up: true)", "return Rounded.quotient(share, 1 - share, up: false)"))
mut("M21", "E: (1+3r+gamma)*tau rounded down",
    # remapped: the product factor * tau, now for both signs (tau < 0 only: M209, tau >= 0 only: M210)
    ("tauFactor: Rounded.product(factor, tau, up: true),", "tauFactor: Rounded.product(factor, tau, up: false),"))
# ---- D-L ----------------------------------------------------------------------------------
mut("M22", "D-L sums not kept current during a tighten",
    ("sums.replace(lp.a.values[p], from: (oldLower, oldUpper), to: (newLower, newUpper))", "_ = p"))
mut("M23", "D-L old term out rounded up (not down)",
    ("if let term = term(a, old, up: false) {", "if let term = term(a, old, up: true) {"))
mut("M24", "D-L old term subtracted rounded down (not up)",
    ("sum = Rounded.difference(sum, term, up: true)", "sum = Rounded.difference(sum, term, up: false)"))
mut("M25", "D-L new term in rounded down (not up)",
    ("if let term = term(a, new, up: true) {", "if let term = term(a, new, up: false) {"))
mut("M26", "D-L E': entry's own term rounded up (not down)",
    ("if let term = Self.term(a, (a > 0) == minimumSide ? lower : upper, up: false) {",
     "if let term = Self.term(a, (a > 0) == minimumSide ? lower : upper, up: true) {"))
mut("M27", "D-L E': magnitude difference rounded down (not up)",
    ("magnitude = Rounded.difference(magnitude, term, up: true)", "magnitude = Rounded.difference(magnitude, term, up: false)"))
mut("M28", "D-L E': continuous difference rounded down (not up)",
    ("continuous = Rounded.difference(continuous, Swift.abs(a), up: true)",
     "continuous = Rounded.difference(continuous, Swift.abs(a), up: false)"))
mut("M29", "D-L E': entry's term on the wrong side",
    ("if let term = Self.term(a, (a > 0) == minimumSide ? lower : upper, up: false) {",
     "if let term = Self.term(a, (a > 0) == minimumSide ? upper : lower, up: false) {"))
mut("M30", "D-L E': integer entry's |a| taken out of the continuous sum",
    # remapped: the test now also carries D-T's continuousRoom and spans two lines
    ("""if continuousRoom && a.isFinite && !integer {
                    continuous = Rounded.difference(""",
     """if continuousRoom && a.isFinite {
                    continuous = Rounded.difference("""))
mut("M31", "D-L E': the entry's own infinite term keeps E' infinite",
    # remapped: the next line now starts with D-T's continuousRoom
    ("""                } else {
                    counted -= 1
                }
                if continuousRoom && a.isFinite && !integer""",
     """                } else {
                }
                if continuousRoom && a.isFinite && !integer"""))
mut("M32", "E: b_j of the minimum is the wrong bound",
    ("if let term = Self.term(a, a > 0 ? lower : upper, up: true) {",
     "if let term = Self.term(a, a > 0 ? upper : lower, up: true) {"))
mut("M33", "E: integer columns in the continuous sum",
    # remapped: the test now also carries D-T's continuousRoom and spans two lines
    ("""if continuousRoom && a.isFinite && !integer {
                continuous = Rounded.sum(""",
     """if continuousRoom && a.isFinite {
                continuous = Rounded.sum("""))
mut("M34", "E: infinite terms ignored (not +inf)",
    ("if counted > 0 { return .infinity }", "if false { return .infinity }"))
# ---- implied bound: outward rounding --------------------------------------------------------
mut("M35", "implied: ru + E' rounded down",
    ("Rounded.sum(lp.ru[row], allowanceAtMinimum, up: true), residualMinimum, up: true)",
     "Rounded.sum(lp.ru[row], allowanceAtMinimum, up: false), residualMinimum, up: true)"))
mut("M36", "implied: (ru + E') - L' rounded down",
    ("Rounded.sum(lp.ru[row], allowanceAtMinimum, up: true), residualMinimum, up: true)",
     "Rounded.sum(lp.ru[row], allowanceAtMinimum, up: true), residualMinimum, up: false)"))
mut("M37", "implied: rl - E' rounded up",
    ("Rounded.difference(lp.rl[row], allowanceAtMaximum, up: false), residualMaximum, up: false)",
     "Rounded.difference(lp.rl[row], allowanceAtMaximum, up: true), residualMaximum, up: false)"))
mut("M38", "implied: (rl - E') - U' rounded up",
    ("Rounded.difference(lp.rl[row], allowanceAtMaximum, up: false), residualMaximum, up: false)",
     "Rounded.difference(lp.rl[row], allowanceAtMaximum, up: false), residualMaximum, up: true)"))
mut("M39", "implied: upper widening sum rounded down",
    ("if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: true), up: true) }",
     "if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: true), up: false) }"))
mut("M40", "implied: upper widening product rounded down",
    ("if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: true), up: true) }",
     "if most.isFinite { most = Rounded.sum(most, Rounded.product(widening, Swift.abs(most), up: false), up: true) }"))
mut("M41", "implied: lower widening difference rounded up",
    ("least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: true), up: false)",
     "least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: true), up: true)"))
mut("M42", "implied: lower widening product rounded down",
    ("least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: true), up: false)",
     "least = Rounded.difference(least, Rounded.product(widening, Swift.abs(least), up: false), up: false)"))
mut("M43", "implied: a>0 lower quotient rounded up",
    ("Rounded.quotient(least, a, up: false)", "Rounded.quotient(least, a, up: true)"))
mut("M44", "implied: a>0 upper quotient rounded down",
    ("Rounded.quotient(most, a, up: true)", "Rounded.quotient(most, a, up: false)"))
mut("M45", "implied: a<0 lower quotient rounded up",
    ("Rounded.quotient(most, a, up: false)", "Rounded.quotient(most, a, up: true)"))
mut("M46", "implied: a<0 upper quotient rounded down",
    ("Rounded.quotient(least, a, up: true)", "Rounded.quotient(least, a, up: false)"))
mut("M47", "implied: residual minimum at nearest",
    ("let residualMinimum = activity.minActivityBelow(", "let residualMinimum = activity.minActivity("))
mut("M48", "implied: residual maximum at nearest",
    ("let residualMaximum = activity.maxActivityAbove(", "let residualMaximum = activity.maxActivity("))
mut("M49", "Rounded.sum upward = nearest",
    ("if up { return error <= 0 ? s : s.nextUp }", "if up { return s }"))
mut("M50", "Rounded.sum downward = nearest",
    ("return error >= 0 ? s : s.nextDown", "return s"))
mut("M51", "Rounded.product upward = nearest",
    ("if up { return error <= 0 ? p : p.nextUp }", "if up { return p }"))
mut("M52", "Rounded.quotient upward = nearest",
    ("if up { return above ? q.nextUp : q }", "if up { return q }"))
mut("M53", "Rounded.quotient exact case stepped outward",
    ("if remainder == 0 { return q }", "if false { return q }"))
# ---- D-F sides test ------------------------------------------------------------------------
mut("M54", "D-F sides: 2*tau*u -> 2*tau (unit dropped)",
    ("> 2 * tolerance * unit + 2 * roundoff", "> 2 * tolerance + 2 * roundoff"))
mut("M55", "D-F sides: 2*tau*u -> tau*u",
    ("> 2 * tolerance * unit + 2 * roundoff", "> tolerance * unit + 2 * roundoff"))
mut("M56", "D-F sides: 2*tau*u -> 4*tau*u (review survivor 1 analog)",
    ("> 2 * tolerance * unit + 2 * roundoff", "> 4 * tolerance * unit + 2 * roundoff"))
mut("M57", "D-F sides: 2r(|rl|+|ru|) term dropped",
    ("> 2 * tolerance * unit + 2 * roundoff * (Swift.abs(rl) + Swift.abs(ru))", "> 2 * tolerance * unit"))
mut("M58", "D-F sides: 2*ulp term dropped",
    ("            + 2 * Swift.max(Swift.abs(rl), Swift.abs(ru)).ulp\n", ""))
mut("M59", "D-F sides: wrong-way infinite sides not tested",
    ("if ru == -.infinity || rl == .infinity { return true }", "if false { return true }"))
mut("M60", "D-F sides: > -> >=",
    ("        return rl - ru\n            > 2", "        return rl - ru\n            >= 2"))
# ---- row test -------------------------------------------------------------------------------
mut("M61", "row test at ru + 2E (review survivor 2 analog)",
    ("minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)",
     "minimum > Rounded.sum(lp.ru[row], 2 * sums.allowance(atMinimum: true), up: true)"))
mut("M62", "row test at rl - 2E",
    ("maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)",
     "maximum < Rounded.difference(lp.rl[row], 2 * sums.allowance(atMinimum: false), up: false)"))
mut("M63", "row test: minimum at nearest",
    ("let minimum = activity.minActivityBelow(row)", "let minimum = activity.minActivity(row)"))
mut("M64", "row test: maximum at nearest",
    ("let maximum = activity.maxActivityAbove(row)", "let maximum = activity.maxActivity(row)"))
mut("M65", "row test: minimum side uses E of the maximum",
    ("minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)",
     "minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: false), up: true)"))
mut("M66", "row test: maximum side uses E of the minimum",
    ("maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)",
     "maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: true), up: false)"))
mut("M67", "row test: ru + E rounded down",
    ("minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)",
     "minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: false)"))
mut("M68", "row test: rl - E rounded up",
    ("maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)",
     "maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: true)"))
# ---- D-G crossing ---------------------------------------------------------------------------
mut("M69", "D-G difference form",
    # remapped onto D-S's clamped rooms
    ("return lower - (below < 0 ? 0 : below) > upper + (above < 0 ? 0 : above)",
     "return lower - upper > (below < 0 ? 0 : below) + (above < 0 ? 0 : above)"))
mut("M70", "D-G r terms dropped",
    # remapped: the rooms are now named; the clamp of D-S is kept
    ("let below = tolerance + roundoff * Swift.abs(lower)", "let below = tolerance"),
    ("let above = tolerance + roundoff * Swift.abs(upper)", "let above = tolerance"))
mut("M71", "D-G float order (l - tau) - r|l|",
    # remapped: the rule's float order wherever the room is not clamped (D-S's clamp kept)
    ("return lower - (below < 0 ? 0 : below) > upper + (above < 0 ? 0 : above)",
     "return (below < 0 ? lower : lower - tolerance - roundoff * Swift.abs(lower)) > (above < 0 ? upper : upper + tolerance + roundoff * Swift.abs(upper))"))
mut("M72", "integer crossing by the continuous test",
    ("if integer { return lower > upper }", "if false { return lower > upper }"))
mut("M73", "crossing: wrong-way infinite bounds not tested",
    ("if lower == .infinity || upper == -.infinity { return true }", "if false { return true }"))
# ---- D-B initializer -------------------------------------------------------------------------
mut("M74", "D-B float order, lower",
    ("let byTheRule = bound - (feasibility + roundoff * Swift.abs(bound))",
     "let byTheRule = bound - feasibility - roundoff * Swift.abs(bound)"))
mut("M75", "D-B float order, upper",
    ("let byTheRule = bound + (feasibility + roundoff * Swift.abs(bound))",
     "let byTheRule = bound + feasibility + roundoff * Swift.abs(bound)"))
mut("M76", "D-B min term -> max (lower)",
    ("Swift.min(byTheRule, bound - $0)", "Swift.max(byTheRule, bound - $0)"))
mut("M77", "D-B max term -> min (upper)",
    ("Swift.max(byTheRule, bound + $0)", "Swift.min(byTheRule, bound + $0)"))
mut("M78", "D-B rule term dropped (rule 6 only, lower)",
    ("integrality.map { Swift.min(byTheRule, bound - $0) } ?? byTheRule",
     "integrality.map { bound - $0 } ?? byTheRule"))
mut("M79", "D-B +0 case",
    ("return rounded == 0 ? 0 : rounded", "return rounded"))
mut("M80", "D-B non-finite case",
    ("guard rounded.isFinite else { return bound }", "guard rounded.isFinite || true else { return bound }"))
mut("M81", "0.5 limit in the initializer (0.5 included)",
    ("let integrality = Self.usableIntegrality(tolerances.integrality)",
     "let integrality: Double? = tolerances.integrality >= 0 && tolerances.integrality <= 0.5 ? tolerances.integrality : nil"))
mut("M82", "initializer: t only checked >= 0 (no 0.5 limit, no finiteness)",
    ("let integrality = Self.usableIntegrality(tolerances.integrality)",
     "let integrality: Double? = tolerances.integrality >= 0 ? tolerances.integrality : nil"))
mut("M83", "0.5 limit in setBounds",
    ("guard bound.isFinite, let rounded = roundedInward(bound, lowerSide: lowerSide, tolerance: tolerance)",
     "guard bound.isFinite, let rounded = roundedInward(bound, lowerSide: lowerSide, tolerance: tolerance >= 0.5 && tolerance.isFinite ? 0.4999999999 : tolerance)"))
mut("M84", "0.5 limit in fix",
    ("        setBounds(column: column, lower: value, upper: value)",
     "        let v = isInteger[column] && tolerances.integrality >= 0.5 && tolerances.integrality.isFinite ? value.rounded() : value\n        setBounds(column: column, lower: v, upper: v)"))
mut("M85", "0.5 limit in accepted",
    ("let rounded = Self.roundedInward(new, lowerSide: lowerSide, tolerance: tolerances.integrality)",
     "let rounded = Self.roundedInward(new, lowerSide: lowerSide, tolerance: tolerances.integrality >= 0.5 && tolerances.integrality.isFinite ? 0.4999999999 : tolerances.integrality)"))
mut("M86", "accepted: reaching the other bound needs improvement > range",
    ("improvement >= range { return candidate }", "improvement > range { return candidate }"))
mut("M87", "accepted: becoming finite not special",
    ("if old == (lowerSide ? -.infinity : .infinity) { return candidate }", "if false { return candidate }"))
mut("M88", "roundedInward: -0 kept",
    ("if rounded == 0 { return 0 }", "if false { return 0 }"))
mut("M89", "setBounds: offeredLower >= oldLower (review equivalent survivor)",
    ("if offeredLower > oldLower {", "if offeredLower >= oldLower {"))
mut("M90", "givenToAnIntegerColumn: bound.isFinite dropped (review equivalent survivor)",
    ("guard bound.isFinite, let rounded = roundedInward(", "guard let rounded = roundedInward("))
mut("M91", "setBounds: offeredUpper <= oldUpper",
    ("if offeredUpper < oldUpper {", "if offeredUpper <= oldUpper {"))
# ---- D-I requeue ------------------------------------------------------------------------------
mut("M92", "requeue: lower side non-strict (>=)",
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken >= implied : taken < implied)"))
mut("M93", "requeue: upper side non-strict (<=)",
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken > implied : taken <= implied)"))
mut("M94", "requeue: lower side != (review survivor 3)",
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken != implied : taken < implied)"))
mut("M95", "requeue: upper side !=",
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken > implied : taken != implied)"))
mut("M96", "requeue: compared with the implied value without the allowance",
    ("""                widening: sums.widening)
            var newLower = oldLower""",
     """                widening: sums.widening)
            let plain = impliedBounds(
                row: row, column: column, coefficient: coefficient, allowanceAtMinimum: 0, allowanceAtMaximum: 0,
                widening: 0)
            var newLower = oldLower"""),
    ("if let side = offered(implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true) {",
     "if let side = offered(implied.lower, reference: plain.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true) {"),
    ("if let side = offered(implied.upper, old: newUpper, other: newLower, integer: integer, lowerSide: false) {",
     "if let side = offered(implied.upper, reference: plain.upper, old: newUpper, other: newLower, integer: integer, lowerSide: false) {"),
    ("                let side = offered(implied.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true)\n",
     "                let side = offered(implied.lower, reference: plain.lower, old: newLower, other: newUpper, integer: integer, lowerSide: true)\n"),
    ("        _ implied: Double, old: Double, other: Double, integer: Bool, lowerSide: Bool\n",
     "        _ implied: Double, reference: Double, old: Double, other: Double, integer: Bool, lowerSide: Bool\n"),
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken > reference : taken < reference)"))
mut("M97", "requeue: continuous bounds may requeue (integer && dropped)",
    ("return (taken, integer && (lowerSide ? taken > implied : taken < implied))",
     "return (taken, (lowerSide ? taken > implied : taken < implied))"))
mut("M98", "requeue: sides swapped",
    ("(lowerSide ? taken > implied : taken < implied)", "(lowerSide ? taken < implied : taken > implied)"))
# ---- second offer ------------------------------------------------------------------------------
mut("M99", "second offer removed",
    ("if upperMoved && !lowerMoved,", "if false, upperMoved && !lowerMoved,"))
mut("M100", "second offer does not requeue",
    ("""                newLower = side.bound
                if side.roundedInside { again = true }
            }
            if !lowerMoved && !upperMoved { continue }""",
     """                newLower = side.bound
            }
            if !lowerMoved && !upperMoved { continue }"""))
mut("M101", "second offer also when the lower side moved",
    ("if upperMoved && !lowerMoved,", "if upperMoved,"))
# ---- work counting -------------------------------------------------------------------------------
mut("M102", "work: column length not counted in tighten",
    ("""            let columnEntries = lp.a.range(ofColumn: column)
            work += columnEntries.count""",
     """            let columnEntries = lp.a.range(ofColumn: column)"""))
mut("M103", "work: column length counted per side moved",
    ("""            let columnEntries = lp.a.range(ofColumn: column)
            work += columnEntries.count""",
     """            let columnEntries = lp.a.range(ofColumn: column)
            work += columnEntries.count * ((newLower != oldLower ? 1 : 0) + (newUpper != oldUpper ? 1 : 0))"""))
mut("M104", "work: column length counted for unchanged entries too",
    ("if !lowerMoved && !upperMoved { continue }",
     "if !lowerMoved && !upperMoved { work += lp.a.range(ofColumn: column).count; continue }"))
mut("M105", "work: setBounds does not count",
    ("""        let entries = lp.a.range(ofColumn: column)
        work += entries.count
        for p in entries {""",
     """        let entries = lp.a.range(ofColumn: column)
        for p in entries {"""))
mut("M106", "work: row length counted only when the row has entries changed",
    ("""        work += entries.count
        if entries.isEmpty { return }""",
     """        if entries.isEmpty { return }"""))
# ---- crossingRow / limit / order ----------------------------------------------------------------
mut("M107", "crossingRow not kept",
    ("""                crossingRow = row
                return .infinite""".replace(".infinite", ".infeasible(row: row)"),
     """                return .infeasible(row: row)"""))
mut("M108", "crossingRow after the first crossed column",
    ("crossingRow ?? rowOfTheFirstCrossedColumn()", "rowOfTheFirstCrossedColumn() ?? crossingRow"))
mut("M109", ".limit at >=",
    ("if work - workAtStart > workLimit { return .limit }", "if work - workAtStart >= workLimit { return .limit }"))
mut("M110", ".limit not per call",
    ("if work - workAtStart > workLimit { return .limit }", "if work > workLimit { return .limit }"))
mut("M111", "no crossing check after tighten",
    ("""            if crossedColumns > 0 {
                crossingRow = row""",
     """            if false {
                crossingRow = row"""))
mut("M112", "crossed column judged before contradicting sides",
    ("""        if let row = contradictingRow { return .infeasible(row: row) }
        if crossedColumns > 0 { return .infeasible(row: crossingRow ?? rowOfTheFirstCrossedColumn()) }""",
     """        if crossedColumns > 0 { return .infeasible(row: crossingRow ?? rowOfTheFirstCrossedColumn()) }
        if let row = contradictingRow { return .infeasible(row: row) }"""))
mut("M113", "row not tested before tighten",
    ("if rowFails(row) { return .infeasible(row: row) }", "if false && rowFails(row) { return .infeasible(row: row) }"))
mut("M114", "first crossed column named by its last row",
    ("return entries.isEmpty ? nil : Int(lp.a.rowIndex[entries.lowerBound])",
     "return entries.isEmpty ? nil : Int(lp.a.rowIndex[entries.upperBound - 1])"))
mut("M115", "D-L: E' summed afresh per entry (O(n^2) tighten)",
    ("""                allowanceAtMinimum: sums.allowance(
                    atMinimum: true, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),
                allowanceAtMaximum: sums.allowance(
                    atMinimum: false, less: coefficient, integer: integer, lower: oldLower, upper: oldUpper),""",
     """                allowanceAtMinimum: allowanceSums(row: row, without: entry).allowance(atMinimum: true),
                allowanceAtMaximum: allowanceSums(row: row, without: entry).allowance(atMinimum: false),"""))

# ============================================================================================
# New mutants of the second build (M200 on)
# ============================================================================================

# A switch for mutants that act on one path only. The pristine file computes every allowance in
# allowanceSums; the switch adds a parameter `mutated` (default false) and passes true from one
# caller: rowAllowance (public E/E'), impliedBounds (public, one-pass E'), tighten (the running
# sums: E' through allowance(less:)), rowFails (the row test's E).
SIG = ("private func allowanceSums(row: Int, without excluded: Int?) -> AllowanceSums {",
       "private func allowanceSums(row: Int, without excluded: Int?, mutated: Bool = false) -> AllowanceSums {")
PATH = {
    "rowAllowance": ("return allowanceSums(row: row, without: entry).allowance(atMinimum: atMinimum)",
                     "return allowanceSums(row: row, without: entry, mutated: true).allowance(atMinimum: atMinimum)"),
    "impliedBounds": ("let sums = allowanceSums(row: row, without: entry)",
                      "let sums = allowanceSums(row: row, without: entry, mutated: true)"),
    "tighten": ("var sums = allowanceSums(row: row, without: nil)",
                "var sums = allowanceSums(row: row, without: nil, mutated: true)"),
    "rowFails": ("let sums = allowanceSums(row: row, without: nil)",
                 "let sums = allowanceSums(row: row, without: nil, mutated: true)"),
}
PATH_NAME = {"rowAllowance": "rowAllowance (public E and E') only",
             "impliedBounds": "the one-pass E' of the public impliedBounds only",
             "tighten": "the running sums of tighten (E' through less) only",
             "rowFails": "the row test's E only"}

FACTOR_NEG = "? Rounded.difference(Self.oneMinusThreeRoundoff, gamma, up: false)"
FACTOR_POS = ": Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: true)"
TAUF = "tauFactor: Rounded.product(factor, tau, up: true),"
ROOM = "continuousRoom: !(tau < 0),"
ABSOLUTE = "absolute: Double(entries.count + 3) * Double.leastNonzeroMagnitude)"
ADD_GATE = ("if continuousRoom && a.isFinite && !integer {\n                continuous = Rounded.sum(")
LESS_GATE = ("if continuousRoom && a.isFinite && !integer {\n                    continuous = Rounded.difference(")
# remapped to the third build (D-U: the tau part on its own line)
ASSEMBLED = """            let tauPart = vanishingTolerance ? 0 : Rounded.product(tauFactor, continuous, up: true)
            let relative = Rounded.sum(tauPart, Rounded.product(magnitudeFactor, magnitude, up: true), up: true)
            return Rounded.sum(relative, absolute, up: true)"""
CROSS = "return lower - (below < 0 ? 0 : below) > upper + (above < 0 ? 0 : above)"
READ = "if rounded == (lowerSide ? -.infinity : .infinity) { return rounded }"
GUARD = "guard a.isFinite && a != 0 else { return (-.infinity, .infinity) }"

# ---- D-N: the factor form of E's tau part --------------------------------------------------
mut("M200", "D-N sign: tau < 0 takes the tau >= 0 factor 1 + 3r + gamma (the first build)",
    (FACTOR_NEG, "? Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: true)"))
mut("M201", "D-N sign test tau < 0 written tau <= 0 (the factor)",
    ("            tau < 0\n            ? Rounded.difference", "            tau <= 0\n            ? Rounded.difference"))
mut("M202", "D-N tau < 0: factor 1 - 3r - gamma rounded up (not down)",
    (FACTOR_NEG, "? Rounded.difference(Self.oneMinusThreeRoundoff, gamma, up: true)"))
mut("M203", "D-N tau >= 0: factor 1 + 3r + gamma rounded down (not up)",
    (FACTOR_POS, ": Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: false)"))
mut("M204", "D-N tau < 0: gamma dropped from the factor",
    (FACTOR_NEG, "? Self.oneMinusThreeRoundoff"))
mut("M205", "D-N tau < 0: 1 - 3r -> 1 in the factor",
    (FACTOR_NEG, "? Rounded.difference(1, gamma, up: false)"))
mut("M206", "D-N tau < 0: - gamma -> + gamma in the factor",
    (FACTOR_NEG, "? Rounded.sum(Self.oneMinusThreeRoundoff, gamma, up: false)"))
mut("M207", "D-N tau < 0: - 3r -> + 3r in the factor (1 + 3r - gamma)",
    ("private static let oneMinusThreeRoundoff = 1 - 3 * roundoff",
     "private static let oneMinusThreeRoundoff = 1 + 3 * roundoff"))
mut("M208", "D-N tau < 0: no factor (tauFactor = tau)",
    (TAUF, "tauFactor: tau < 0 ? tau : Rounded.product(factor, tau, up: true),"))
mut("M209", "D-N factor*tau rounded down for tau < 0 only",
    (TAUF, "tauFactor: Rounded.product(factor, tau, up: !(tau < 0)),"))
mut("M210", "D-N factor*tau rounded down for tau >= 0 only",
    (TAUF, "tauFactor: Rounded.product(factor, tau, up: tau < 0),"))
mut("M211", "D-N assembled: tauFactor*S rounded down",
    ("Rounded.product(tauFactor, continuous, up: true)", "Rounded.product(tauFactor, continuous, up: false)"))
mut("M212", "assembled: magnitudeFactor*Sigma rounded down",
    ("Rounded.product(magnitudeFactor, magnitude, up: true)", "Rounded.product(magnitudeFactor, magnitude, up: false)"))
mut("M213", "assembled: tau part + magnitude part rounded down",
    # remapped to the third build: the sum is on one line now
    ("let relative = Rounded.sum(tauPart, Rounded.product(magnitudeFactor, magnitude, up: true), up: true)",
     "let relative = Rounded.sum(tauPart, Rounded.product(magnitudeFactor, magnitude, up: true), up: false)"))
for mid, path in (("M214", "tighten"), ("M215", "impliedBounds"), ("M216", "rowFails"), ("M217", "rowAllowance")):
    mut(mid, "D-N tau < 0 takes the first build's factor 1 + 3r + gamma in " + PATH_NAME[path],
        SIG, PATH[path],
        (FACTOR_NEG, "? (mutated ? Rounded.sum(Self.onePlusThreeRoundoff, gamma, up: true) : "
                     "Rounded.difference(Self.oneMinusThreeRoundoff, gamma, up: false))"))
mut("M218", "D-N the sign of tau dropped (abs(tau) in the tau part)",
    (TAUF, "tauFactor: Rounded.product(factor, Swift.abs(tau), up: true),"))

# ---- D-T: no room for a continuous column at tau < 0 ----------------------------------------
mut("M220", "D-T continuous share kept at tau < 0 (E, E' and the running sums)",
    (ROOM, "continuousRoom: true,"))
mut("M221", "D-T test tau < 0 written tau <= 0",
    (ROOM, "continuousRoom: !(tau <= 0),"))
mut("M222", "D-T test tau < 0 written tau < -0.0",
    (ROOM, "continuousRoom: !(tau < -0.0),"))
mut("M223", "D-T test by the sign bit (tau = -0 counts as negative)",
    (ROOM, "continuousRoom: tau.sign == .plus,"))
mut("M224", "D-T gate dropped in add (one-pass E and E', tighten's sums at its start), kept in less",
    (ADD_GATE, ADD_GATE.replace("continuousRoom && ", "")))
mut("M225", "D-T gate dropped in allowance(less:) (tighten's E'), kept in add",
    (LESS_GATE, LESS_GATE.replace("continuousRoom && ", "")))
for mid, path in (("M226", "tighten"), ("M227", "impliedBounds"), ("M228", "rowAllowance"), ("M229", "rowFails")):
    mut(mid, "D-T continuous share kept at tau < 0 in " + PATH_NAME[path],
        SIG, PATH[path], (ROOM, "continuousRoom: mutated || !(tau < 0),"))

# ---- D-O: the absolute term (n_i + 3)*2^-1074 -------------------------------------------------
mut("M230", "D-O absolute term dropped (E, E', row test)",
    ("return Rounded.sum(relative, absolute, up: true)", "return relative"))
mut("M231", "D-O n_i instead of n_i + 3",
    (ABSOLUTE, "absolute: Double(entries.count) * Double.leastNonzeroMagnitude)"))
mut("M232", "D-O added before the other parts (to the tau part first)",
    # remapped to the third build: the D-U tau part kept, the absolute term added to it first
    (ASSEMBLED, """            let tauPart = vanishingTolerance ? 0 : Rounded.product(tauFactor, continuous, up: true)
            let relative = Rounded.sum(
                Rounded.sum(absolute, tauPart, up: true),
                Rounded.product(magnitudeFactor, magnitude, up: true), up: true)
            return relative"""))
mut("M233", "D-O n_i less the entry left out (one-pass E')",
    (ABSOLUTE, "absolute: Double((excluded == nil ? entries.count : entries.count - 1) + 3) * Double.leastNonzeroMagnitude)"))
mut("M234", "D-O last sum at nearest (not upward)",
    ("return Rounded.sum(relative, absolute, up: true)", "return relative + absolute"))
for mid, path in (("M235", "tighten"), ("M236", "impliedBounds"), ("M237", "rowFails"), ("M238", "rowAllowance")):
    mut(mid, "D-O absolute term missing from " + PATH_NAME[path],
        SIG, PATH[path], (ABSOLUTE, "absolute: mutated ? 0 : Double(entries.count + 3) * Double.leastNonzeroMagnitude)"))
mut("M239", "D-O n_i counts nonzero entries only (zeros left out)",
    (ABSOLUTE, "absolute: Double(entries.filter { lp.aT.values[$0] != 0 }.count + 3) * Double.leastNonzeroMagnitude)"))

# ---- D-P: readings of an integer bound that are not finite ------------------------------------
mut("M240", "D-P lower reading -inf kept as given (not taken)",
    (READ, "if !lowerSide && rounded == .infinity { return rounded }"))
mut("M241", "D-P upper reading +inf kept as given (not taken)",
    (READ, "if lowerSide && rounded == -.infinity { return rounded }"))
mut("M242", "D-P both infinite readings kept (the first build)",
    (READ, "if false { return rounded }"))
mut("M243", "D-P lower reading +inf (the other way) taken",
    (READ, "if rounded == (lowerSide ? -.infinity : .infinity) || (lowerSide && rounded == .infinity) { return rounded }"))
mut("M244", "D-P upper reading -inf (the other way) taken",
    (READ, "if rounded == (lowerSide ? -.infinity : .infinity) || (!lowerSide && rounded == -.infinity) { return rounded }"))
mut("M245", "D-P NaN reading taken",
    (READ, "if rounded == (lowerSide ? -.infinity : .infinity) || rounded.isNaN { return rounded }"))

# ---- D-Q: a coefficient that is 0, NaN or infinite offers no bound ------------------------------
mut("M250", "D-Q a 0 coefficient offers a bound again",
    (GUARD, "guard a.isFinite else { return (-.infinity, .infinity) }"))
mut("M251", "D-Q a NaN coefficient offers a bound again",
    (GUARD, "guard (a.isFinite || a.isNaN) && a != 0 else { return (-.infinity, .infinity) }"))
mut("M252", "D-Q a +inf coefficient offers a bound again",
    (GUARD, "guard (a.isFinite || a == .infinity) && a != 0 else { return (-.infinity, .infinity) }"))
mut("M253", "D-Q a -inf coefficient offers a bound again",
    (GUARD, "guard (a.isFinite || a == -.infinity) && a != 0 else { return (-.infinity, .infinity) }"))
mut("M254", "D-Q guard removed (0, NaN, +-inf all offer again: the first build)",
    (GUARD, "if false { return (-.infinity, .infinity) }"))
mut("M255", "D-Q running sums: E' keeps a non-finite entry's own counted term",
    ("            if a != 0 {\n                if let term = Self.term(a, (a > 0) == minimumSide",
     "            if a != 0 && a.isFinite {\n                if let term = Self.term(a, (a > 0) == minimumSide"))
mut("M256", "D-Q running sums: replace skips a non-finite coefficient",
    ("if a == 0 { return }", "if a == 0 || !a.isFinite { return }"))

# ---- D-R: the rounding of ru + E and rl - E in the row test ------------------------------------
mut("M260", "D-R ru + E at nearest (not up)",
    ("minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)",
     "minimum > lp.ru[row] + sums.allowance(atMinimum: true)"))
mut("M261", "D-R rl - E at nearest (not down)",
    ("maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)",
     "maximum < lp.rl[row] - sums.allowance(atMinimum: false)"))
mut("M262", "row test: minimum >= ru + E (not >)",
    ("minimum > Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)",
     "minimum >= Rounded.sum(lp.ru[row], sums.allowance(atMinimum: true), up: true)"))
mut("M263", "row test: maximum <= rl - E (not <)",
    ("maximum < Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)",
     "maximum <= Rounded.difference(lp.rl[row], sums.allowance(atMinimum: false), up: false)"))

# ---- D-S: the room of the continuous crossing test is never negative ----------------------------
mut("M270", "D-S room not clamped, either side (D-G as first built)",
    (CROSS, "return lower - below > upper + above"))
mut("M271", "D-S lower room not clamped",
    (CROSS, "return lower - below > upper + (above < 0 ? 0 : above)"))
mut("M272", "D-S upper room not clamped",
    (CROSS, "return lower - (below < 0 ? 0 : below) > upper + above"))
mut("M273", "D-S clamped at another place: tau clamped, not the room (max(0, tau) + r|b|)",
    ("let below = tolerance + roundoff * Swift.abs(lower)", "let below = (tolerance < 0 ? 0 : tolerance) + roundoff * Swift.abs(lower)"),
    ("let above = tolerance + roundoff * Swift.abs(upper)", "let above = (tolerance < 0 ? 0 : tolerance) + roundoff * Swift.abs(upper)"))
mut("M274", "D-S clamped at another place: the sum of the two rooms",
    (CROSS, "return lower - (below + above < 0 ? 0 : below + above) > upper"))
mut("M275", "D-S a NaN room clamped to 0",
    (CROSS, "return lower - (below >= 0 ? below : 0) > upper + (above >= 0 ? above : 0)"))

# ============================================================================================
# Mutants of the third build's D-U (M280 on): at tau = +-0 the tau part is 0, whatever S
# ============================================================================================
DU_FLAG = "vanishingTolerance: tau == 0,"
DU_PART = "let tauPart = vanishingTolerance ? 0 : Rounded.product(tauFactor, continuous, up: true)"
mut("M280", "D-U dropped everywhere (tau part tauFactor*S at tau = +-0: the second build)",
    (DU_FLAG, "vanishingTolerance: false,"))
for mid, path in (("M281", "rowAllowance"), ("M282", "impliedBounds"), ("M283", "tighten"), ("M284", "rowFails")):
    mut(mid, "D-U dropped in " + PATH_NAME[path],
        SIG, PATH[path], (DU_FLAG, "vanishingTolerance: !mutated && tau == 0,"))
mut("M285", "D-U applied for tau <= 0 (not tau = +-0 only)",
    (DU_FLAG, "vanishingTolerance: tau <= 0,"))
mut("M286", "D-U applied for |tau| < 1e-12",
    (DU_FLAG, "vanishingTolerance: Swift.abs(tau) < 1e-12,"))
mut("M287", "D-U applied for |tau| < leastNormalMagnitude (subnormal tau)",
    (DU_FLAG, "vanishingTolerance: Swift.abs(tau) < Double.leastNormalMagnitude,"))
mut("M288", "D-U applied for |tau| <= 2^-1074",
    (DU_FLAG, "vanishingTolerance: Swift.abs(tau) <= Double.leastNonzeroMagnitude,"))
mut("M289", "D-U keyed on tauFactor == 0 (not tau == 0)",
    (DU_PART, "let tauPart = tauFactor == 0 ? 0 : Rounded.product(tauFactor, continuous, up: true)"))
mut("M290", "D-U at tau = +0 only (not at -0)",
    (DU_FLAG, "vanishingTolerance: tau == 0 && tau.sign == .plus,"))
mut("M291", "D-U at tau = -0 only (not at +0)",
    (DU_FLAG, "vanishingTolerance: tau == 0 && tau.sign == .minus,"))
mut("M292", "D-U tau part -0 (not +0) at tau = +-0",
    (DU_PART, "let tauPart = vanishingTolerance ? -0.0 : Rounded.product(tauFactor, continuous, up: true)"))

# Clauses of mutants.py that are gone in the second build: none. Every clause M01-M115 names is
# still in the code (D-G's crossing now carries D-S's clamp, E's tau factor is now sign-aware and
# assembled() now adds D-O's absolute term last; those mutants are re-mapped above).
GONE = []

BY_ID = {m["id"]: m for m in M}
