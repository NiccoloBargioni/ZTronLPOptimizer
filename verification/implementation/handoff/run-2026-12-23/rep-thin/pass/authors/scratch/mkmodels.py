# Writes the models of the two findings as LP files with the shortest decimals that read back as the same doubles.
def w(name, c, rows, rl, ru, integer=False):
    n=len(c); inf=float('inf')
    out=[f"NAME {name}","OBJSENSE","    MIN","ROWS"," N  COST"]
    kinds=[]
    for i,(l,u) in enumerate(zip(rl,ru)):
        k='E' if l==u else ('G' if u==inf else ('L' if l==-inf else 'R'))
        assert k!='R'
        kinds.append(k); out.append(f" {k}  R{i}")
    out.append("COLUMNS")
    if integer: out.append("    M1  'MARKER'  'INTORG'")
    for j in range(n):
        if c[j]!=0: out.append(f"    X{j}  COST  {c[j]!r}")
        for i,r in enumerate(rows):
            if r[j]!=0: out.append(f"    X{j}  R{i}  {float(r[j])!r}")
    if integer: out.append("    M2  'MARKER'  'INTEND'")
    out.append("RHS")
    for i,(l,u) in enumerate(zip(rl,ru)):
        v=l if kinds[i] in 'EG' else u
        if v!=0: out.append(f"    RHS  R{i}  {float(v)!r}")
    out.append("BOUNDS")
    for j in range(n): out.append(f" PL BND  X{j}")
    out.append("ENDATA")
    open(name+".mps","w").write("\n".join(out)+"\n")
inf=float('inf')
w("pair",[-19.5,19.5-3*2.0**-22,1.0],[[1,-1,0],[0,1e8,1]],[0,0],[0,inf])
for e in (1,8,16):
    q=6.5-2.0**-26
    rows=[[1,0,0,-1,0],[0,1,0,0,-e],[0,-1,1,0,0],[0,0,-1,1,0]]
    w(f"loop{e}",[-19.5,q,q,q,0.0],rows,[0,1,0,0],[0,1,0,0])
    w(f"loop{e}i",[-19.5,q,q,q,0.0],rows,[0,1,0,0],[0,1,0,0],True)
w("empty9",[1.0,0.0,-1e-9],[[1,1,0]],[1],[inf])
w("empty5",[1.0,0.0,-5e-8],[[1,1,0]],[1],[inf])
