"""same.py <before> <after>: the cuts of two dumps of one seed, compared bit for bit."""
import json, sys
def cuts(path):
    out = {}
    for line in open(path):
        p = json.loads(line)
        for i, case in enumerate(p['cases']):
            for c in case['cuts']:
                if c['row'] == 'ok': out[p['id'], i, c['col']] = (c['cols'], c['coef'], c['lower']) if 'refusal' not in c else c['refusal']
    return out
a, b = cuts(sys.argv[1]), cuts(sys.argv[2])
assert a.keys() == b.keys(), 'the accepted rows differ'
isCut = lambda v: isinstance(v, tuple)
print('accepted rows', len(a), '| cuts before', sum(map(isCut, a.values())), 'after', sum(map(isCut, b.values())))
print('cut before and the same bit for bit', sum(isCut(v) and b[k] == v for k, v in a.items()), '| cut before and changed or gone', sum(isCut(v) and b[k] != v for k, v in a.items()))
print('refused before and cut now', sum(not isCut(v) and isCut(b[k]) for k, v in a.items()), '| refused in both with another refusal', sum(not isCut(v) and not isCut(b[k]) and b[k] != v for k, v in a.items()))
