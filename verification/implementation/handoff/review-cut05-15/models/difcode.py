import sys,difflib
def code_lines(path):
    out=[]
    for i,l in enumerate(open(path),1):
        s=l.strip()
        if not s or s.startswith('//'): continue
        out.append((i,s))
    return out
f=sys.argv[1]
old=code_lines('old/'+f); new=code_lines('new/'+f)
a=[s.replace('wholeRow','row') for _,s in old]; b=[s for _,s in new]
sm=difflib.SequenceMatcher(None,a,b,autojunk=False)
for tag,i1,i2,j1,j2 in sm.get_opcodes():
    if tag=='equal': continue
    print('==',tag,'old',old[i1][0] if i1<len(old) else 'end','-',old[i2-1][0] if i2>i1 else '', 'new',new[j1][0] if j1<len(new) else 'end')
    for k in range(i1,i2): print('  -',old[k][0],old[k][1][:150])
    for k in range(j1,j2): print('  +',new[k][0],new[k][1][:150])
