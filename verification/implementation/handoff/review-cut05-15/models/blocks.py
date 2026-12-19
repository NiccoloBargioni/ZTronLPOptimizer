import difflib,re
def code(path):
    return [(i,l.rstrip('\n')) for i,l in enumerate(open(path),1) if l.strip() and not l.strip().startswith('//')]
for f in ['Tableau.swift','GomoryCuts.swift','Constants.swift']:
    o=code('old/'+f); n=code('new/'+f)
    a=[l.strip().replace('wholeRow','row') for _,l in o]; b=[l.strip() for _,l in n]
    sm=difflib.SequenceMatcher(None,a,b,autojunk=False)
    for tag,i1,i2,j1,j2 in sm.get_opcodes():
        if tag=='equal': continue
        blk=[l for _,l in o[i1:i2]]
        bal=sum(l.count('{')-l.count('}') for l in blk)
        decls=[l.strip()[:70] for l in blk if re.match(r'\s*(private |static |func |struct |typealias |enum )',l)]
        print(f,tag,'old lines',o[i1][0],'-',o[i2-1][0],'balance',bal, decls[:12])
