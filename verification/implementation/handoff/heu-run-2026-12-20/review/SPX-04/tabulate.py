import re,collections,sys
rows=[l for l in open(sys.argv[1]) if l.startswith('HOTCOLD |')]
pat=re.compile(r'HOTCOLD \| (.*?), (dual|primal) cuts (on|off) (.*?) (deterministic|free) threads (\d+) \| hot (\S+) (\S+) bound (\S+) nodes (\d+) its (\d+) starts (\d+)/(\d+) probes (\d+)/(\d+) \| cold (\S+) (\S+) bound (\S+) nodes (\d+) its (\d+) starts (\d+)/(\d+)')
n=0; st=collections.Counter(); objeq=0; objdiff=[]; bounddiff=0; worstb=0; nodeseq=0; nodesdiff_det=0; det=0; itseq=0
hot=0; runs=0; ph=0; pr=0; fewer=0; more=0; hn_sum=0; cn_sum=0
fam=collections.defaultdict(lambda:[0,0,0,0])
detnodes=[]
for l in rows:
    m=pat.match(l)
    if not m: print('NOMATCH',l[:200]); continue
    name,meth,cuts,br,mode,th,hs,ho,hb,hn,hi,hh,hr,pph,ppr,cs,co,cb,cn,ci,ch,cr=m.groups()
    n+=1; st[(hs,cs)]+=1
    if ho==co: objeq+=1
    else: objdiff.append((name,meth,cuts,br,mode,th,ho,co))
    if hb!=cb:
        bounddiff+=1
        try: worstb=max(worstb,abs(float(hb)-float(cb))/max(1,abs(float(cb))))
        except: pass
    hn_sum+=int(hn); cn_sum+=int(cn)
    if hn==cn: nodeseq+=1
    elif int(hn)<int(cn): fewer+=1
    else: more+=1
    if mode=='deterministic':
        det+=1
        if hn!=cn: nodesdiff_det+=1; detnodes.append((name,meth,cuts,br,th,hn,cn))
    if hi==ci: itseq+=1
    hot+=int(hh); runs+=int(hr); ph+=int(pph); pr+=int(ppr)
    f=name.split('#')[0].strip()
    k=(f,)
    fam[k][0]+=int(hh); fam[k][1]+=int(hr); fam[k][2]+=int(hn); fam[k][3]+=int(cn)
print('pairs',n,'status',dict(st)); print('objective equal',objeq,'different',len(objdiff))
for d in objdiff: print('  ',d)
print('bound differs',bounddiff,'worst rel',worstb)
print('nodes equal',nodeseq,'hot fewer',fewer,'hot more',more,'sum hot',hn_sum,'sum cold',cn_sum,'det pairs',det,'det nodes differ',nodesdiff_det)
for d in detnodes[:40]: print('  ',d)
print('its equal',itseq)
print('hot node starts',hot,'of',runs, hot/max(1,runs),'hot probes',ph,'of',pr)
for k,v in sorted(fam.items()): print(k,'hot',v[0],'of',v[1],round(v[0]/max(1,v[1]),3),'nodes hot',v[2],'cold',v[3])
