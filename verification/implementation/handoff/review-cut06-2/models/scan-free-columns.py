# Counts, per MIPLIB 2017 instance, the columns without a finite bound on either side (free columns),
# of any type and continuous ones apart. From the scanner of the closing review of CUT-05.
# Reads the archive's members up to a size cap, smallest first; writes one line per instance.
import gzip, io, sys, time, zipfile
archive, out_path, cap_mb, budget_s = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
BIG = 1e20
def scan(stream):
    section = None; integer_mode = False
    integers = set(); columns = 0; last = None
    state = {}                      # column -> [lower is -inf, upper is +inf] for columns named in BOUNDS
    by_bound_type = set()
    for raw in stream:
        if not raw or raw[0] in "*\n\r": continue
        if raw[0] not in " \t":
            section = raw.split()[0].upper(); continue
        t = raw.split()
        if section == "COLUMNS":
            if len(t) >= 3 and t[1] == "'MARKER'":
                integer_mode = t[2] == "'INTORG'"; continue
            if t[0] != last:
                last = t[0]; columns += 1
                if integer_mode: integers.add(t[0])
        elif section == "BOUNDS":
            kind = t[0].upper()
            if kind in ("FR", "MI", "PL", "BV"):
                name = t[2] if len(t) >= 3 else t[1]; value = 0.0
            else:
                if len(t) >= 4: name, value = t[2], float(t[3])
                else: name, value = t[1], float(t[2])
            s = state.setdefault(name, [False, True])
            if kind == "FR": s[0], s[1] = True, True
            elif kind == "MI": s[0] = True
            elif kind == "PL": s[1] = True
            elif kind in ("LO", "LI"): s[0] = value <= -BIG
            elif kind in ("UP", "UI", "SC"): s[1] = value >= BIG
            elif kind == "FX": s[0], s[1] = False, False
            elif kind == "BV": s[0], s[1] = False, False
            if kind in ("BV", "LI", "UI"): by_bound_type.add(name)
    integers |= by_bound_type
    free = sum(1 for name in integers if name in state and state[name][0] and state[name][1])
    lower_free = sum(1 for name in integers if name in state and state[name][0] and not state[name][1])
    free_any = sum(1 for name, s in state.items() if s[0] and s[1])
    free_continuous = sum(1 for name, s in state.items() if s[0] and s[1] and name not in integers)
    return columns, len(integers), free_any, free_continuous
z = zipfile.ZipFile(archive)
members = sorted((i for i in z.infolist() if i.file_size <= cap_mb * 1e6), key=lambda i: i.file_size)
start = time.time(); done = 0
with open(out_path, "w") as out:
    out.write("instance\tcolumns\tinteger\tfree columns\tfree continuous columns\n")
    for info in members:
        if time.time() - start > budget_s: break
        try:
            with z.open(info) as member, gzip.open(member, "rt", errors="replace") as text:
                row = scan(text)
            out.write(info.filename.replace(".mps.gz", "") + "\t" + "\t".join(map(str, row)) + "\n")
        except Exception as error:
            out.write(info.filename + "\tERROR " + repr(error)[:80] + "\n")
        done += 1; out.flush()
    out.write(f"# read {done} of {len(members)} members up to {cap_mb} MB (of {len(z.infolist())} in the archive) in {time.time() - start:.0f} s\n")
