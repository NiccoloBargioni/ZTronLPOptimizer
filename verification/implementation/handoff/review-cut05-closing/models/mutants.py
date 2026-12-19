#!/usr/bin/env python3
# Mutants of the lane sources, each run against CutTests and the end-to-end exact check.
import subprocess, sys, os, re, shutil
PKG = '/private/tmp/claude-501/s/496794050816/scratchpad/pkgclosing'
W = '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-05-closing/work'
T = PKG + '/Sources/ZTronLPBranchAndBound/Cuts/Tableau.swift'
G = PKG + '/Sources/ZTronLPBranchAndBound/Cuts/GomoryCuts.swift'
C = PKG + '/Sources/ZTronLPBranchAndBound/Cuts/Cut.swift'
M = [
 ('M01 own logical multiplier zeroed too', T, 'for i in 0..<lp.m where position[n + i] >= 0 && n + i != j { rho[i] = 0 }', 'for i in 0..<lp.m where position[n + i] >= 0 { rho[i] = 0 }'),
 ('M02 sign of a logical entry', T, 'logical.append((Int32(i), -rho[i], 0, 0))', 'logical.append((Int32(i), rho[i], 0, 0))'),
 ('M03 basic logical multipliers not zeroed', T, 'for i in 0..<lp.m where position[n + i] >= 0 && n + i != j { rho[i] = 0 }', 'for i in 0..<lp.m where position[n + i] >= 0 && n + i != j && false { rho[i] = 0 }'),
 ('M08 eliminate: logical moved by -q', G, 'guard let after = moved(before, by: q, times: 1, slack: epsilon) else { return false }', 'guard let after = moved(before, by: -q, times: 1, slack: epsilon) else { return false }'),
 ('M10 eliminate: hasBound(i) for hasBound(n + i)', G, 'guard coefficient != 0, coefficient.isFinite, hasBound(n + i) else { continue }', 'guard coefficient != 0, coefficient.isFinite, hasBound(i) else { continue }'),
 ('M11 eliminate: no epsilon on the logical', G, 'guard let after = moved(before, by: q, times: 1, slack: epsilon) else { return false }', 'guard let after = moved(before, by: q, times: 1, slack: 0) else { return false }'),
 ('M12 eliminate: no epsilon on the columns', G, 'let slack = Tableau.productUpward(epsilon, abs(coefficient))', 'let slack = 0.0 * epsilon * coefficient'),
 ('M13 shifted: low part not in beta', G, '            Tableau.addProduct(e.low, -bound, high: &high, low: &low, error: &lost)\n', ''),
 ('M14 shifted: entry errors not in delta', G, 'entryError = Tableau.sumUpward(entryError, Tableau.productUpward(e.error, abs(bound)))', 'entryError = Tableau.sumUpward(entryError, 0)'),
 ('M15 shifted: isInteger without the bound test', G, 'isInteger: flags[c] && bound == bound.rounded(), isBasic', 'isInteger: flags[c], isBasic'),
 ('M42 shifted: low part not in the term error', G, 'error: Tableau.sumUpward(abs(e.low), e.error), bound: bound', 'error: e.error, bound: bound'),
 ('M20 shifted: fixed by status alone', G, 'let isFixed = status == .fixed && lower == upper && lower.isFinite', 'let isFixed = status == .fixed && lower.isFinite'),
 ('M21 coefficients: raise not divided by M', G, 'let gamma = Tableau.sumUpward(formula, Tableau.quotientUpward(term.error, room))', 'let gamma = Tableau.sumUpward(formula, Tableau.quotientUpward(term.error, 1))'),
 ('M22 coefficients: zero gamma with error left out', G, 'if formula == 0 && term.error == 0 { continue }', 'if formula == 0 { continue }'),
 ('M25 settle: dropped by distance, not range', G, 'dropped = Tableau.sumUpward(dropped, Tableau.productUpward(gamma, term.range))', 'dropped = Tableau.sumUpward(dropped, Tableau.productUpward(gamma, term.distance))'),
 ('M41 gomoryRow: structuralColumns lp.m for lp.n', G, 'settleSmallTerms(everyTerm, structuralColumns: lp.n)', 'settleSmallTerms(everyTerm, structuralColumns: lp.m)'),
 ('M26 settle: column <= n for < n', G, 'guard gamma < floor, !(term.range == .infinity && Int(term.column) < n) else {', 'guard gamma < floor, !(term.range == .infinity && Int(term.column) <= n) else {'),
 ('M29 relaxation: divided by f0, not M', G, 'Tableau.sumUpward(Tableau.quotientUpward(valueError, GomoryCuts.divisors(of: fraction).room), dropped)', 'Tableau.sumUpward(Tableau.quotientUpward(valueError, fraction), dropped)'),
 ('M28 gomoryRow: no trivial test on the relaxation', G, 'guard cut.relaxation < 1 else { return .failure(.trivial) }', 'guard cut.relaxation < 2 else { return .failure(.trivial) }'),
 ('M30 bounds: logical lower without the activity', G, 'bounds.lower.append(lp.rl[i] > below ? lp.rl[i] : below)', 'bounds.lower.append(lp.rl[i].isNaN ? below : lp.rl[i])'),
 ('M16 shifted: range to nearest', G, 'Tableau.sumUpward(upper, -lower) : Double.infinity', 'upper - lower : Double.infinity'),
 ('M17 shifted: only the first remainder of the fraction', G, 'for remainder in [first, second, third] {', 'for remainder in [first] {'),
 ('M18 shifted: takesNoPart without low and error', G, 'flags[e.column] && !hasBound(e.column) && e.entry == e.entry.rounded() && e.low == 0 && e.error == 0', 'flags[e.column] && !hasBound(e.column) && e.entry == e.entry.rounded()'),
 ('M19 shifted: named bound even where infinite', G, 'atUpper = status == .atUpper ? upper.isFinite : !lower.isFinite', 'atUpper = status == .atUpper'),
 ('M09 eliminate: columns moved by +q', G, 'guard let next = moved(entry, by: -q, times: coefficient, slack: slack) else { return false }', 'guard let next = moved(entry, by: q, times: coefficient, slack: slack) else { return false }'),
 ('M44 eliminate: error of the eliminated entry not in epsilon', G, '        numerator = Tableau.sumUpward(numerator, eliminated.error)\n', ''),
 ('M45 eliminate: low of the eliminated entry not in epsilon', G, '        numerator = Tableau.sumUpward(numerator, abs(eliminated.low))\n', ''),
 ('M38 shifted: no second crossed test', G, '        }\n        if let column = crossed(in: row) { return .failure(.crossedBounds(column: Int32(column))) }\n\n        // 4 and 5.', '        }\n\n        // 4 and 5.'),
 ('M39 shifted: negative error accepted', G, 'guard e.entry.isFinite, e.low.isFinite, e.error.isFinite, e.error >= 0 else { return .failure(.notFinite) }', 'guard e.entry.isFinite, e.low.isFinite, e.error.isFinite else { return .failure(.notFinite) }'),
 ('M40 eliminate: logical of the row needs no bound', G, 'guard coefficient != 0, coefficient.isFinite, hasBound(n + i) else { continue }', 'guard coefficient != 0, coefficient.isFinite else { continue }'),
 ('M23 divisors: complement to nearest', G, 'let complement = Tableau.sumRemainder(1, -f0, sum: difference) < 0 ? difference.nextDown : difference', 'let complement = difference'),
 ('M27 settle: range 0 not dropped first', G, 'if term.range == 0 || droppingIsCheaper {', 'if droppingIsCheaper {'),
 ('M33 shifted: basic column from the farther bound', G, 'atUpper = !lower.isFinite || (upper.isFinite && abs(upper - value) < abs(value - lower))', 'atUpper = !lower.isFinite || (upper.isFinite && abs(upper - value) > abs(value - lower))'),
 ('M04 sumUpward to nearest', T, 'return sumRemainder(x, y, sum: s) > 0 ? s.nextUp : s', 'return s'),
 ('M05 quotientUpward to nearest', T, 'return (x.addingProduct(-q, y) > 0 || uncertain) ? q.nextUp : q', 'return uncertain ? q.nextUp : q'),
 ('M06 productUpward to nearest', T, 'return ((-p).addingProduct(x, y) > 0 || p < smallestCertifiedProduct) ? p.nextUp : p', 'return p'),
 ('M35 clean: drop and raise bounds swapped', C, 'let (dropAt, raiseAt) = a > 0 ? (xu[j], xl[j]) : (xl[j], xu[j])', 'let (dropAt, raiseAt) = a > 0 ? (xl[j], xu[j]) : (xu[j], xl[j])'),
 ('M36 clean: raised term put in with the wrong sign', C, 'Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt), dropping: -raised, at: raiseAt)', 'Cut.loweredBound(cleaned.lower, dropping: a, at: raiseAt), dropping: raised, at: raiseAt)'),
 ('M37 loweredBound: no step down', C, 'return rounded.nextDown', 'return rounded'),
 ('S01 shifted: distance not clamped at 0', G, 'distance = away > 0 ? away : 0', 'distance = away'),
 ('S03 shifted: value of a logical taken as 0', G, 'return lp.aT.range(ofColumn: c - n).reduce(0) { $0 + lp.aT.values[$1] * x[Int(lp.aT.rowIndex[$1])] }', 'return 0 * Double(lp.aT.range(ofColumn: c - n).count)'),
 ('S04 gomoryRow: dropped not finite refused as trivial', G, 'guard dropped.isFinite else { return .failure(.notFinite) }', 'guard dropped.isFinite else { return .failure(.trivial) }'),
 ('S05 coefficients: a term whose coefficient overflowed is left out', G, 'guard gamma.isFinite else { return .failure(.notFinite) }', 'guard gamma.isFinite else { continue }'),
 ('S06 coefficients: a term without a gamma is left out', G, 'guard let formula else { return .failure(.notFinite) }', 'guard let formula else { continue }'),
 ('S07 shifted: infinite valueError passes', G, 'guard valueError.isFinite else { return .failure(.notFinite) }', 'guard !valueError.isNaN else { return .failure(.notFinite) }'),
 ('S10 eliminate: highest row on a tie', G, 'guard size > most || (size == most && i < best.row) else { continue }', 'guard size > most || (size == most && i > best.row) else { continue }'),
 ('S11 eliminate: smallest pivot', G, 'guard size > most || (size == most && i < best.row) else { continue }', 'guard size < most || (size == most && i < best.row) else { continue }'),
 ('S12 eliminate: no u for an uncertified remainder', G, 'var numerator = Tableau.sumUpward(abs(remainder), remainderIsExact ? 0 : Double.leastNonzeroMagnitude)', 'var numerator = Tableau.sumUpward(abs(remainder), remainderIsExact ? 0 : 0)'),
 ('S15 settle: a term at the floor is settled too', G, 'guard gamma < floor, !(term.range == .infinity && Int(term.column) < n) else {', 'guard gamma <= floor, !(term.range == .infinity && Int(term.column) < n) else {'),
 ('S17 shifted: upper bound on a tie', G, 'abs(upper - value) < abs(value - lower))', 'abs(upper - value) <= abs(value - lower))'),
 ('S18 relaxation: sum to nearest', G, 'Tableau.sumUpward(Tableau.quotientUpward(valueError, GomoryCuts.divisors(of: fraction).room), dropped)', 'Tableau.quotientUpward(valueError, GomoryCuts.divisors(of: fraction).room) + dropped'),
 ('S19 shifted: valueError first sum to nearest', G, 'var valueError = Tableau.sumUpward(beta.error, entryError)', 'var valueError = beta.error + entryError'),
 ('S21 bounds: logical upper without the activity', G, 'bounds.upper.append(lp.ru[i] < above ? lp.ru[i] : above)', 'bounds.upper.append(lp.ru[i].isNaN ? above : lp.ru[i])'),
 ('S27 gomoryRow: the integer flags given are not handed on', G, 'switch shifted(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer) {', 'switch shifted(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: nil) {'),
 ('S28 gomoryRow: the bounds given are not handed on', G, 'switch shifted(row, lp: lp, basis: basis, x: x, bounds: bounds, integer: integer) {', 'switch shifted(row, lp: lp, basis: basis, x: x, bounds: nil, integer: integer) {'),
 ('S29 gomoryRow: basicColumn 0', G, 'basicColumn: row.basicColumn)', 'basicColumn: 0)'),
 ('S42 divisors: room is the complement', G, 'return (complement, min(f0, complement))', 'return (complement, complement)'),
 ('S45 row: an entry of 0 with an error is left out', T, 'if entry == 0 && low == 0 && error == 0 { continue }', 'if entry == 0 && low == 0 { continue }'),
 ('S50 shifted: isBasic false', G, 'isBasic: status == .basic, range: range', 'isBasic: false, range: range'),
 ('T01 logicalIsInteger: a coefficient need not be an integer', G, 'guard a.isFinite, a == a.rounded(), integerColumn[Int(lp.aT.rowIndex[p])] else { return false }', 'guard a.isFinite, integerColumn[Int(lp.aT.rowIndex[p])] else { return false }'),
 ('T02 logicalIsInteger: a column need not be an integer one', G, 'guard a.isFinite, a == a.rounded(), integerColumn[Int(lp.aT.rowIndex[p])] else { return false }', 'guard a.isFinite, a == a.rounded() else { return false }'),
 ('T03 settle: the dearer way is taken', G, 'gamma * (term.range - term.distance) < (floor - gamma) * term.distance', 'gamma * (term.range - term.distance) > (floor - gamma) * term.distance'),
 ('T04 coefficients: any valueError below 1 passes', G, 'guard shifted.valueError < room else { return .failure(.trivial) }', 'guard shifted.valueError < 1 else { return .failure(.trivial) }'),
 ('T06 clean: Gomory relaxation without the 1', C, 'cleaned.lower -= Cut.gomoryRelaxation * (1 + abs(cleaned.lower))', 'cleaned.lower -= Cut.gomoryRelaxation * abs(cleaned.lower)'),
 ('T07 gomoryRow: a relaxation of exactly 1 passes', G, 'guard cut.relaxation < 1 else { return .failure(.trivial) }', 'guard cut.relaxation <= 1 else { return .failure(.trivial) }'),
 ('T08 coefficients: a row without a term is not refused', G, 'if coefficients.isEmpty { return .failure(.noTerm) }', 'if coefficients.isEmpty { return .success(coefficients) }'),
]
only = sys.argv[1:]
log = open(W + '/mutants.log', 'a')
def say(*a):
    line = ' '.join(str(x) for x in a)
    print(line, flush=True); log.write(line + '\n'); log.flush()
for name, path, old, new in M:
    if only and name.split()[0] not in only: continue
    src = open(path).read()
    if src.count(old) != 1:
        say(name, 'NOT APPLIED: occurrences', src.count(old)); continue
    shutil.copy(path, path + '.orig')
    try:
        open(path, 'w').write(src.replace(old, new))
        env = dict(os.environ, SCRATCH_COUNT='1000', SCRATCH_PATH=W + '/dump-mutant.jsonl')
        if os.path.exists(W + '/dump-mutant.jsonl'): os.remove(W + '/dump-mutant.jsonl')
        r = subprocess.run(['swift', 'test', '--filter', 'ZTronLPBranchAndBoundTests.CutTests', '--filter', 'ZTronLPBranchAndBoundTests.ClosingScratchTests'],
                           cwd=PKG, env=env, capture_output=True, text=True)
        out = r.stdout + r.stderr
        open(W + '/mutant-' + name.split()[0] + '.log', 'w').write(out)
        if ': error: ' in out and 'Test run' not in out:
            say(name, 'BUILD ERROR'); continue
        failed = sorted(set(re.findall(r'^✘ Test (\w+)\(\) failed', out, re.M)))
        crashed = 'Test run' not in out
        e2e = '?'
        if os.path.exists(W + '/dump-mutant.jsonl') and os.path.getsize(W + '/dump-mutant.jsonl') > 0:
            c = subprocess.run(['python3', '-I', W + '/check.py', W + '/dump-mutant.jsonl'], capture_output=True, text=True)
            m1 = re.search(r'^violations (\d+)', c.stdout, re.M); m2 = re.search(r'^cuts (\d+)', c.stdout, re.M)
            e2e = 'e2e violations %s of cuts %s' % (m1.group(1) if m1 else '?', m2.group(1) if m2 else '?')
            open(W + '/mutant-' + name.split()[0] + '.check.txt', 'w').write(c.stdout + c.stderr)
        say(name, '|', ('CRASH ' if crashed else '') + ('%d CutTests fail: %s' % (len(failed), ', '.join(failed[:6])) if failed else 'SURVIVES CutTests'), '|', e2e)
    finally:
        shutil.move(path + '.orig', path)
