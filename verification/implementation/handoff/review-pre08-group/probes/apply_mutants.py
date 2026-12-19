# Puts switchable mutants (env PRE08_MUTANT) into the private copy pkg/Sources; original behaviour when unset.
import sys
base = "/private/tmp/claude-501/s/917492272677/scratchpad/review-pre08/pkg/Sources/ZTronLPCore/"
F = base + "Model/PresolveRules+ForcingRows.swift"
P = base + "Model/Presolve.swift"
M = 'Pre08Mutant.name'
edits = [
 (F, 'if atUpper ? ratio < dual : ratio > dual {', f'if ({M} == "M1" ? !atUpper : atUpper) ? ratio < dual : ratio > dual {{'),
 (F, '} else if ratio == dual, let lowest = attaining, forced.column < lowest {',
     f'}} else if {M} != "M2b", ratio == dual, let lowest = attaining, ({M} == "M2a" ? forced.column > lowest : forced.column < lowest) {{'),
 (P, 'status[n + row] = original.rl[row] == original.ru[row] ? .fixed : forcedSide',
     f'status[n + row] = original.rl[row] == original.ru[row] && {M} != "M3" ? .fixed : forcedSide'),
 (F, 'return ofTheBound == 0 || ofTheSum == 0 ? ofTheBound + ofTheSum : (ofTheBound + ofTheSum).nextUp',
     f'return ofTheBound == 0 || ofTheSum == 0 || {M} == "M4a" ? ofTheBound + ofTheSum : (ofTheBound + ofTheSum).nextUp'),
 (F, 'let reach = seen == 0 || unseen == 0 ? seen + unseen : (seen + unseen).nextUp',
     f'let reach = seen == 0 || unseen == 0 || {M} == "M4b" ? seen + unseen : (seen + unseen).nextUp'),
 (F, 'let ofTheSum = atMinimum ? activity.minFiniteError[row] : activity.maxFiniteError[row]',
     f'let ofTheSum = {M} == "M5" ? 0 : ((atMinimum != ({M} == "M5b")) ? activity.minFiniteError[row] : activity.maxFiniteError[row])'),
 (F, 'let ofTheBound = atMinimum ? ruRounding[row] : rlRounding[row]',
     f'let ofTheBound = {M} == "M16z" ? 0 : (atMinimum || {M} == "M16" ? ruRounding[row] : rlRounding[row])'),
 (P, 'let claimable = Swift.abs(reducedCost) > rounding',
     f'let claimable = {M} == "M6" || Swift.abs(reducedCost) > ({M} == "M21" ? rounding * Double(entries) / Double(entries + 1) : rounding)'),
 (P, 'if let attaining, dual.isFinite {', f'if let attaining, dual.isFinite || {M} == "M7" {{'),
 (F, 'return seen <= allowed.rounding && reach <= allowed.range',
     f'return ({M} == "M8" || seen <= allowed.rounding) && ({M} == "M8b" || reach <= allowed.range)'),
 (F, 'guard activityViolation(row: row) == nil else { return nil }',
     f'guard {M} == "M9" || activityViolation(row: row) == nil else {{ return nil }}'),
 (F, 'if upperCandidate && rl[row] <= least + tolerance', f'if upperCandidate && ({M} == "M10" || rl[row] <= least + tolerance)'),
 (F, 'if lowerCandidate && ru[row] >= most - tolerance', f'if lowerCandidate && ({M} == "M10" || ru[row] >= most - tolerance)'),
 (F, 'isRounding(lowerMiss - activity.maxFiniteLow[row], row: row, atMinimum: false)',
     f'isRounding({M} == "M11" ? lowerMiss + activity.maxFiniteLow[row] : lowerMiss - activity.maxFiniteLow[row], row: row, atMinimum: false)'),
 (F, 'isRounding(upperMiss + activity.minFiniteLow[row], row: row, atMinimum: true)',
     f'isRounding({M} == "M11b" ? upperMiss : upperMiss + activity.minFiniteLow[row], row: row, atMinimum: true)'),
 (P, '                    full[row] = dual\n', f'                    if {M} != "M13" {{ full[row] = dual }}\n'),
 (P, 'let forcedSide: BasisStatus = atUpper ? .atUpper : .atLower',
     f'let forcedSide: BasisStatus = (atUpper != ({M} == "M15")) ? .atUpper : .atLower'),
 (F, 'let upperCandidate = Swift.abs(upperMiss) <= feasibility',
     f'let upperCandidate = Swift.abs(upperMiss) <= feasibility || ({M} == "M17" && upperMiss.isFinite)'),
 (F, 'let lowerCandidate = Swift.abs(lowerMiss) <= feasibility',
     f'let lowerCandidate = Swift.abs(lowerMiss) <= feasibility || ({M} == "M17" && lowerMiss.isFinite)'),
 (P, '                if y != nil {\n                    // The row\'s dual, from the vector `expandDual` builds: the same bits.',
     f'                if y != nil || {M} == "M24" {{\n                    // The row\'s dual, from the vector `expandDual` builds: the same bits.'),
 (P, 'for forced in columns { status[forced.column] = forced.atLower ? .atLower : .atUpper }',
     f'for forced in columns {{ status[forced.column] = {M} == "M25" && original.xl[forced.column] == original.xu[forced.column] ? .fixed : (forced.atLower ? .atLower : .atUpper) }}'),
]
texts = {}
for path, old, new in edits:
    t = texts.setdefault(path, open(path).read())
    assert t.count(old) == 1, (path, old, t.count(old))
    texts[path] = t.replace(old, new)
for path, t in texts.items():
    open(path, "w").write(t)
open(base + "Pre08Mutant.swift", "w").write('import Foundation\n\nenum Pre08Mutant {\n    static let name: String = ProcessInfo.processInfo.environment["PRE08_MUTANT"] ?? ""\n}\n')
print("applied", len(edits))
