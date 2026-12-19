#!/usr/bin/env python3
"""Mutation run of the closing review of CUT-06: each mutant is one textual replacement in
GomoryCuts.swift of the copy work/pkgmut; the lane filter is run; the source is restored."""
import os, re, signal, subprocess, sys, time

ROOT = "/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-06-closing/work"
PKG = ROOT + "/pkgmut"
SRC = PKG + "/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift"
PRISTINE = ROOT + "/GomoryCuts.pristine.swift"
OUT = ROOT + "/mutants-result.txt"

M = [
 ("M01 isFree: && -> ||",
  "bounds.lower[k] == -.infinity && bounds.upper[k] == .infinity }",
  "bounds.lower[k] == -.infinity || bounds.upper[k] == .infinity }"),
 ("M02 floor of the pay = 0 (nothing is brought to 0)",
  "let floor = Cut.floorRatio * largest\n            // The sides of the cut",
  "let floor = 0 * Cut.floorRatio * largest\n            // The sides of the cut"),
 ("M03 floor of the pay doubled",
  "let floor = Cut.floorRatio * largest\n            // The sides of the cut",
  "let floor = 2 * Cut.floorRatio * largest\n            // The sides of the cut"),
 ("M04 ofTheCut: side bit swapped",
  "ofTheCut.insert(2 * (Int(term.column) - n) + (term.atUpper ? 1 : 0))",
  "ofTheCut.insert(2 * (Int(term.column) - n) + (term.atUpper ? 0 : 1))"),
 ("M05 ofTheCut: row index without - n",
  "ofTheCut.insert(2 * (Int(term.column) - n) + (term.atUpper ? 1 : 0))",
  "ofTheCut.insert(2 * Int(term.column) + (term.atUpper ? 1 : 0))"),
 ("M06 sides: a stored 0 counts as an entry",
  "for q in lp.aT.range(ofColumn: i) where lp.aT.values[q] != 0 {\n                        let j = Int(lp.aT.rowIndex[q])\n                        if j == k {",
  "for q in lp.aT.range(ofColumn: i) {\n                        let j = Int(lp.aT.rowIndex[q])\n                        if j == k {"),
 ("M07 sides: a row with an entry on a paid column is used",
  "} else if paid[j] {", "} else if paid[j] && false {"),
 ("M08 sides: entries >= 1",
  "guard entries == 1, entry.isFinite, !touchesPaid else { continue }",
  "guard entries >= 1, entry.isFinite, !touchesPaid else { continue }"),
 ("M09 sides: lower bound read at i, not n + i",
  "let (lower, upper) = (bounds.lower[n + i], bounds.upper[n + i])",
  "let (lower, upper) = (bounds.lower[i], bounds.upper[n + i])"),
 ("M10 sides: upper bound read at i, not n + i",
  "let (lower, upper) = (bounds.lower[n + i], bounds.upper[n + i])",
  "let (lower, upper) = (bounds.lower[n + i], bounds.upper[i])"),
 ("M11 sides: lower side with sigma -1",
  "row: i, sigma: 1, bound: lower, entry: entry, ofTheCut: ofTheCut.contains(2 * i)))",
  "row: i, sigma: -1, bound: lower, entry: entry, ofTheCut: ofTheCut.contains(2 * i)))"),
 ("M12 sides: upper side carries the lower bound",
  "row: i, sigma: -1, bound: upper, entry: entry, ofTheCut: ofTheCut.contains(2 * i + 1)))",
  "row: i, sigma: -1, bound: lower, entry: entry, ofTheCut: ofTheCut.contains(2 * i + 1)))"),
 ("M13 before: a side not of the cut first",
  "if s.ofTheCut != t.ofTheCut { return s.ofTheCut }",
  "if s.ofTheCut != t.ofTheCut { return t.ofTheCut }"),
 ("M14 before: the smaller entry first",
  "return abs(s.entry) > abs(t.entry) }", "return abs(s.entry) < abs(t.entry) }"),
 ("M15 before: the higher row first",
  "if s.row != t.row { return s.row < t.row }", "if s.row != t.row { return s.row > t.row }"),
 ("M16 before: the upper side first",
  "return s.sigma > t.sigma", "return s.sigma < t.sigma"),
 ("M17 pass: no guard on c, E finite and E >= 0",
  "guard c.isFinite, error.isFinite, error >= 0 else { return .notFinite }\n                let usable",
  "guard true else { return .notFinite }\n                let usable"),
 ("M18 pass: .unbounded names column k + 1",
  "else { return .unbounded(column: Int32(k)) }", "else { return .unbounded(column: Int32(k) + 1) }"),
 ("M19 high to nearest",
  "let high = Tableau.sumUpward(c, error)          // ", "let high = c + error          // "),
 ("M20 low to nearest",
  "let low = -Tableau.sumUpward(-c, error)         // ", "let low = c - error         // "),
 ("M21 floor test ignores E",
  "if Tableau.sumUpward(abs(c), error) < floor {", "if abs(c) < floor {"),
 ("M22 known sign: low > 0",
  "if low >= 0, let down {", "if low > 0, let down {"),
 ("M23 known sign: high < 0",
  "} else if high <= 0, let up {", "} else if high < 0, let up {"),
 ("M24 two pays: the first pay left out",
  "pay(column: k, by: up, to: high, lp: lp)\n                        pay(column: k, by: down, to: 0, lp: lp)",
  "pay(column: k, by: down, to: 0, lp: lp)"),
 ("M25 step 4: target on the wrong side",
  "to: preferred.raises ? high : low, lp: lp) }", "to: preferred.raises ? low : high, lp: lp) }"),
 ("M26 step 4: target is the stored coefficient itself",
  "to: preferred.raises ? high : low, lp: lp) }", "to: c, lp: lp) }"),
 ("M27 pay: distance with the sides swapped",
  "let distance = side.raises ? Tableau.sumUpward(target, -c) : Tableau.sumUpward(c, -target)",
  "let distance = side.raises ? Tableau.sumUpward(c, -target) : Tableau.sumUpward(target, -c)"),
 ("M28 pay: multiplier without + E",
  "Tableau.quotientUpward(Tableau.sumUpward(distance, error), abs(side.entry))",
  "Tableau.quotientUpward(distance, abs(side.entry))"),
 ("M29 pay: multiplier to nearest",
  "Tableau.quotientUpward(Tableau.sumUpward(distance, error), abs(side.entry))",
  "(Tableau.sumUpward(distance, error) / abs(side.entry))"),
 ("M30 pay: product on another column to nearest",
  "coefficientError[j], Tableau.productUpward(multiplier, abs(lp.aT.values[q])))",
  "coefficientError[j], multiplier * abs(lp.aT.values[q]))"),
 ("M31 pay: the constant is not charged",
  "constantError = Tableau.sumUpward(constantError, Tableau.productUpward(multiplier, abs(side.bound)))",
  "constantError = Tableau.sumUpward(constantError, 0 * Tableau.productUpward(multiplier, abs(side.bound)))"),
 ("M32 pay: the stored coefficient is not moved",
  "(coefficient[k], coefficientError[k]) = (target, 0)", "(coefficient[k], coefficientError[k]) = (c, 0)"),
 ("M33 pay: the other columns are not charged",
  "coefficientError[j], Tableau.productUpward(multiplier, abs(lp.aT.values[q])))",
  "coefficientError[j], 0 * Tableau.productUpward(multiplier, abs(lp.aT.values[q])))"),
 ("M34 gomoryCut: the pay gets the problem's bounds, not those handed in",
  "substitution.payFreeColumns(of: gomory, lp: lp, bounds: bounds)",
  "substitution.payFreeColumns(of: gomory, lp: lp, bounds: GomoryCuts.bounds(of: lp))"),
 ("M35 gomoryCut: weakenedCut gets the problem's bounds, not those handed in",
  "return weakenedCut(of: substitution, row: gomory, bounds: bounds)\n        }.flatMap",
  "return weakenedCut(of: substitution, row: gomory, bounds: GomoryCuts.bounds(of: lp))\n        }.flatMap"),
 ("M36 gomoryCut: the refusal of the pay is ignored",
  "if let refusal = substitution.payFreeColumns(of: gomory, lp: lp, bounds: bounds) {\n                return .failure(refusal)\n            }",
  "_ = substitution.payFreeColumns(of: gomory, lp: lp, bounds: bounds)"),
 ("M37 pay: constant charged with the side's bound to nearest",
  "constantError = Tableau.sumUpward(constantError, Tableau.productUpward(multiplier, abs(side.bound)))",
  "constantError = Tableau.sumUpward(constantError, multiplier * abs(side.bound))"),
 ("M38 sides: an equality row has its lower side only",
  "if upper.isFinite {\n                        result.append(RowSide(",
  "if upper.isFinite, !lower.isFinite {\n                        result.append(RowSide("),
 ("M39 pass: paid[k] not set",
  "paid[k] = true", "paid[k] = false"),
 ("M40 pay: a stored 0 or the column itself is charged like an entry (other columns: no != 0 filter)",
  "where Int(lp.aT.rowIndex[q]) != k && lp.aT.values[q] != 0 {",
  "where Int(lp.aT.rowIndex[q]) != k {"),
 ("M41 known sign: paid by the preferred side instead of the down side",
  "if low >= 0, let down {\n                        pay(column: k, by: down, to: 0, lp: lp)",
  "if low >= 0, let down {\n                        pay(column: k, by: preferred, to: 0, lp: lp)"),
 ("M42 two pays: second pay by the up side",
  "pay(column: k, by: up, to: high, lp: lp)\n                        pay(column: k, by: down, to: 0, lp: lp)",
  "pay(column: k, by: up, to: high, lp: lp)\n                        pay(column: k, by: up, to: 0, lp: lp)"),
 ("M43 largest taken after nothing: floor from the smallest coefficient magnitude 0 (largest never updated)",
  "for c in coefficient where abs(c) > largest { largest = abs(c) }\n            let floor",
  "for c in coefficient where abs(c) > largest { largest = abs(c); break }\n            let floor"),
 ("M44 clean gets the problem's upper bounds, not those handed in",
  "upper: Array(bounds.upper[..<lp.n]))", "upper: lp.xu)"),
]

def run(cmd, timeout):
    p = subprocess.Popen(cmd, cwd=PKG, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                         start_new_session=True)
    try:
        out, _ = p.communicate(timeout=timeout)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, _ = p.communicate()
        return "timeout", out

def main():
    if not os.path.exists(PRISTINE):
        open(PRISTINE, "w").write(open(SRC).read())
    pristine = open(PRISTINE).read()
    only = sys.argv[1:]
    with open(OUT, "a") as log:
        for name, old, new in M:
            if only and not any(name.startswith(o) for o in only):
                continue
            count = pristine.count(old)
            if count != 1:
                log.write(f"{name}: NOT APPLIED (old text occurs {count} times)\n"); log.flush(); continue
            open(SRC, "w").write(pristine.replace(old, new))
            start = time.time()
            code, out = run(["swift", "test", "--filter", "ZTronLPBranchAndBoundTests.CutTests"], 420)
            failed = sorted(set(re.findall(r"^✘ Test (\S+?)\(\) ", out, re.M)))
            errors = len(re.findall(r": error: ", out))
            summary = re.findall(r"^[✔✘] Test run.*$", out, re.M)
            crashed = "Fatal error" in out or "error: Exited with" in out
            if code == "timeout":
                verdict = "KILLED (timeout: hang)"
            elif failed:
                verdict = f"KILLED by {len(failed)} test(s): " + ", ".join(failed[:6]) + (" ..." if len(failed) > 6 else "")
            elif crashed or (code != 0 and not summary):
                verdict = "KILLED (crash or build error): " + " | ".join(re.findall(r"^.*(?:Fatal error|error:).*$", out, re.M)[:2])
            elif code == 0:
                verdict = "SURVIVES"
            else:
                verdict = f"?? exit {code}"
            log.write(f"{name}: {verdict}  [{summary[-1] if summary else ''}] ({time.time() - start:.0f} s)\n")
            log.flush()
    open(SRC, "w").write(pristine)

main()
