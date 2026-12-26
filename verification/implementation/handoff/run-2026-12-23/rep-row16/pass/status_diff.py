import sys
def load(p):
    d={}
    for l in open(p,errors='replace'):
        if l.startswith('@@R '):
            f=dict(x.split('=',1) for x in l.split()[1:] if '=' in x)
            d[int(f['seed'])]=f
    return d
a,b=load(sys.argv[1]),load(sys.argv[2])
keys=sys.argv[3].split(',') if len(sys.argv)>3 else ['son','soff','xon','xdef','xno','sonp','soffp','aut','roff','ron']
print(len(a),len(b))
for k in keys:
    ch=[]
    for s in sorted(set(a)&set(b)):
        if k in a[s] and k in b[s]:
            p,q=a[s][k].split(','),b[s][k].split(',')
            if p[0]!=q[0]: ch.append((s,p[0]+' '+p[1],q[0]+' '+q[1]))
    print(k,'status changes',len(ch),ch[:30])
    mv=0
    for s in set(a)&set(b):
        if k in a[s] and k in b[s] and a[s][k]!=b[s][k]: mv+=1
    print(k,'any difference in the text',mv)
