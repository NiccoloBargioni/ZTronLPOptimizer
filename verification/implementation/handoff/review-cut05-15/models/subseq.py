import sys,re
def code_lines(path):
    out=[]
    for i,l in enumerate(open(path),1):
        s=l.strip()
        if not s or s.startswith('//') : continue
        out.append((i,s))
    return out
def norm(s): return s.replace('wholeRow(','row(').replace('wholeRow','row')
for f in ['Tableau.swift','GomoryCuts.swift','Constants.swift','Cut.swift']:
    old=code_lines('old/'+f); new=code_lines('new/'+f)
    # LCS-ish greedy subsequence matching
    j=0; missing=[]
    oldn=[norm(s) for _,s in old]
    for ln,s in new:
        k=j
        while k<len(oldn) and oldn[k]!=norm(s): k+=1
        if k==len(oldn):
            missing.append((ln,s))
        else: j=k+1
    print(f, len(old),'old code lines',len(new),'new; not-in-order:',len(missing))
    for m in missing: print('   NEW', m)
