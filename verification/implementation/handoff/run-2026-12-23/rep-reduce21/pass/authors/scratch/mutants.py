# The one-line changes of the kit's source files. `python3 -I mutants.py instrument`: PKG gets every change behind a
# switch that the environment names (ZZ_MUTANT), for one build that runs them all; `write`: one folder for each, with the
# changed file at its path, made from the clean files; `clean`: PKG gets the clean files back.
import sys, os, shutil
S='/private/tmp/claude-501/s/523035753280/scratchpad/run/rep-reduce21/'
PKG='/private/tmp/claude-501/s/523035753280/scratchpad/run/lane/pkg/'
D='Sources/ZTronLPCore/Model/'
E,W,R='PresolveRules+EndDoubt.swift','PresolveWorkspace.swift','PresolveRules+MILP.swift'
P4,DU,F='PresolveRules+DominatedColumns.swift','PresolveRules+DuplicateColumns.swift','PresolveRules+ForcingRows.swift'
ALL=(E,W,R,P4,DU,F)
on=lambda n:f'ZZSwitch.on("{n}")'
# name: [(file, old, new, instrumented)]
M={
 'every-end':[(R,'let coarse = tightensWhereItRemoves ? coarseEnd / load : .infinity','let coarse = tightensWhereItRemoves ? Double(0) : .infinity',
   'let coarse = ZZSwitch.on("fix-out") ? .infinity : ZZSwitch.on("every-end") ? 0 : tightensWhereItRemoves ? coarseEnd / load : .infinity')],
 'run-half':[(R,'let moved = (plain.lower - known.lower).nextDown','let moved = (plain.lower - open.lower).nextDown',
   'let moved = (plain.lower - (ZZSwitch.on("run-half") ? open.lower : known.lower)).nextDown'),
   (R,'let moved = (plain.upper + known.upper).nextUp','let moved = (plain.upper + open.upper).nextUp',
   'let moved = (plain.upper + (ZZSwitch.on("run-half") ? open.upper : known.upper)).nextUp')],
 'beyond':[(R,'if moved <= xu[column] { lower = improves(moved, column: column, isLower: true) ? moved : xl[column] }',
   'if true { lower = improves(moved, column: column, isLower: true) ? moved : xl[column] }',
   'if moved <= xu[column] || ZZSwitch.on("beyond") { lower = improves(moved, column: column, isLower: true) || ZZSwitch.on("worth") ? moved : xl[column] }'),
   (R,'if moved >= xl[column] { upper = improves(moved, column: column, isLower: false) ? moved : xu[column] }',
   'if true { upper = improves(moved, column: column, isLower: false) ? moved : xu[column] }',
   'if moved >= xl[column] || ZZSwitch.on("beyond") { upper = improves(moved, column: column, isLower: false) || ZZSwitch.on("worth") ? moved : xu[column] }')],
 'worth':[(R,'if moved <= xu[column] { lower = improves(moved, column: column, isLower: true) ? moved : xl[column] }',
   'if moved <= xu[column] { lower = moved }',None),
   (R,'if moved >= xl[column] { upper = improves(moved, column: column, isLower: false) ? moved : xu[column] }',
   'if moved >= xl[column] { upper = moved }',None)],
 'meet-always':[(R,'if gap * load <= feasibility || gap <= CompiledLP.roundingFloorUnits * one.ulp { (lower, upper) = (one, one) }',
   'if true { (lower, upper) = (one, one) }',
   'if (gap * load <= feasibility && !ZZSwitch.on("meet-units")) || (gap <= CompiledLP.roundingFloorUnits * one.ulp && !ZZSwitch.on("meet-tolerance")) || ZZSwitch.on("meet-always") { (lower, upper) = (one, one) }')],
 'meet-units':[(R,'if gap * load <= feasibility || gap <= CompiledLP.roundingFloorUnits * one.ulp { (lower, upper) = (one, one) }',
   'if gap <= CompiledLP.roundingFloorUnits * one.ulp { (lower, upper) = (one, one) }',None)],
 'meet-tolerance':[(R,'if gap * load <= feasibility || gap <= CompiledLP.roundingFloorUnits * one.ulp { (lower, upper) = (one, one) }',
   'if gap * load <= feasibility { (lower, upper) = (one, one) }',None)],
 'engine-known':[(W,'return atUpper ? Swift.min((plain + end.open).nextUp, bound) : Swift.max((plain - end.open).nextDown, bound)',
   'return atUpper ? Swift.min((plain + end.known).nextUp, bound) : Swift.max((plain - end.known).nextDown, bound)',
   'let room = ZZSwitch.on("engine-known") || ZZSwitch.on("fix-out") ? end.known : end.open\n        if ZZSwitch.on("cap") { return atUpper ? (plain + room).nextUp : (plain - room).nextDown }\n        return atUpper ? Swift.min((plain + room).nextUp, bound) : Swift.max((plain - room).nextDown, bound)')],
 'cap':[(W,'return atUpper ? Swift.min((plain + end.open).nextUp, bound) : Swift.max((plain - end.open).nextDown, bound)',
   'return atUpper ? (plain + end.open).nextUp : (plain - end.open).nextDown',None)],
 'kept':[(W,'end.written == (atUpper ? xu[column] : xl[column]), !end.isKept','end.written == (atUpper ? xu[column] : xl[column])',
   'end.written == (atUpper ? xu[column] : xl[column]), !end.isKept || ZZSwitch.on("kept")')],
 'upward':[(R,'open > 0 ? open * upward / a.magnitude : 0','open > 0 ? open / a.magnitude : 0',
   'open > 0 ? open * (ZZSwitch.on("upward") ? 1 : upward) / a.magnitude : 0')],
 'placed-open':[(W,'return Swift.min(distance, end.rounded)','return Swift.min(distance, end.open)',None)],
 'placed-distance':[(W,'return Swift.min(distance, end.rounded)','return distance',
   'return ZZSwitch.on("placed-distance") ? distance : ZZSwitch.on("placed-nothing") ? 0 : Swift.min(distance, ZZSwitch.on("placed-open") ? end.open : end.rounded)'),
   (W,'guard tightensWhereItRemoves, let end = standingEnd(column: column, atUpper: atUpper),','guard tightensWhereItRemoves, let end = standingEnd(column: column, atUpper: atUpper),',
   'guard tightensWhereItRemoves, !ZZSwitch.on("fix-out"), let end = standingEnd(column: column, atUpper: atUpper),')],
 'placed-nothing':[(W,'return Swift.min(distance, end.rounded)','return 0',None)],
 'dominated-distance':[(P4,'placedRounding(leaving, column: j, atUpper: upper)','(leaving - (upper ? xu[j] : xl[j])).magnitude',
   'ZZSwitch.on("dominated-distance") ? (leaving - (upper ? xu[j] : xl[j])).magnitude : placedRounding(leaving, column: j, atUpper: upper)')],
 'duplicate-distance':[(DU,'let moved = placedRounding(value, column: fixed, atUpper: atUpper)','let moved = (value - (atUpper ? xu[fixed] : xl[fixed])).magnitude',
   'let moved = ZZSwitch.on("duplicate-distance") ? (value - (atUpper ? xu[fixed] : xl[fixed])).magnitude : placedRounding(value, column: fixed, atUpper: atUpper)')],
 'forced-distance':[(F,'placedRounding(column.value, column: j, atUpper: !column.atLower)','(column.value - (column.atLower ? xl[j] : xu[j])).magnitude',
   'ZZSwitch.on("forced-distance") ? (column.value - (column.atLower ? xl[j] : xu[j])).magnitude : placedRounding(column.value, column: j, atUpper: !column.atLower)')],
 'forcing-bounds':[(F,'let slack = forcingSlack(row: row, atMinimum: atUpper)\n        if','let slack = 0.0\n        if',
   'let slack = ZZSwitch.on("forcing-bounds") ? 0 : ZZSwitch.on("forcing-near") ? .infinity : forcingSlack(row: row, atMinimum: atUpper)\n        if')],
 'forcing-near':[(F,'let slack = forcingSlack(row: row, atMinimum: atUpper)\n        if','let slack = Double.infinity\n        if',None)],
 'inherited':[(R,'let open = halves + side.rounding + lost + theirOpen','let open = halves + side.rounding + lost',
   'let open = (ZZSwitch.on("no-halves") ? 0 : halves) + (ZZSwitch.on("run-side") ? 0 : side.rounding) + (ZZSwitch.on("near") ? 0 : lost) + (ZZSwitch.on("inherited") ? 0 : theirOpen)')],
 'near':[(R,'let open = halves + side.rounding + lost + theirOpen','let open = halves + side.rounding + theirOpen',None)],
 'run-side':[(R,'let open = halves + side.rounding + lost + theirOpen','let open = halves + lost + theirOpen',None)],
 'side-half':[(E,'doubt.halves += Self.halfUnit(of: side)','doubt.halves += 0','doubt.halves += ZZSwitch.on("side-half") ? 0 : Self.halfUnit(of: side)')],
 'terms-half':[(E,'return Doubt(size: rounded ? size : 0, halves: halves)','return Doubt(size: rounded ? size : 0)',
   'return Doubt(size: rounded ? size : 0, halves: ZZSwitch.on("terms-half") ? 0 : halves)')],
 'own-half':[(E,'doubt.halves += Self.halfUnit(of: a) * value.magnitude','doubt.halves += 0',
   'doubt.halves += ZZSwitch.on("own-half") ? 0 : Self.halfUnit(of: a) * value.magnitude')],
 'moved-side':[(E,'return doubt.halves + moved','return doubt.halves','return doubt.halves + (ZZSwitch.on("moved-side") ? 0 : moved)')],
 'carry':[(W,'if let other = standing?.written == written ? standing : earlier {','if let other = standing?.written == written ? standing : nil {',
   'if let other = standing?.written == written ? standing : ZZSwitch.on("carry") || ZZSwitch.on("fix-out") ? nil : earlier {')],
}
def text(f): return open(S+'authors/clean/'+D+f).read()
def swap(s,old,new,name):
    if s.count(old)!=1: sys.exit(f'{name}: {s.count(old)} times: {old[:80]!r}')
    return s.replace(old,new)
what=sys.argv[1]
if what=='instrument':
    s={f:text(f) for f in ALL}
    for name,changes in M.items():
        for f,old,new,ins in changes:
            if ins is not None: s[f]=swap(s[f],old,ins,name)
    for f in s: open(PKG+D+f,'w').write(s[f])
    open(PKG+D+'ZZSwitch.swift','w').write('// Temporary, in no kit (rep-reduce21): the changes of authors/mutants behind a switch.\nimport Foundation\n\nenum ZZSwitch {\n    static let name = ProcessInfo.processInfo.environment["ZZ_MUTANT"] ?? ""\n    static func on(_ other: String) -> Bool { name == other }\n}\n')
    print('instrumented')
elif what=='write':
    for name,changes in M.items():
        s={}
        for f,old,new,ins in changes: s[f]=swap(s.get(f,text(f)),old,new,name)
        for f in s:
            d=S+'authors/mutants/'+name+'/'+D; os.makedirs(d,exist_ok=True); open(d+f,'w').write(s[f])
    d=S+'authors/mutants/fix-out/'+D; os.makedirs(d,exist_ok=True)
    for f in ALL: shutil.copy(S+'base/'+D+f,d+f)
    # The kit's tests read two numbers of a noted end that the base file does not have: declared there, read by no rule.
    t=open(d+W).read()
    for o,n in (
        ('        var known = 0.0\n        /// Whether the run did not take this end:',
         '        var known = 0.0\n        /// (Declared for the tests of the kit and read by no rule: the fix is taken out.)\n        var open = 0.0\n        var rounded = 0.0\n        /// Whether the run did not take this end:'),
        ('known: Double = 0, isKept: Bool = false\n','known: Double = 0, open: Double? = nil, rounded: Double? = nil,\n        isKept: Bool = false\n'),
        ('PlainEnd(written: written, plain: plain, known: known, isKept: isKept)',
         'PlainEnd(\n            written: written, plain: plain, known: known, open: open ?? known, rounded: rounded ?? 0, isKept: isKept)')):
        t=swap(t,o,n,'fix-out')
    open(d+W,'w').write(t)
    print('written',len(M)+1)
elif what=='clean':
    for f in ALL: shutil.copy(S+'authors/clean/'+D+f,PKG+D+f)
    if os.path.exists(PKG+D+'ZZSwitch.swift'): os.remove(PKG+D+'ZZSwitch.swift')
    print('clean')
