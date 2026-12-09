import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from mutants2 import M, BY_ID  # noqa: E402

REPO = "/Users/admin/Documents/ZTronLPOptimizer"
CLONE = "/private/tmp/claude-501/s/998976848963/scratchpad/prp01/clones/c3"
REL = "Sources/ZTronLPCore/Model/Propagation.swift"


def restore():
    shutil.copyfile(os.path.join(REPO, REL), os.path.join(CLONE, REL))


def apply(mid):
    with open(os.path.join(REPO, REL)) as f:
        text = f.read()
    for old, new in BY_ID[mid]["edits"]:
        n = text.count(old)
        if n != 1:
            raise SystemExit(f"{mid}: edit occurs {n} times: {old[:80]!r}")
        text = text.replace(old, new)
    with open(os.path.join(CLONE, REL), "w") as f:
        f.write(text)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "restore":
        restore()
    elif cmd == "check":
        with open(os.path.join(REPO, REL)) as f:
            text = f.read()
        bad = 0
        for m in M:
            for old, _ in m["edits"]:
                if text.count(old) != 1:
                    print(m["id"], "count", text.count(old), repr(old[:70]))
                    bad += 1
        print("mutants", len(M), "bad", bad)
    elif cmd == "ids":
        print(" ".join(m["id"] for m in M))
    else:
        apply(cmd)
