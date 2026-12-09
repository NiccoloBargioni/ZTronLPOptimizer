import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from port import *
print(dual_bound(LP([1, 1], [2.0**1023, 2.0**1023], [INF, INF]), []))
print(dual_bound(LP([], [], [], rl=[0.0], ru=[INF]), [-INF]))
lp = LP([float.fromhex('0x1.1eb851eb851ebp-4'), 1.0], [0.0, float.fromhex('0x1.89374bc6a7efap-61')], [0.1, 1.0], [[0.1, 0]], [0.0], [10.0])
print(dual_bound(lp, [0.7]).hex(), dual_bound(lp, [0.7], ('lost_rounded',)))
print(0.1 * 0.7 == float.fromhex('0x1.1eb851eb851ebp-4'))
