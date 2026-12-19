# PRE-14.4 — the author's report of the step (its own word; 3 min 56 s by its clock)

Built: the full case in `expandedBasis` (mirrors the dual transfer; where the merged row's
logical is nonbasic at an end the removed row supplied, the removed logical is nonbasic at
the matching bound, the other bound for λ < 0, and the kept logical is basic; otherwise
the removed logical is basic) and its own case in `reduceBasis`.

Test `duplicateRowsPostsolveTheBasis`: passed. The six pairs: expected statuses with and
without duals, m basic columns, factorable, `reduceBasis` gives the reduced basis back,
the nonbasic logical's row on its bound. A merged equation with an end from each row
([5, 5]): the dual's sign picks the row; dual 0 or no duals picks the kept row. On the 100
instances, 200 bases per rule set: exchanges 9 (P7), 11 (v0.1+P7), 10 (all+P7); bases
reducing to what they came from 199, 200, 200.

Decisions the brief did not take: a `.fixed` logical of a merged equation with a dual of
0 or without duals goes to the kept row's end where there is one; the removed row's
nonbasic logical is written `.fixed` where the original row is an equation (precedent of
the forcing and singleton rows); `reduceBasis` does not restore `.fixed` for a merged
equation with one end from each row (it comes back `.atLower` or `.atUpper`).

Found and not repaired: one of 600 expanded bases (P7 alone) does not reduce to the basis
it came from; not looked into.

Not checked: `expandBasis(_:primal:)` and `expandBasis(_:duals:primal:)` with merges; an
engine on a reduced problem.
