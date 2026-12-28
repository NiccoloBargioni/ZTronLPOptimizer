# ends.py: how every test ended and with how many issues, a run on the kit (build 5) against the run on the sources before
import re,glob
N='/private/tmp/claude-501/s/523035753280/scratchpad/run/'
W='/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/handoff/run-2026-12-23/rep-lost22/prove/'
S=N+'rep-claims23/logs/'; R=N+'rep-reduce21b/logs/'
def counts(fs):
    o={}
    for f in fs:
        for l in open(f,errors='replace').read().split('\n'):
            for m in re.finditer(r'Test (\S+?\([^)]*\)|"[^"]*")(?: with \d+ test cases?)? (failed|passed) after [0-9.]+ seconds(?: with (\d+) (?:known )?issues?)?',l):
                o.setdefault(m.group(1),[]).append((m.group(2),int(m.group(3) or 0)))
    return {k:sorted(v) for k,v in o.items()}
for name,after,before in (('the filter of the brief',[S+'filter-after.log'],[S+'filter-before.log']),
        ('26 suites of the search and the presolve',[S+'search-searches.log'],[R+'searches-after.log']),
        ('ReducedEnds|PlainEnds|...',[S+'search-filter.log'],[R+'filter-after.log']),
        ('further suites of the simplex target',[S+'more-simplex.log'],[W+'whole-Simplex.log']),
        ('facade, interior point, conditioning, integration',[S+'more-others.log'],[W+'whole-'+x+'.log' for x in ('Optimizer','InteriorPoint','Conditioning','Integration')])):
    a,b=counts(after),counts(before)
    print(name,'| tests',sum(len(v) for v in a.values()),'| red now',sum(1 for v in a.values() if any(x[0]=='failed' for x in v)),'| not in the run before',[k for k in a if k not in b],'| other end or count',[(k,b[k],v) for k,v in a.items() if k in b and b[k]!=v])
