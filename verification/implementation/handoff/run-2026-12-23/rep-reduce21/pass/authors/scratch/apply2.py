import sys
C='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/authors/clean/Sources/ZTronLPCore/Model/'
def edit(name, pairs):
    p=C+name; s=open(p).read()
    for old,new in pairs:
        n=s.count(old)
        if n!=1: sys.exit(f"{name}: {n} times: {old[:90]!r}")
        s=s.replace(old,new)
    open(p,'w').write(s); print("edited",name,len(pairs))
edit('PresolveRules+MILP.swift',[
("""                (known.lower, open.lower) = nearDoubt(
                    of: lower, isLower: true, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
""","""                (known.lower, open.lower) = nearDoubt(
                    of: lower, isLower: true, row: row, column: column, coefficient: coefficient, others: others,
                    doubts: &doubts)
"""),
("""            if plain.lower >= plain.upper && lower < upper && Swift.max(open.lower, open.upper) * load <= feasibility {
                // Only the rounding lies between the two ends, and no row can tell the values
                // between them apart: one value, the column's own
                // end where the row gave only the other one.
                let one =
                    lowerReplaced && upperReplaced ? 0.5 * (plain.lower + plain.upper) : lowerReplaced ? plain.upper : plain.lower
                (lower, upper) = (one, one)
            }
""","""            if plain.lower >= plain.upper && lower < upper {
                // Only the rounding lies between the two ends: one value, the column's own
                // end where the row gave only the other one. Unless a row can tell it from what
                // else the numbers leave open: by more than the tolerance and than the rounding
                // of the value itself.
                let one =
                    lowerReplaced && upperReplaced ? 0.5 * (plain.lower + plain.upper) : lowerReplaced ? plain.upper : plain.lower
                let gap = Swift.max(known.lower > coarse ? open.lower : 0, known.upper > coarse ? open.upper : 0)
                if gap * load <= feasibility || gap <= CompiledLP.roundingFloorUnits * one.ulp { (lower, upper) = (one, one) }
            }
"""),
("""    ///   such. One that is no longer worth writing (`improves`) leaves the column its own bound. And two
    ///   ends that meet as computed are one value only where what they are open by is within the
    ///   feasibility tolerance in every row of the column (`one_value_is_near_every_point`): elsewhere the
    ///   column keeps both. Nothing is held back from the engine here, because the rows leave: it gets the
    ///   end moved out by less (`handedOnEnd`).
""","""    ///   such. One that is no longer worth writing (`improves`) leaves the column its own bound. And two
    ///   ends that meet as computed are one value only where what they are open by (`PlainEnd.open`) is
    ///   within the feasibility tolerance in every row of the column, or within the rounding floor of the
    ///   value itself (`one_value_is_near_every_point`): elsewhere the column keeps both. Nothing is held
    ///   back from the engine here, because the rows leave: it gets the end moved out by less
    ///   (`handedOnEnd`).
"""),
("""    /// `verification/lean/KnownEnds.lean`). `open`: the same with half a unit for each number that was
    /// rounded (`halfUnits`, `PlainEnd.open`), and with what the operations of `nearEnd` round: the
    /// activity of the other columns to nearest, once more where their noted ends move it, and
    /// the difference and the quotient, a unit of the end each at most. O(1) with `doubts`, and a walk of
    /// the row without.
""","""    /// `verification/lean/KnownEnds.lean`). `open`: the same with half a unit for each number that was
    /// rounded (`halfUnits`, `PlainEnd.open`), and with what the sums of `nearEnd` round away (of its
    /// quotient `handedOnEnd` takes account, which goes on to the next double). O(1) with `doubts`, and a
    /// walk of the row without.
"""),
("""        let own = endDoubt(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts).inside
        let fromUpperSide = (a > 0) != isLower
        let bounds = (lower: xl[column], upper: xu[column])
        let rest =
            fromUpperSide
            ? activity.minActivity(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
            : activity.maxActivity(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
        let outer =
            fromUpperSide
            ? activity.minActivityBelow(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
            : activity.maxActivityAbove(row, withoutEntry: a, lower: bounds.lower, upper: bounds.upper)
        var halves = halfUnits(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        halves += (rest - outer).magnitude
        if let others, (fromUpperSide ? others.minimum : others.maximum) != 0 { halves += 0.5 * rest.ulp }
        let moved = outwardEnd(value, isLower: isLower, row: row, column: column, coefficient: a, doubt: halves)
        let open = (moved - value).magnitude + 2 * value.ulp
        guard let others else { return (own, open) }
        // (A difference of two sums: a part of it that has left can leave a rounding below 0.)
        let theirs = Swift.max(0, fromUpperSide ? others.minimumDoubt : others.maximumDoubt)
        let theirOpen = Swift.max(0, fromUpperSide ? others.minimumOpen : others.maximumOpen)
        return (own + theirs / a.magnitude, open + theirOpen / a.magnitude)
    }
""","""        let own = endDoubt(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts).inside
        let fromUpperSide = (a > 0) != isLower
        let halves = halfUnits(value, isLower: isLower, row: row, column: column, coefficient: a, doubts: &doubts)
        // The two sums of `nearEnd`, and the activity that it reads rounded to nearest.
        let (lower, upper) = (xl[column], xu[column])
        let rest =
            fromUpperSide
            ? activity.minActivity(row, withoutEntry: a, lower: lower, upper: upper)
            : activity.maxActivity(row, withoutEntry: a, lower: lower, upper: upper)
        let outer =
            fromUpperSide
            ? activity.minActivityBelow(row, withoutEntry: a, lower: lower, upper: upper)
            : activity.maxActivityAbove(row, withoutEntry: a, lower: lower, upper: upper)
        let shift = others.map { fromUpperSide ? $0.minimum : $0.maximum } ?? 0
        let side = (bound: fromUpperSide ? ru[row] : rl[row], rounding: fromUpperSide ? ruRounding[row] : rlRounding[row])
        let lost =
            (rest - outer).magnitude + Self.roundedAway(rest, plus: shift) + Self.roundedAway(side.bound, plus: -(rest + shift))
        // (A difference of two sums: a part of it that has left can leave a rounding below 0.)
        let theirs = Swift.max(0, others.map { fromUpperSide ? $0.minimumDoubt : $0.maximumDoubt } ?? 0)
        let theirOpen = Swift.max(0, others.map { fromUpperSide ? $0.minimumOpen : $0.maximumOpen } ?? 0)
        let open = halves + side.rounding + lost + theirOpen
        return (own + theirs / a.magnitude, open > 0 ? open * (1 + 8 * .ulpOfOne) / a.magnitude : 0)
    }

    /// The magnitude of what the sum `a + b` rounds away, exactly (Knuth's two-sum). O(1).
    private static func roundedAway(_ a: Double, plus b: Double) -> Double {
        let sum = a + b
        let part = sum - a
        return ((a - (sum - part)) + (b - part)).magnitude
    }
"""),
])
