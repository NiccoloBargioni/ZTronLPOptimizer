# Amendment 1 of the cut redesign: the design text (sections 6.5 and 6.7).
import io, sys
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
src = io.open(P, encoding="utf-8").read()

def cut(text, start, end):
    """The slice of text from the unique `start` up to (not including) the unique `end`."""
    assert text.count(start) == 1, ("start", start[:60], text.count(start))
    a = text.index(start)
    assert text.count(end, a) >= 1, ("end", end[:60])
    b = text.index(end, a)
    return a, b

# ---- 6.5: intro and steps 1-3 -------------------------------------------------------------
a, b = cut(src, "For a basic integer column with value x̄ and fraction f₀ = x̄ − ⌊x̄⌋ in [0.01, 0.99]:\n", "4. **Back-substitution.**")
new_65 = """For a basic integer column whose value has a fraction in [0.01, 0.99]:

1. **The row.** ρ = B⁻ᵀ·e_r by `btran` on a factorization of the final basis
   (`Simplex.makeFactorization(rows:)`). The basis is factored from the scaled copy of the
   LP (`Scaler.scale`, the matrix an engine factors) and ρ is unscaled afterwards: taken
   unscaled, a well-conditioned basis whose pivots lie eleven orders of magnitude apart is
   refused as singular, and every Gomory cut of the round is lost. The row is the
   combination of the problem's rows with ρ: Σ_j α_j·x_j + Σ_i α_{n+i}·s_i = 0 with
   α_j = ρᵀ·a_j for **every** structural column, the basic ones included, α_{n+i} = −ρ_i
   for every logical, and s = A·x. It holds at every point and for any ρ: nothing below
   asks how close the computed ρ is to a row of B⁻¹. For an exact ρ the basic columns
   would have 1 at the row's own column and 0 elsewhere; for the computed one they have
   what the sums give (1 + 2e-17, 5.6e-17), and those numbers are terms of the row like
   any other. (The first design left the basic columns out and covered what it left out
   by an error of the row's equation, each basic column weighed by its bounds. A basic
   column without an upper bound has no such weight: with the rows
   `x0 + x1 + 0.25·x2 + c·x3 = 2.5` and `3·x1 − K·x3 = 0`, K = 2³², c = 1 − fl(1/3)·K,
   x0 integer and x1 ≥ 0 basic, the correctly rounded ρ = (1, −fl(1/3)) leaves 2⁻⁵⁴ on x1,
   and the cut was violated at a feasible integer point by 7.9e-8, by 2.0e-5 at K = 2⁴⁰.
   And where the bounds were large the weight, taken a priori, cost rows that are sound:
   none was handed out at bounds of 1e15.)
   Each structural entry is computed to second order, as (value, low, error): the exact
   ρᵀ·a_j is value + low + θ with |θ| ≤ error. The products are taken with their
   remainders (one fused multiply-add each), the high parts are summed without loss, the
   remainders are summed into the low part, and what that last sum loses is measured and
   added up in magnitude, upward, into error; a product below 2⁻⁹⁶⁸ in magnitude, whose
   remainder is not to be trusted, adds 2⁻¹⁰⁷⁴. In a 0/±1 model nearly every entry has
   low = error = 0. An entry is left out only when all three numbers are 0. A logical's
   entry is the number −ρ_i itself, with no rounding, and is left out when it is 0.
2. **Shift.** Every column of the row is measured from a bound that holds at every
   feasible point: t_j = x_j − l_j or t_j = u_j − x_j, so that t ≥ 0 there, and the row
   becomes Σ a′_j·t_j = β with a′_j = α_j or −α_j and β = −Σ α_j·bound_j. The bounds are
   the ones the caller gives (`bounds`: the problem's own by default, the root
   propagator's when there is one; any that hold at every feasible point). For a logical
   they are the row's sides, each replaced by the row's activity over the column bounds,
   rounded outward, where that is tighter: a basic logical of a `≤` row gets a range
   that way.
   - A nonbasic column is measured from the bound its status names, and from the other
     where that one is infinite. A fixed column has no t: its term goes into β.
   - A basic column is measured from its finite bound nearer to the point, the lower on
     a tie: its t* at the LP point is then as small as it can be.
   - An integer column that has no finite bound and whose entry is an exact integer
     (low = error = 0) takes no part: α_j·x_j is an integer at every integer point and
     moves neither the fraction nor the cut. It is the x_B of the textbook derivation,
     which needs no bound.
   - Any other column k without a finite bound is eliminated, exactly. With i a row in
     which k is the only column without a finite bound, and whose logical has one, and
     q = α_k / a_ik, the vector ρ − q·e_i gives a row in which the coefficient of x_k is
     0 by algebra, not by computation. q is known as a double with a measured error ε
     (the remainder of the division, the entry's low part and its error, over |a_ik|):
     every entry of row i moves by −q·a_ij and takes ε·|a_ij| into its error, and the
     logical of row i moves by +q and takes ε. Among the rows that qualify the one with
     the largest |a_ik| is taken, the lowest on a tie. Where none qualifies the row is
     refused (`unbounded`): a coefficient that is not known to be 0, on a column that can
     go either way without limit, is covered by no relaxation (its term is a V in x_k,
     and no line lies above a V).

   t_j counts as integer when its column is integer and the bound it is measured from is
   integral; a logical is integer when its row has integral coefficients on integer
   columns only (t = s − rl or ru − s is then an integer exactly when that bound is).
   β is summed to second order like an entry ((value + low)·bound, products and sums with
   their remainders), and δ, its error, is what that sum lost, plus Σ error_j·|bound_j|,
   plus the rounding of taking the fraction: all measured, all summed upward. f₀ is the
   fraction of β and must lie in [0.01, 0.99]. It is not the fraction of the point's
   coordinate: an engine accepts a row that misses its bound by a tolerance, a tableau
   entry multiplies the miss, and a cut derived from the coordinate is not valid. Nor is
   it the fraction of the textbook's x̄ where a basic column has a large bound: 5.6e-17
   on a column measured from −1e15 moves β by 0.056, and the cut on the moved fraction
   is the valid one.
   The cut is relaxed by δ, not refused for it: a feasible integer point has its own
   fraction within δ of f₀, every γ_j(f₀) is at least (1 − δ/min(f₀, 1 − f₀)) times the
   γ_j of that fraction, and t ≥ 0, so Σ γ_j·t_j ≥ 1 − δ/min(f₀, 1 − f₀) holds at every
   such point, whatever the size of δ.
3. **Formula.** With f_j = a′_j − ⌊a′_j⌋ for integer t_j:
   γ_j = f_j / f₀ if f_j ≤ f₀, else (1 − f_j) / (1 − f₀); for continuous t_j:
   γ_j = a′_j / f₀ if a′_j ≥ 0, else −a′_j / (1 − f₀); for every t_j of the row, those of
   the basic columns included. Each γ_j is computed on the entry's value and then raised
   by e′_j / min(f₀, 1 − f₀), with e′_j = |low_j| + error_j. γ is continuous in a′ (also
   across an integer) and never steeper than 1 / min(f₀, 1 − f₀), so the raised value is
   at least the γ of the exact entry; and t_j ≥ 0, so a larger coefficient only weakens
   the cut. This covers the rounding of every entry whatever the bounds of its column,
   and no threshold decides what is noise.
   **Small terms.** The terms of the basic columns are 1e-16 of the others, and a cut
   whose coefficients span more than 1e6 is not a row for an LP (§6.7). With γ_max the
   largest γ and floor = 2e-6·γ_max, a term below the floor is either *dropped* (left
   out, and γ_j·R_j comes off the right-hand side, R_j = u_j − l_j the range of its
   column: valid because t_j ≤ R_j) or *raised* to the floor (valid because t_j ≥ 0; it
   needs no second bound). Dropping costs γ_j·(R_j − t*_j) of the cut's violation at the
   LP point and raising costs (floor − γ_j)·t*_j; the cheaper is taken, the raise on a
   tie and wherever R_j is infinite. A nonbasic column has t* = 0 and is raised for
   nothing. A basic column with a range is dropped for γ_j·R_j: 2.2e-7 for 1.1e-16 on a
   range of 2e9, and 0.2 on a range of 2e15, which is what the row can truly be off by
   over such a range.
   The cut of the row is Σ γ_j·t_j ≥ 1 − δ/min(f₀, 1 − f₀) − Σ_dropped γ_j·R_j. A row is
   refused only where no cut can come of it, with its reason, and the reasons are counted
   (CUT-07.2): `fraction` (f₀ outside the range), `unbounded`, `notFinite` (an entry, a
   product with a bound or a γ is not finite), `trivial` (the right-hand side is 0 or
   less) and `noTerm` (no term is left: the row then says that an integer equals a
   fraction, which is infeasibility, not a cut, and not for a separator to conclude from
   doubles).
"""
src = src[:a] + new_65 + src[b:]

# ---- 6.5 step 4: the bound a term is measured from -----------------------------------------
old = """4. **Back-substitution.** Replace t_j by its definition, and each logical s_i by a_iᵀ·x;
   collect terms on structural columns; move constants to the right. The products and"""
new = """4. **Back-substitution.** Replace t_j by its definition, with the bound it was measured
   from (step 2), and each logical s_i by a_iᵀ·x; collect terms on structural columns;
   move constants to the right. The right-hand side is 1 less the relaxations of steps 2
   and 3. The products and"""
assert src.count(old) == 1; src = src.replace(old, new)

# ---- 6.7: the cleaning rule -----------------------------------------------------------------
old = """A cut is **rejected** when its right-hand side or a coefficient is not finite, and when,
after dropping coefficients below 1e-12 times its largest (each
dropped term moved to the right-hand side at the bound that weakens the cut; a dropped term
on an unbounded column rejects the cut): its largest and smallest coefficients differ by
more than 1e6; it has more than max(100, n/2) terms; its efficacy is below
`cuts.minEfficacy` (1e-5). A Gomory cut's right-hand side is then relaxed by
1e-9·(1 + |lower|), beside the relaxation by its measured error (§6.5 step 2), and the"""
new = """A cut is **rejected** when its right-hand side or a coefficient is not finite. Its small
coefficients are then cleaned: with floor = 2e-6 times the largest coefficient in
magnitude, a coefficient below the floor is either *dropped* (its term moved to the
right-hand side at the bound that weakens the cut: the upper bound of its column for a
positive coefficient, the lower for a negative) or *raised* to the floor in magnitude,
about the other bound (for a positive coefficient a raised to a′ the right-hand side moves
by (a′ − a)·x_l, which is valid because x − x_l ≥ 0). Of the two the one that takes less
from the cut's violation at the point is used, dropping on a tie; where only one of the two
bounds is finite, the one it allows; a small coefficient on a column with neither bound
rejects the cut. (The first rule dropped below 1e-12 of the largest, rejected a dropped
term without a far bound, and rejected every cut with a coefficient between 1e-12 and 1e-6
of the largest: one small coefficient cost the cut.) After the cleaning the largest and
smallest coefficients differ by at most 5e5, and the cut is rejected when it has more than
max(100, n/2) terms or when its efficacy is below `cuts.minEfficacy` (1e-5). A Gomory
cut's right-hand side is then relaxed by 1e-9·(1 + |lower|), beside the relaxations of its
derivation (§6.5 steps 2 and 3), and the"""
assert src.count(old) == 1; src = src.replace(old, new)

io.open(P, "w", encoding="utf-8").write(src)
print("design text amended")
