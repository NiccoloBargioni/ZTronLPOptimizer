import subprocess, sys, re, os, shutil
P='/private/tmp/claude-501/s/496794050816/scratchpad/pkgreview8'
F=P+'/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift'
W='/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-08/work'
orig=open(F).read()
M=[
('M01 binary bounds relaxed','flags[j] && l == 0 && u == 1','flags[j] && l <= 0 && u >= 1'),
('M02 a>0 -> a>=0 for binary','                if a > 0 {\n                    items','                if a >= 0 {\n                    items'),
('M03 complement capacity sign','capacity = Tableau.sumUpward(capacity, -a)\n','capacity = Tableau.sumUpward(capacity, a)\n'),
('M04 bound picked swapped','let bound = a > 0 ? l : u','let bound = a > 0 ? u : l'),
('M05 substitution sign','productUpward(-a, bound)','productUpward(a, bound)'),
('M06 capacity >= 0 -> > 0','capacity >= 0, !items','capacity > 0, !items'),
('M07 total > cap -> >=','guard total > capacity','guard total >= capacity'),
('M08 single item refused','!items.isEmpty else','items.count > 1 else'),
('M09 total summed to nearest','total = Tableau.sumUpward(total, item.weight)','total = total + item.weight'),
('M10 complement sum to nearest','capacity = Tableau.sumUpward(capacity, -a)\n','capacity = capacity + -a\n'),
('M11 substitution sum to nearest','capacity = Tableau.sumUpward(capacity, productUpward(-a, bound))','capacity = capacity + productUpward(-a, bound)'),
('M12 product to nearest','let p = x * y\n        if x == 0 || y == 0 { return p }\n        return','let p = x * y\n        if true { return p }\n        return'),
('M13 product remainder direction','(-p).addingProduct(x, y) > 0','(-p).addingProduct(x, y) < 0'),
('M14 product: drop tiny clause','|| p.magnitude < Tableau.smallestCertifiedProduct','|| false'),
('M15 product: p.magnitude -> p','p.magnitude < Tableau','p < Tableau'),
('M16 product: drop zero-factor return','if x == 0 || y == 0 { return p }','if false { return p }'),
('M17 NaN bound not refused','guard a.isFinite, !l.isNaN, !u.isNaN else','guard a.isFinite else'),
('M18 lower side capacity not negated','var capacity = upperSide ? side : -side','var capacity = side'),
('M19 lower side coefficient not negated','let a = upperSide ? lp.aT.values[p] : -lp.aT.values[p]','let a = lp.aT.values[p]'),
('M20 capacity finiteness dropped','guard capacity.isFinite, capacity >= 0','guard capacity >= 0'),
('M21 infinite coefficient accepted','guard a.isFinite, !l.isNaN','guard !a.isNaN, !l.isNaN'),
('M22 integer flag ignored','if flags[j] && l == 0','if l == 0'),
('M23 side finiteness -> not NaN','guard side.isFinite else','guard !side.isNaN else'),
('M24 total starts at 0 nearest-free','var total = items[0].weight\n        for item in items.dropFirst()','var total = 0.0\n        for item in items'),
]
sel = sys.argv[1:] 
for name, a, b in M:
    if sel and name.split()[0] not in sel: continue
    assert orig.count(a)==1, name
    open(F,'w').write(orig.replace(a,b))
    try:
        out=subprocess.run(['swift','test','--filter','ZTronLPBranchAndBoundTests.CutTests|ReviewKnapsackHarness'],cwd=P,capture_output=True,text=True,
            env=dict(os.environ,KNAP_IN=W+'/inst.txt',KNAP_OUT=W+'/resm.txt'),timeout=900).stdout
    finally:
        open(F,'w').write(orig)
    failed=sorted(set(re.findall(r'^✘ Test (\w+)\(\) .*failed', out, re.M)))
    errs=[l for l in out.splitlines() if ': error: ' in l and 'KnapsackCoverCuts' in l][:2]
    summ=[l for l in out.splitlines() if re.match(r'^(✔|✘) Test run',l)]
    chk=''
    if os.path.exists(W+'/resm.txt'):
        same = open(W+'/resm.txt').read()==open(W+'/res.txt').read()
        if not same:
            r=subprocess.run(['python3','-I',W+'/check.py',W+'/inst.txt',W+'/resm.txt'],capture_output=True,text=True).stdout
            chk='harness differs; '+'; '.join(l for l in r.splitlines() if re.match(r'^(VIOLATION|POINT VIOLATION|CAP BELOW EXACT|BAD cap|BAD weight|ret|nil) \d',l))
        else: chk='harness same'
        os.remove(W+'/resm.txt')
    print(name,'|',failed if failed else 'SURVIVES','|',summ,errs,'|',chk,flush=True)
