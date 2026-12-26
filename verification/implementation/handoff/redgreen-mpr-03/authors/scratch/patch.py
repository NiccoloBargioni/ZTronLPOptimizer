#!/usr/bin/env python3
# patch.py [--check] <edits.py> [<edits.py> ...]
# Applies the edits of each file in order to the package. An edits file defines EDITS, a list of
#   ("replace", file, old, new)   old must occur exactly once in the file as it then stands
#   ("append", file, text)        text is added at the end of the file
#   ("write", file, text)         the file is written whole (new file)
#   ("delete", file)              the file is removed
# With --check nothing is written: the edits are applied in memory and every problem is listed.
import sys, pathlib, runpy

PKG = pathlib.Path('/private/tmp/claude-501/s/642156962994/scratchpad/pre/pkg')

def main():
    args = sys.argv[1:]
    check = False
    if args and args[0] == '--check':
        check = True
        args = args[1:]
    files = {}
    deleted = set()
    problems = 0

    def load(f):
        if f not in files:
            p = PKG / f
            files[f] = p.read_text() if p.exists() and f not in deleted else None
        return files[f]

    for path in args:
        edits = runpy.run_path(path)['EDITS']
        for n, edit in enumerate(edits):
            kind, f = edit[0], edit[1]
            if kind == 'replace':
                old, new = edit[2], edit[3]
                s = load(f)
                if s is None:
                    print(f'{path} #{n}: {f} does not exist'); problems += 1; continue
                count = s.count(old)
                if count != 1:
                    print(f'{path} #{n}: {f}: old text occurs {count} times: {old[:90]!r}'); problems += 1; continue
                files[f] = s.replace(old, new)
            elif kind == 'append':
                s = load(f)
                if s is None:
                    print(f'{path} #{n}: {f} does not exist'); problems += 1; continue
                files[f] = s + edit[2]
            elif kind == 'write':
                files[f] = edit[2]
                deleted.discard(f)
            elif kind == 'delete':
                files[f] = None
                deleted.add(f)
            else:
                print(f'{path} #{n}: unknown kind {kind}'); problems += 1
    if problems:
        print(f'{problems} problems; nothing written')
        sys.exit(1)
    if check:
        print(f'check: {len(files)} files would be written, no problem')
        return
    for f, s in files.items():
        p = PKG / f
        if s is None:
            if p.exists(): p.unlink()
        else:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(s)
    print(f'written: {sorted(files)}')

main()
