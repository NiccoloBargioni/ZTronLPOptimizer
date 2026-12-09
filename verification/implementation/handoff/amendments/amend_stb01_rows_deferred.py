# 2026-12-05, after STB-01.2: the two additions that amend_stb01_rows.py wrote into §4.1 were put
# to the owner, who answered "let's document it as a decision for later, I won't decide now".
# This script documents the decision as open: §13.17 item 11 of the specification, the list of
# decisions in HANDOFF.md, the notes, and a line in the journal. No rule, row or code changes.
import io, json, datetime
ROOT = "/Users/admin/Documents/ZTronLPOptimizer/"
def amend(path, pairs):
    src = io.open(ROOT + path, encoding="utf-8").read()
    for old, new in pairs:
        assert src.count(old) == 1, (path, old[:70], src.count(old))
        src = src.replace(old, new)
    io.open(ROOT + path, "w", encoding="utf-8").write(src)

# ---- the specification: an open question for the author ----------------------------------------
amend("SPECIFICATION-v0.2.md", [("""    sides really cross. The option: 2·max(τ, 0)·u_i in the threshold, which only weakens the
    test (it reports fewer rows; τ ≥ 0 is left as it is). Should the test stay as it is at
    τ < 0, or take the option?
""", """    sides really cross. The option: 2·max(τ, 0)·u_i in the threshold, which only weakens the
    test (it reports fewer rows; τ ≥ 0 is left as it is). Should the test stay as it is at
    τ < 0, or take the option?
11. **What `rayCheck`'s row test does where doubles leave §4.1** (STB-01.2; built, and written
    into §4.1 and the row by `verification/implementation/handoff/amendments/amend_stb01_rows.py`;
    put to the author on Dec 5, 2026, who left it for later). Over exact numbers s_i is
    always finite. In doubles a row whose terms reach beyond 1.8·10³⁰⁸ has s_i = +∞, and
    `(A·r)_i ≤ τ·s_i` as written then passes whatever the row does: `1e308·x + 1e308·y ≤ 1`
    lets (1, 1) through. As built, a row with a bound whose s_i is not finite fails with +∞
    at every τ above 0. The cost: the row of a true ray is refused as well
    (`1e308·x + 1e308·y ≥ 0` along (1, 1); it passes at τ = 0), as the objective test already
    does where its own terms overflow. No model of the sweep has such numbers. With it goes a
    clarification that changes no formula: a row with no bound is not read, so a NaN or an
    overflow in it refuses nothing. The option: the formula as written, under which a row of
    such terms passes. Going back is one guard in `Sources/ZTronLPCore/Model/RayCheck.swift`,
    the two sentences added to §4.1 and the one added to row STB-01.2, and the tests
    `theSumsOfARowHaveTheLimitsOfDoubles` (its 1e308 cases) and
    `aRowIsMeasuredByTheSizeOfItsTermsNotByItsSum`. Should the row test stay as built, or
    follow the formula as written? The same script reworded the row's check, "with the row
    an equality only multiples of (1,1) pass", to what holds with a tolerance (scaled entries
    more than 2τ apart never pass; `g4_equality_within_tolerance`,
    `g5_near_diagonal_passes`): is that wording accepted?
""")])

# ---- HANDOFF.md: the list of decisions taken without the owner ---------------------------------
amend("verification/implementation/HANDOFF.md", [("""3. Still open from the start: gates G3, G4 and G5 need G0, which needs groups outside
   Sections 6 and 7 (BEN-03, DEF-00, DEF-04, DEF-13). In scope or not?
""", """3. Still open from the start: gates G3, G4 and G5 need G0, which needs groups outside
   Sections 6 and 7 (BEN-03, DEF-00, DEF-04, DEF-13). In scope or not?
4. `rayCheck`'s row test where doubles leave §4.1 (STB-01.2, done on 2026-12-05 at the owner's
   request, outside the three lanes; `handoff/amendments/amend_stb01_rows.py`): a row with a
   bound whose terms have a size that is not finite is refused at every τ above 0, a row with
   no bound is not read, and the row's check says "more than 2τ apart never pass" where it
   said "only multiples of (1,1) pass". Put to the owner on 2026-12-05; their answer: "let's
   document it as a decision for later, I won't decide now". It is §13.17 item 11 of the
   specification, with the cost and what going back takes. Until they decide, the code, §4.1
   and the row stay as amended; do not ask again unless they raise it. Apart from it, and
   left for later as well ("Not now", 2026-12-05): the repair of findings F1 to F3 of the
   rule itself (`NOTES.md`, section `rayCheck`), on which STB-01.3 and STB-01.4 depend.
""")])

# ---- NOTES.md -------------------------------------------------------------------------------------
amend("verification/implementation/NOTES.md", [("""- **Two things the spec did not say, decided by the orchestrator and written into §4.1 and the
  row** (`handoff/amendments/amend_stb01_rows.py`, text only, not put to the owner yet):
""", """- **Two things the spec did not say, decided by the orchestrator and written into §4.1 and the
  row** (`handoff/amendments/amend_stb01_rows.py`, text only). Put to the owner on 2026-12-05,
  who left the decision for later ("let's document it as a decision for later, I won't decide
  now"): it is §13.17 item 11 of the specification and item 4 of HANDOFF.md's decisions. Until
  then they stay as built:
""")])

# ---- the journal ----------------------------------------------------------------------------------
line = {"step": "STB-01.2", "event": "note",
        "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "The amendment amend_stb01_rows.py was put to the owner after the step (a row with a bound whose "
                "s_i is not finite refused at every τ above 0; a row with no bound not read; the reworded check "
                "of the row). The owner's answer: 'let's document it as a decision for later, I won't decide "
                "now'. Documented as open by handoff/amendments/amend_stb01_rows_deferred.py: §13.17 item 11 of "
                "the specification (the cost, the option, what going back takes), item 4 of the decisions in "
                "HANDOFF.md, NOTES.md. No rule, row or code changes; the code, §4.1 and the row stay as amended "
                "until the owner decides. Lint run after this script."}
with io.open(ROOT + "verification/implementation/STEPS.jsonl", "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("documented")
