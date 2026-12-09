import re, sys
txt = open(sys.argv[1]).read()
blocks = re.split(r'^PROBE ', txt, flags=re.M)[1:]
def val(line, key):
    m = re.search(key + r'=([-0-9.e+infa]+)', line)
    return float(m.group(1)) if m else float('nan')
keys = ['p0m0', 'p2m0', 'p2m3', 'p2m4']
names = {'p0m0': 'none', 'p2m0': 'literal', 'p2m3': 'keep4x', 'p2m4': 'keepLess'}
tot = {k: dict(aboveSkip=0, aboveNone=0, aboveFloorAndSkip=0, boundsUp=0, keptAny=0, status={}) for k in keys}
print("%-32s %-6s %9s | %9s %9s %9s %9s | %8s | kept4x keptLess | literal: moved pinf" % ("run", "path", "skip.r", "none", "literal", "keep4x", "keepLess", "floor"))
for b in blocks:
    lines = b.split('\n'); name = lines[0]; cur = None; d = {}
    for l in lines[1:]:
        m = re.match(r'\s+(skip|p\dm\d): (.*)', l)
        if m: cur = m.group(1); d[cur] = {'head': m.group(2), 'log': []}
        elif cur and l.strip().startswith(('path', 'loop')): d[cur]['log'].append(l.strip())
    if 'no point' in d['skip']['head']:
        print(name, 'skip: no point'); continue
    path = ''.join(re.findall(r'path (\S+)', ' '.join(d['p0m0']['log'])))
    sk = val(d['skip']['head'], 'rows'); skb = val(d['skip']['head'], 'bounds')
    out = []
    for k in keys:
        h = d[k]['head']
        st = h.split()[-1]
        tot[k]['status'][st] = tot[k]['status'].get(st, 0) + 1
        if 'no point' in h: out.append(float('nan')); continue
        r = val(h, 'rows'); bd = val(h, 'bounds'); fl = val(h, 'floor')
        out.append(r)
        if r > sk: tot[k]['aboveSkip'] += 1
        if r > max(sk, fl): tot[k]['aboveFloorAndSkip'] += 1
        if r > val(d['p0m0']['head'], 'rows'): tot[k]['aboveNone'] += 1
        if bd > max(skb, val(d['p0m0']['head'], 'bounds')): tot[k]['boundsUp'] += 1
    lg = ' '.join(d['p2m0']['log'])
    k4 = ' '.join(d['p2m3']['log']); kl = ' '.join(d['p2m4']['log'])
    kc4 = re.search(r'keptCorrections=(\d)', k4); kcl = re.search(r'keptCorrections=(\d)', kl)
    if kc4 and kc4.group(1) != '0': tot['p2m3']['keptAny'] += 1
    if kcl and kcl.group(1) != '0': tot['p2m4']['keptAny'] += 1
    print("%-32s %-6s %9.2e | %9.2e %9.2e %9.2e %9.2e | %8.2e | %s      %s        | %9.2e %9.2e" % (name, path, sk, out[0], out[1], out[2], out[3], val(d['p0m0']['head'], 'floor'), kc4.group(1) if kc4 else '-', kcl.group(1) if kcl else '-', val(lg.split('loop')[-1], 'moved') if 'loop' in lg else float('nan'), val(lg.split('loop')[-1], 'pinf') if 'loop' in lg else float('nan')))
for k in keys: print(names[k], tot[k])
