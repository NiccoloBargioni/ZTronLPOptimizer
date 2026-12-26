"""says.py: what HiGHS 1.16.1 answers on the four models, with its presolve and without, at its defaults and at 1e-9."""
import sys, subprocess, pathlib, tempfile
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen
S = gen.siblings()
picks = [k for k, s in enumerate(S) if s in ((40000, 39990, 100000, 4), (40000, 39867, 10000, 4), (40000, 39867, 100, 4), (40000, 39990, 10000, 4))]
base = dict(tk.OPTS)
for name, text in base.items(): tk.OPTS[name + ", no presolve"] = text + "presolve = off\n"
for m in gen.FOUR + [gen.sibling(k, S[k]) for k in picks]:
    ex = "" if not m.name.startswith("sib") else "end %d turn %d entry 1/%d size %d, exact optimum %.13g" % (*S[int(m.name[4:])], gen.optimum(S[int(m.name[4:])]))
    print(m.name, ex, flush=True)
    for mode in tk.OPTS:
        s, o, x = tk.highs(m, mode); print("   %-22s %s %s" % (mode, s, "" if o is None else "%.13g" % o), "whole:", [v for v, w in zip(x, m.integer) if w] if x else "-", flush=True)
