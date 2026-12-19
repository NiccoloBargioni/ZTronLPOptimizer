import subprocess, sys, shutil, re
PKG = '/private/tmp/claude-501/s/496794050816/scratchpad/pkgr92'
SRC = PKG + '/Sources/ZTronLPBranchAndBound/Cuts/KnapsackCoverCuts.swift'
W = '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-09.2/work'
orig = open(SRC).read()
M = [
 ('M01-order-smallest-slack-first', 'return slack[s] > slack[t] }', 'return slack[s] < slack[t] }'),
 ('M02-column-tie-higher', 'if a != b { return a < b }', 'if a != b { return a > b }'),
 ('M03-position-tie-higher', 'cover[s] != cover[t] ? cover[s] < cover[t] : s < t', 'cover[s] != cover[t] ? cover[s] > cover[t] : s < t'),
 ('M04-suffix-nearest', 'after[v] = sumDownward(after[v + 1], k.items[cover[visit[v]]].weight)', 'after[v] = after[v + 1] + k.items[cover[visit[v]]].weight'),
 ('M05-suffix-upward', 'after[v] = sumDownward(after[v + 1], k.items[cover[visit[v]]].weight)', 'after[v] = Tableau.sumUpward(after[v + 1], k.items[cover[visit[v]]].weight)'),
 ('M06-test-upward', 'if sumDownward(kept, after[v + 1]) > k.capacity {', 'if Tableau.sumUpward(kept, after[v + 1]) > k.capacity {'),
 ('M07-test-ge', 'if sumDownward(kept, after[v + 1]) > k.capacity {', 'if sumDownward(kept, after[v + 1]) >= k.capacity {'),
 ('M08-kept-nearest', 'kept = sumDownward(kept, k.items[cover[visit[v]]].weight)', 'kept = kept + k.items[cover[visit[v]]].weight'),
 ('M09-kept-upward', 'kept = sumDownward(kept, k.items[cover[visit[v]]].weight)', 'kept = Tableau.sumUpward(kept, k.items[cover[visit[v]]].weight)'),
 ('M10-test-includes-self', 'if sumDownward(kept, after[v + 1]) > k.capacity {', 'if sumDownward(kept, after[v]) > k.capacity {'),
 ('M11-stop-at-first-kept', 'kept = sumDownward(kept, k.items[cover[visit[v]]].weight)\n            }', 'kept = sumDownward(kept, k.items[cover[visit[v]]].weight)\n                break\n            }'),
 ('M12-visit-order-output', 'return cover.indices.filter { keep[$0] }.map { cover[$0] }', 'return visit.filter { keep[$0] }.map { cover[$0] }'),
 ('M13-suffix-loop-misses-last', 'for v in visit.indices.reversed() {', 'for v in visit.indices.dropLast().reversed() {'),
 ('M14-suffix-loop-misses-first', 'for v in visit.indices.reversed() {', 'for v in visit.indices.dropFirst().reversed() {'),
 ('M15-no-nan-guard', 'guard !s.isNaN else { return nil }', 'guard !s.isInfinite || true else { return nil }'),
 ('M16-slack-is-value', 'let s = 1 - value(of: k.items[position], at: x)', 'let s = value(of: k.items[position], at: x)'),
 ('M17-kept-not-updated', 'kept = sumDownward(kept, k.items[cover[visit[v]]].weight)', 'kept = sumDownward(kept, 0)'),
 ('M18-place-tie-reversed', ': s < t\n', ': s > t\n'),
]
only = sys.argv[1:] 
for name, old, new in M:
    if only and name not in only: continue
    assert orig.count(old) == 1, name
    open(SRC, 'w').write(orig.replace(old, new))
    try:
        p = subprocess.run(['swift', 'test', '--filter', 'ZTronLPBranchAndBoundTests.CutTests|ZReview92Scratch'],
                           cwd=PKG, capture_output=True, text=True, timeout=900,
                           env={**__import__('os').environ, 'R92_IN': W + '/all.txt', 'R92_OUT': W + f'/out_{name}.txt'})
        log = p.stdout + p.stderr
        open(W + f'/log_{name}.txt', 'w').write(log)
        keep = [l for l in log.splitlines() if re.match(r'^✔ Test run|^✘ Test run|^✘ Suite|.*: error: |^✘ Test .*failed', l)]
        failed = sorted(set(re.findall(r'^✘ Test (\S+)\(\) .*failed', log, re.M)))
        run = [l for l in keep if 'Test run' in l]
        print(name, '| failing:', failed or 'none', '|', run[-1] if run else ('BUILD/CRASH ' + str(p.returncode)), flush=True)
    finally:
        open(SRC, 'w').write(orig)
