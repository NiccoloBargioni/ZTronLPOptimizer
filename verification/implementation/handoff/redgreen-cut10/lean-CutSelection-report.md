# CutSelection.lean (group CUT-10, proved before any code): the Lean agent's report (Opus 5.5 · high; 102,543 tokens, 7 tool calls, 5.1 minutes)

I've written `CutSelection.lean` and it compiles cleanly with no warnings. All eight S-theorems are proved, plus a counterexample to R4 as R1 is written. Your statements are true as given (two places I proved them under weaker hypotheses). The one claim that fails is R4 itself under first-wins (S4).

**File:** `/private/tmp/claude-501/s/496794050816/scratchpad/lean-select/CutSelection.lean`, 590 lines. It uses core Lean 4.36 only, exact `Rat`/`Int`/`Nat`/`List` arithmetic, and contains no `sorry` and no `axiom`.

**`lean CutSelection.lean` output and exit code:** exit 0. The output is only the `#print axioms` lines:
```
'CutSelection.S1_irrefl' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S1_trans' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S1_tri' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S1_total' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S2_sorted_perm_eq' depends on axioms: [propext]
'CutSelection.S2_before' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S3_refl' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S3_symm' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S3_not_trans' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S4_ABC' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S4_BAC' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S4_order_dependent' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S5a' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S5b' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S6a' depends on axioms: [propext, Quot.sound]
'CutSelection.S6b' depends on axioms: [propext, Quot.sound]
'CutSelection.S6c' depends on axioms: [propext, Quot.sound]
'CutSelection.S7' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S7_isort' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S8' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S8_isort' depends on axioms: [propext, Classical.choice, Quot.sound]
'CutSelection.S8_eval' depends on axioms: [propext, Classical.choice, Quot.sound]
```
These are only Lean's three standard axioms. There is no `sorryAx` and no `Lean.ofReduceBool`, because the evaluations use `decide +kernel`, not `native_decide`.

## Model

- **`Cut`:** a structure with exactly the five fields, `deriving DecidableEq, Repr`. `Cut.ext5` proves that equality in the five fields is equality as structures.
- **`near`:** `near eps a b := qabs (a - b) ≤ eps * max (qabs a) (qabs b)`, where `qabs q := if q < 0 then -q else q`.
- **`nearList`:** both lists empty, or heads `near` and tails `nearList`. This gives "same length and pairwise near".
- **`identical`:** `identical eps a b := a.columns = b.columns ∧ nearList eps a.coefficients b.coefficients ∧ near eps a.lower b.lower`. Efficacy and family are ignored, as in R1.
- **`lexLt lt`:** `[] < x::xs`; `x::xs < y::ys` when `lt x y ∨ (x = y ∧ lexLt lt xs ys)`. So a proper prefix comes first.
- **`before`:** a nested lexicographic pair order on `key c = (efficacy, family, columns, lower, coefficients)`. Efficacy uses the reversed `<`; family uses Nat `<`; columns use `lexLt` on Int; lower uses Rat `<`; coefficients use `lexLt` on Rat. `before_iff` gives the written-out form by `Iff.rfl`:
```lean
theorem before_iff (a b : Cut) : before a b ↔
    (b.efficacy < a.efficacy ∨ (a.efficacy = b.efficacy ∧
      (a.family < b.family ∨ (a.family = b.family ∧
        (lexLt (· < ·) a.columns b.columns ∨ (a.columns = b.columns ∧
          (a.lower < b.lower ∨ (a.lower = b.lower ∧
            lexLt (· < ·) a.coefficients b.coefficients))))))))
```
- **`addFirstWins` and `addAll`:**
  - `addFirstWins eps pool c := if pool.any (fun d => decide (identical eps d c)) then pool else pool ++ [c]`
  - `addAll eps l := l.foldl (addFirstWins eps) []`
- **`select`:** `select tp cap l := selectAux tp cap [] l`. At each cut: if `cap ≤ kept.length`, stop with `kept`. Otherwise, if `kept.any (fun k => tp k c)`, skip the cut; else append it.
- **`dedupeSorted`:** the same walk, dropping a cut when `kept.any (fun k => decide (identical eps k c))`.
- **`isort`:** insertion sort by `before`.

## Final statements

```lean
theorem S1_irrefl (a : Cut) : ¬ before a a
theorem S1_trans (a b c : Cut) : before a b → before b c → before a c
theorem S1_tri (a b : Cut) : before a b ∨ before b a ∨
    (a.efficacy = b.efficacy ∧ a.family = b.family ∧ a.columns = b.columns ∧
      a.lower = b.lower ∧ a.coefficients = b.coefficients)
theorem S1_total (a b : Cut) : before a b ∨ before b a ∨ a = b

theorem S2_sorted_perm_eq {α : Type} (lt : α → α → Prop) (hirr : ∀ a, ¬ lt a a)
    (htr : ∀ a b c, lt a b → lt b c → lt a c) :
    ∀ (l₁ l₂ : List α), l₁.Perm l₂ → l₁.Pairwise lt → l₂.Pairwise lt → l₁ = l₂
theorem S2_before (l₁ l₂ : List Cut) (hp : l₁.Perm l₂) (h1 : l₁.Pairwise before)
    (h2 : l₂.Pairwise before) : l₁ = l₂

theorem S3_refl (eps a : Rat) (heps : 0 ≤ eps) : near eps a a
theorem S3_symm (eps a b : Rat) : near eps a b → near eps b a
theorem S3_not_trans :
    near (1 / 10 ^ 9) 1 (1 + 8 / 10 ^ 10) ∧
    near (1 / 10 ^ 9) (1 + 8 / 10 ^ 10) (1 + 16 / 10 ^ 10) ∧
    ¬ near (1 / 10 ^ 9) 1 (1 + 16 / 10 ^ 10)

-- epsR = 1/10^9; cutA/B/C = ⟨1, 0, [0], 0, [1]⟩, ⟨1, 0, [0], 0, [1 + 8/10^10]⟩, ⟨1, 0, [0], 0, [1 + 16/10^10]⟩
theorem S4_ABC : addAll epsR [cutA, cutB, cutC] = [cutA, cutC]
theorem S4_BAC : addAll epsR [cutB, cutA, cutC] = [cutB]
theorem S4_order_dependent :
    (addAll epsR [cutA, cutB, cutC]).length = 2 ∧ (addAll epsR [cutB, cutA, cutC]).length = 1

theorem S5a (eps : Rat) (heps : 0 ≤ eps) (l : List Cut)
    (hd : ∀ a ∈ l, ∀ b ∈ l, a ≠ b → ¬ identical eps a b) :
    (∀ c, c ∈ addAll eps l ↔ c ∈ l) ∧ (addAll eps l).Nodup
theorem S5b (eps : Rat) (heps : 0 ≤ eps) (l₁ l₂ : List Cut)
    (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    (addAll eps l₁).Perm (addAll eps l₂)

theorem S6a (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut) :
    (select tp cap l).Sublist l ∧ (select tp cap l).length ≤ cap
theorem S6b (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut) :
    (select tp cap l).Pairwise (fun x y => tp x y = false)
theorem S6c (tp : Cut → Cut → Bool) (cap : Nat) (l : List Cut)
    (h : l.Pairwise (fun x y => tp x y = false)) : select tp cap l = l.take cap

theorem S7 (sort : List Cut → List Cut) (hperm : ∀ l, (sort l).Perm l)
    (hsort : ∀ l, l.Nodup → (sort l).Pairwise before)
    (tp : Cut → Cut → Bool) (cap : Nat) (eps : Rat) (heps : 0 ≤ eps) (l₁ l₂ : List Cut)
    (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    select tp cap (sort (addAll eps l₁)) = select tp cap (sort (addAll eps l₂))
theorem S7_isort (tp : Cut → Cut → Bool) (cap : Nat) (eps : Rat) (heps : 0 ≤ eps)
    (l₁ l₂ : List Cut) (hsame : ∀ c, c ∈ l₁ ↔ c ∈ l₂)
    (hd : ∀ a ∈ l₁, ∀ b ∈ l₁, a ≠ b → ¬ identical eps a b) :
    select tp cap (isort (addAll eps l₁)) = select tp cap (isort (addAll eps l₂))

theorem S8 (sort : List Cut → List Cut) (hperm : ∀ l, (sort l).Perm l)
    (hsort : ∀ l, l.Nodup → (sort l).Pairwise before) (eps : Rat) (l₁ l₂ : List Cut)
    (hp : l₁.Perm l₂) (hn : l₁.Nodup) :
    dedupeSorted eps (sort l₁) = dedupeSorted eps (sort l₂)
theorem S8_isort (eps : Rat) (l₁ l₂ : List Cut) (hp : l₁.Perm l₂) (hn : l₁.Nodup) :
    dedupeSorted eps (isort l₁) = dedupeSorted eps (isort l₂)
theorem S8_eval :   -- all 6 orders of cutA, cutB, cutC
    dedupeSorted epsR (isort [cutA, cutB, cutC]) = [cutA, cutC] ∧ ... (6 conjuncts, each = [cutA, cutC])
```

`isort` is proved to meet the two `sort` hypotheses (`isort_perm`, `isort_sorted`). So `S7_isort` and `S8_isort` hold with no hypothesis on `sort`.

## Hypotheses added or strengthened

1. **`0 ≤ eps`** is needed for `S3_refl`, `S5`, and `S7`. Without it, a cut is not `identical` to itself, and an exact repeat would be stored twice.
2. **The `sort` hypothesis is stated as `l.Nodup → (sort l).Pairwise before`.** This is your "no two members equal in all five fields", read as positions: since `Cut` has only the five fields, that is the same as `Nodup` (via `Cut.ext5`, `S1_total`). Cuts are compared as structures (`=`), and that is equivalent to comparing field by field. The same reading gives S8's `l₁.Nodup`.
3. **S7 needs:**
   - `0 ≤ eps`;
   - same members (`hsame`);
   - "no two distinct members identical", on `l₁` only (for `l₂` it follows from `hsame`);
   - the two `sort` hypotheses.

   It does not need `DecidableEq Cut`. That instance is derived only so the `decide +kernel` evaluations can compare lists.
4. **S6c is proved under a weaker hypothesis:** `l.Pairwise (fun x y => tp x y = false)`, i.e. only earlier-against-later pairs, not every pair. That makes it a stronger theorem.
5. **S6b's "the later against each earlier" is `tp earlier later = false`,** stated as `Pairwise` on the result. It matches `select`, which tests `tp k c` with `k` already kept.

## What is false or not as written

- **R4 for R1 as written (S4).** With eps = 1/10^9, `addAll [A, B, C] = [A, C]`, two cuts. `addAll [B, A, C] = [B]`, one cut. The members are the same but the pools differ in size, and the kept representative differs too (A versus B).
- **S1 to S8 are all proved as stated.**
- **The S8 evaluation** gives `[A, C]` for every one of the 6 insertion orders.
- **On S8, the dedupe is still non-transitive.** A and C are both kept even though each is near B. It is order-free only because it runs on the canonical sorted order. Among identical cuts it keeps the one that sorts first, which is the higher-efficacy one, since `identical` ignores efficacy and family.
- **S5/S7 hold only when R1 drops nothing but exact repeats.** Their hypothesis says no two distinct added cuts are `identical`. Whenever near-identical cuts do occur, R4 is not guaranteed for first-wins. S8, which dedupes after sorting, needs only `Nodup`.
