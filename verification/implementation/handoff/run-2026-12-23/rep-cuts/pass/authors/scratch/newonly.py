"""newonly.py <before> <after> <out> <share>: the dump with only the cuts that are new; `lower` raised by share·(1+|lower|)."""
import json, struct, sys
d=lambda h: struct.unpack('>d', bytes.fromhex(h.zfill(16)))[0]
x=lambda v: struct.pack('>d', v).hex().lstrip('0') or '0'
b,a,o,share=sys.argv[1:]; share=float(share); kept=0
with open(o,'w') as out:
    for lb,la in zip(open(b),open(a)):
        p,q=json.loads(lb),json.loads(la)
        for cb,ca in zip(p['cases'],q['cases']):
            old={c['col']:c for c in cb['cuts']}; new=[]
            for c in ca['cuts']:
                if c['row']=='ok' and 'refusal' not in c and 'refusal' in old[c['col']]:
                    if share: v=d(c['lower']); c['lower']=x(v+share*(1+abs(v)))
                    new.append(c)
            ca['cuts']=new; kept+=len(new)
        out.write(json.dumps(q)+'\n')
print('new cuts kept',kept,'raised by',share)
