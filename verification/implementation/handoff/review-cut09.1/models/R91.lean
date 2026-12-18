-- Review CUT-09.1: sumDownward(−(2^1022 + 3·2^970), MAX) returned 3·2^1022 − 4·2^970 (ran in Swift),
-- which is above the exact sum 3·2^1022 − 5·2^970.  MAX = 2^1024 − 2^971.
theorem r91_above :
    let x : Int := -(2^1022 + 3 * 2^970)
    let y : Int := 2^1024 - 2^971
    let returned : Int := 3 * 2^1022 - 4 * 2^970
    x + y = 3 * 2^1022 - 5 * 2^970 ∧ x + y < returned := by decide +kernel
-- 0.8x + 1.1y ≤ 1.9 in doubles: 0.8 = 3602879701896397/2^52, 1.1 = 4953959590107546/2^52,
-- 1.9 = 8556839292003942/2^52.  The weights exceed the capacity by 2^-52 (a cover of the stored row);
-- on paper 8/10 + 11/10 = 19/10 (no cover).
theorem r91_decimal :
    (3602879701896397 + 4953959590107546 : Int) = 8556839292003942 + 1 ∧
    (8 : Int) + 11 = 19 := by decide +kernel
