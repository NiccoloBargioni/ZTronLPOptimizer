# PRE-11.5: the basis

## Built
- `Presolve.swift`, `expandedBasis` (the one function behind the four forms of `expandBasis`): the step's
  arm writes the singleton `.basic` and the logical of its row `.fixed`; where duals are given, the duals of
  the removed equations are written into the function's own copy before its walk
  (`writeFreeSingletonDuals(into:)`, the call `expandDual` makes). Doc comments of `expandBasis(_:)` and
  `reduceBasis(_:)`. `reduceBasis` itself was final since PRE-11.2 (the step is among the dropped ones).
- The header of the rule file: the basis.

## Decisions
- The same statuses in all four forms: the point and the duals decide nothing for a free singleton.
- `.fixed` for the logical is the status in the problem as given: a row with equal working bounds was an
  equation there (the comment in the arm says why).
- **Reducing an expanded basis** gives the reduced basis it came from, as far as P6 goes: the step writes
  only the two statuses that `reduceBasis` drops. Reducing a basis of the problem as given in which the
  singleton is nonbasic or the row's logical basic loses those statuses: the result is a hint, as §7.6 says.

## Tests
- `freeSingletonsComeBackBasic` (the row's): 100 instances, three rule sets, four forms: m basic columns
  (count, list, no repeats); each singleton taken `.basic`, its row's logical `.fixed`; `reduceBasis` gives
  a basis of the reduced size; with P6 alone it is the basis it came from, and the expanded basis factors
  whenever the reduced one does (at least 40 such cases asked for).
- `aFreeSingletonIsBasicAndItsRowFixed`: by hand, the four forms on the one-row model, reduce after expand;
  and a singleton row whose claim, in the basis expansion with duals, reads the dual of the removed
  equation (expected statuses derived in the comment).

## Not checked
- That the second by-hand case fails without the call in `expandedBasis` is reasoned in the test's comment
  (the reduced cost would read 0.5 instead of −0.5), not run as a mutant.
- A fixed slack of the same row taken before the singleton, and a singleton row on the singleton column
  that tightened nothing: reasoned (the count is kept), no test.

## Red and green
`red.log`: the two new tests red against the placeholder (column `.free`, logical basic). `green.log`: 184 tests pass.
