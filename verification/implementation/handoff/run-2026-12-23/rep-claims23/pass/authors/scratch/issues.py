# issues.py <log before> <log after>: every issue of the two logs, not only the red names; numbers that are times are left out
import re,collections,sys
def issues(f):
    c=collections.Counter()
    for l in open(f,errors='replace').read().split('\n'):
        for m in re.finditer(r'Test (\S+?\([^)]*\)|"[^"]*") recorded an? (known )?issue(.*)$',l):
            c[(m.group(1),m.group(2) or '',re.sub(r'\d+(\.\d+)? seconds','T',m.group(3))[:300])]+=1
    return c
b=issues(sys.argv[1]); a=issues(sys.argv[2])
print('issues',sum(b.values()),sum(a.values()))
for k,n in (b-a).items(): print('  gone',n,k[0],k[2][:240])
for k,n in (a-b).items(): print('  new ',n,k[0],k[2][:240])
