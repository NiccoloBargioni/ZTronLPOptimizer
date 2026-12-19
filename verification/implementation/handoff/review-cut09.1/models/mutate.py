import subprocess, sys, re, shutil
SRC = '/private/tmp/claude-501/s/496794050816/scratchpad/pkgr91/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift'
ORIG = '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.1/work/KnapsackCoverCuts.orig.swift'
M = [
 ('M1 sumDownward to nearest', '        -Tableau.sumUpward(-x, -y)\n', '        x + y\n'),
 ('M2 sumDownward upward', '        -Tableau.sumUpward(-x, -y)\n', '        Tableau.sumUpward(x, y)\n'),
 ('M3 sumDownward one more step down', '        -Tableau.sumUpward(-x, -y)\n', '        (-Tableau.sumUpward(-x, -y)).nextDown\n'),
 ('M4 key times weight', 'let key = (1 - value(of: item, at: x)) / item.weight', 'let key = (1 - value(of: item, at: x)) * item.weight'),
 ('M5 key ignores weight', 'let key = (1 - value(of: item, at: x)) / item.weight', 'let key = (1 - value(of: item, at: x))'),
 ('M6 key order descending', 'if $0.key != $1.key { return $0.key < $1.key }', 'if $0.key != $1.key { return $0.key > $1.key }'),
 ('M7 tie by higher column', '$0.column != $1.column ? $0.column < $1.column', '$0.column != $1.column ? $0.column > $1.column'),
 ('M8 tie by higher position', ': $0.position < $1.position', ': $0.position > $1.position'),
 ('M9 stop at >=', 'if weight > k.capacity { return cover }', 'if weight >= k.capacity { return cover }'),
 ('M10 NaN guard removed', '            guard !key.isNaN else { return nil }\n', ''),
 ('M11 no complement in key', "item.complemented ? 1 - x[Int(item.column)] : x[Int(item.column)]", "x[Int(item.column)]"),
 ('M12 list sorted ascending', 'if weight > k.capacity { return cover }', 'if weight > k.capacity { return cover.sorted() }'),
 ('M13 last item never taken', 'for entry in order {', 'for entry in order.dropLast() {'),
 ('M14 key -xhat/w', 'let key = (1 - value(of: item, at: x)) / item.weight', 'let key = -value(of: item, at: x) / item.weight'),
 ('M15 infinite key refused', 'guard !key.isNaN else { return nil }', 'guard key.isFinite else { return nil }'),
 ('M16 operands commuted', '        -Tableau.sumUpward(-x, -y)\n', '        -Tableau.sumUpward(-y, -x)\n'),
 ('M17 sum taken before append test order', '            if weight > k.capacity { return cover }\n', '            if weight > k.capacity.nextDown { return cover }\n'),
 ('M18 ties ignore column', 'return $0.column != $1.column ? $0.column < $1.column : $0.position < $1.position', 'return $0.position < $1.position'),
]
sel = sys.argv[1:] 
for name, old, new in M:
    if sel and name.split()[0] not in sel: continue
    src = open(ORIG).read(); assert src.count(old) >= 1, name
    open(SRC, 'w').write(src.replace(old, new, 1))
    p = subprocess.run(['swift', 'test', '--filter', 'ZTronLPBranchAndBoundTests.CutTests/(theDownwardSum|theGreedyCover|aTieInTheKey|aComplementedItem|noCoverWhen|aSumToNearest|aSumUpward|aPointALittle|aSubnormalWeight|reviewKill)'], cwd='/private/tmp/claude-501/s/496794050816/scratchpad/pkgr91', capture_output=True, text=True)
    out = p.stdout + p.stderr
    fails = sorted(set(re.findall(r'^✘ Test (\w+)\(\) .*failed', out, re.M)))
    summary = [l for l in out.splitlines() if re.match(r'^(✔|✘) Test run|.*: error: ', l)][:3]
    print(name, '->', ', '.join(fails) if fails else 'SURVIVES', '|', ' / '.join(summary)[:200], flush=True)
    shutil.copy(ORIG, SRC)
shutil.copy(ORIG, SRC)
