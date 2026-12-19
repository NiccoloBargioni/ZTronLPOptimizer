"""Each gap test of the PRE-11 step reviews, seen to fail on its reviewer's mutant.
usage: python3 -I mutants_pre11.py <scratch package> <log dir>
One mutant at a time in the scratch package (a copy of the checkout): the line replaced,
the gap test run, the file restored and compared with its copy. Nothing outside the scratch
package and the log directory is written."""
import pathlib, shutil, subprocess, sys
pkg = pathlib.Path(sys.argv[1]); logs = pathlib.Path(sys.argv[2]); logs.mkdir(parents=True, exist_ok=True)
RULE = "Sources/ZTronLPCore/Model/PresolveRules+FreeColumnSingletons.swift"
PRE = "Sources/ZTronLPCore/Model/Presolve.swift"
MUTANTS = [
 ("PRE-11.1-M1-nan-skipped", RULE, "guard rowActive[i], !(a.values[p] == 0) else { continue }",
  "guard rowActive[i], !(a.values[p] == 0), !a.values[p].isNaN else { continue }", 1, "aNaNBesideAGoodEntryIsCounted"),
 ("PRE-11.1-M2-rows-counted", RULE, "if row >= 0 { return nil }", "if row >= 0 && row != i { return nil }", 1, "twoEntriesInOneRowAreRefused"),
 ("PRE-11.1-M3-negzero-counted", RULE, "guard rowActive[i], !(a.values[p] == 0) else { continue }",
  "guard rowActive[i], a.values[p].bitPattern != 0 else { continue }", 1, "aStoredNegativeZeroIsNoEntry"),
 ("PRE-11.2-M1-constant-two-roundings", RULE, "let constant = c0.addingProduct(quotient, rhs)", "let constant = c0 + quotient * rhs", 1, "theConstantIsOneFusedOperation"),
 ("PRE-11.3-M5-two-quotients", PRE, "        (b - r) / a\n", "        b / a - r / a\n", 1, "theValueIsTheQuotientRoundedOnce"),
 ("PRE-11.4-M2-forcing-reads-without-p6", PRE,
  "                full[row] = forcingDual(\n                    row: row, atUpper: atUpper, columns: columns, y: full, objective: objective\n",
  "                var seen = full\n                for s in steps { if case .freeColumnSingleton(_, let r, _, _, _) = s { seen[r] = 0 } }\n                full[row] = forcingDual(\n                    row: row, atUpper: atUpper, columns: columns, y: seen, objective: objective\n",
  1, "aForcingRowReadsTheDualOfARemovedEquation"),
 ("PRE-11.5-M2-forcing-reads-no-P6-dual", PRE,
  "                    let (dual, attaining) = forcingDual(row: row, atUpper: atUpper, columns: columns, y: full)\n",
  "                    var probe = full\n                    for case .freeColumnSingleton(_, let r, _, _, _) in steps { probe[r] = 0 }\n                    let (dual, attaining) = forcingDual(row: row, atUpper: atUpper, columns: columns, y: probe)\n",
  1, "theForcingExchangeReadsTheDualOfTheRemovedEquation"),
]
def run(filter_, log):
    r = subprocess.run(["swift", "test", "--filter", filter_], cwd=pkg, capture_output=True, text=True)
    (logs / log).write_text(r.stdout + r.stderr)
    out = r.stdout + r.stderr
    passed = [l for l in out.splitlines() if l.startswith("✔ Test ") and "passed" in l]
    failed = [l for l in out.splitlines() if l.startswith("✘ Test ") and "failed after" in l]
    built = "error:" not in out or bool(passed or failed)
    return r.returncode, len(passed), len(failed), built
allf = "|".join(m[5] for m in MUTANTS)
rc, p, f, _ = run(allf, "code.log")
print(f"on the code: exit {rc}, {p} passed, {f} failed", flush=True)
for name, path, old, new, count, test in MUTANTS:
    target = pkg / path; keep = target.read_text()
    n = keep.count(old)
    if n != count:
        print(f"{name}: NOT APPLIED, {n} matches", flush=True); continue
    target.write_text(keep.replace(old, new))
    rc, p, f, built = run(test, name + ".log")
    target.write_text(keep)
    same = target.read_text() == keep
    verdict = "killed" if (f == 1 and p == 0) else ("SURVIVED" if (p == 1 and f == 0) else "UNCLEAR (build?)")
    print(f"{name}: {test}: exit {rc}, {p} passed, {f} failed: {verdict}; restored {same}", flush=True)
rc, p, f, _ = run(allf, "code-after.log")
print(f"on the code again: exit {rc}, {p} passed, {f} failed", flush=True)
