import re,glob,sys,os
d=sys.argv[1]
rows={}
names=[]
for f in sorted(glob.glob(d+'/anatomy-*.txt'),key=lambda f:int(re.findall(r'(\d+)\.txt',f)[0])):
    s=int(re.findall(r'(\d+)\.txt',f)[0])
    head=''
    rows[s]={}
    for l in open(f):
        if l.startswith('ZZ ANATOMY'): head=l
        m=re.match(r'  (reduced|plain) (\S+): (\S+) iterations (\d+) off (\S+)',l)
        if m:
            k=(m[1],m[2])
            if k not in names: names.append(k)
            ok = m[3]=='optimal' and m[5]!='nan' and float(m[5])<=1e-6
            st = ('%d'%int(m[4])) if ok else ('WRONG' if m[3]=='optimal' else ('L' if 'iterationLimit' in m[3] else ('ray' if 'ray' in m[3] else ('feas' if 'feasibility_could' in m[3] else ('neither' if 'neither' in m[3] else 'fail')))))
            rows[s][k]=st
    rows[s]['head']=head.split()[3]
for side in ('reduced','plain'):
    ks=[k for k in names if k[0]==side]
    print(side.ljust(12)+' '.join(k[1][:9].ljust(9) for k in ks))
    for s in rows:
        print((str(s)+' '+rows[s]['head']).ljust(12)+' '.join(rows[s].get(k,'?').ljust(9) for k in ks))
    print('solved'.ljust(12)+' '.join(str(sum(1 for s in rows if rows[s].get(k,'?').isdigit())).ljust(9) for k in ks))
