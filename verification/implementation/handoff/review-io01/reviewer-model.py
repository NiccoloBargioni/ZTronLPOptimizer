def fixedfields(line):
    out=[]
    for a,b in [(2,3),(5,12),(15,22),(25,36),(40,47),(50,61)]:
        if len(line)>=a:
            t=line[a-1:min(b,len(line))].strip()
            if t: out.append(t)
    return out
def fx(*f):
    f=list(f)+[""]*(6-len(f))
    w=[2,8,8,12,8,12]; sep=[" "," ","  ","  ","   ","  "]
    s=""
    for i in range(6): s+=sep[i]+f[i].ljust(w[i])
    return s.rstrip()
w="    C0063540  LB_full              0   $ empty column"
print(w.index("$")+1, fixedfields(w))
print(fixedfields("    C0063540  LB_full  0   $ empty column"))
for l in [fx("L","R1","$ a row"),fx("","A","OBJ","1.","$ the","rest"),fx("","RHS","R1","6.","$ set","1."),fx("","","R2","1.","$ no set"),fx("UP","BND","A","10.","$ bound","1."),fx("FR","","B","","$ free"),fx("UP","","$x","4")]:
    print(repr(l), fixedfields(l), l.split())
