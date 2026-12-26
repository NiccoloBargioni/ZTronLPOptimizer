import sys,re,collections
sys.path.insert(0,"/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
from judge import read, refs, kind
X="/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch/"
R={}
for f in ("planted","plantednr","hostile"):
    A=read(X+f"count/{f}.txt"); B=read(X+f"second/{f}.txt"); c=collections.Counter(); rest=[]; moved=collections.Counter()
    for (n,e),a in A.items():
        fam=n.rsplit("-",1)[0]
        if fam not in R: R[fam]=refs(fam)
        m=re.search(r"ends=(\d+) nodes=(\d+) probes=(\d+) leaves=(\d+) bounds=(\d+)",a["warn"])
        k=kind(a,R[fam][n]) if n in R[fam] else "?"
        ks="".join(l for l,v in zip("enplb",m.groups()) if int(v)) if m else ""
        if a["status"]=="optimal":
            c[(k,"open "+ks if ks else "shown")]+=1
            b=B[(n,e)]
            if "WORSE" in k and not (set(ks)-{"b"}): rest.append((n,e,a["obj"],R[fam][n][1],"kinds",ks,"second:",b["full"],b["obj"]))
            if ks=="b" and (b["full"],b["obj"])!=(a["full"],a["obj"]): moved[(k,kind(b,R[fam][n]))]+=1
    print("==",f); 
    for k,v in sorted(c.items()): print("  ",k,v)
    print("   worse and not open by e n p l:",rest)
    print("   answers that b alone changed:",dict(moved))
