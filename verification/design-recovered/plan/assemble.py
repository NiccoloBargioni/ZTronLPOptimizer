#!/usr/bin/env python3
"""Assemble VERIFICATION-FIXES.md from the agents' issue sections.

  python3 -I assemble.py OUT.md          write the document
  python3 -I assemble.py --check         only report what is missing or inconsistent

Hand-written parts live next to this script: front.md (with {{PLACEHOLDERS}}), back.md and
optional track-<XX>.md introductions.
"""

import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("plancheck", os.path.join(HERE, "plancheck.py"))
plancheck = importlib.util.module_from_spec(spec)
spec.loader.exec_module(plancheck)

TRACKS = [
    # code, title, [(agent, [issues])]
    ("CM", "Core model", [("CM", ["CM-01", "CM-02", "CM-03", "CM-04", "CM-05"])]),
    ("IO", "MPS and LP files", [("IO", ["IO-01", "IO-02", "IO-03", "IO-04", "IO-05", "IO-06"])]),
    ("SX", "Simplex", [("SXA", ["SX-01", "SX-02", "SX-03", "SX-04", "SX-05"]),
                       ("SXB", ["SX-06", "SX-07", "SX-08", "SX-09", "SX-10"])]),
    ("IP", "Interior point", [("IPA", ["IP-01", "IP-02", "IP-03", "IP-04", "IP-05"]),
                              ("IPB", ["IP-06", "IP-07", "IP-08", "IP-09", "IP-10", "IP-11"])]),
    ("BB", "Branch and bound", [("BBA", ["BB-01", "BB-02", "BB-03", "BB-04", "BB-05", "BB-06", "BB-07"]),
                                ("BBB", ["BB-08", "BB-09", "BB-10", "BB-11", "BB-12", "BB-13", "BB-14"])]),
    ("CP", "CP-SAT", [("CPA", ["CP-01", "CP-02", "CP-03", "CP-04"]),
                      ("CPB", ["CP-05", "CP-06", "CP-07", "CP-08", "CP-09"])]),
    ("RT", "Runtime: limits, cancellation, threads, events, Metal",
     [("RTA", ["RT-01", "RT-02", "RT-03"]),
      ("RTB", ["RT-04", "RT-05", "RT-06", "RT-07", "RT-08", "RT-09"])]),
    ("PI", "Package integrity: tests, scripts, documentation",
     [("PI", ["PI-01", "PI-02", "PI-03", "PI-04", "PI-05", "PI-06", "PI-07", "PI-08", "PI-09",
              "PI-10", "PI-11"] + (["PI-12"] if os.path.isfile(os.path.join(HERE, "PI", "PI-12.md")) else []))]),
]

ISSUE_FINDINGS = {
    "CM-01": ["B1-01"], "CM-02": ["A1-02", "A3-07", "B3-05"], "CM-03": ["A1-03", "B1-10"],
    "CM-04": ["A1-04", "B1-08"], "CM-05": ["A1-05", "B1-07"],
    "IO-01": ["A1-01", "B1-04"], "IO-02": ["A1-10", "B1-05"], "IO-03": ["B1-06"],
    "IO-04": ["A1-06", "B1-09"], "IO-05": ["A1-07"], "IO-06": ["A1-08"],
    "SX-01": ["A2-01", "B1-03"], "SX-02": ["A2-02", "B2-02"], "SX-03": ["B2-03"],
    "SX-04": ["A1-09"], "SX-05": ["A2-07"],
    "SX-06": ["B2-01"], "SX-07": ["A2-03"], "SX-08": ["B1-02"], "SX-09": ["A2-04"],
    "SX-10": ["A2-06", "B2-04"],
    "IP-01": ["A3-01", "B3-01"], "IP-02": ["A3-02"], "IP-03": ["A3-03"], "IP-04": ["B3-03"],
    "IP-05": ["B3-04"],
    "IP-06": ["B3-02"], "IP-07": ["A3-05"], "IP-08": ["A3-06"], "IP-09": ["A3-04", "B3-06"],
    "IP-10": ["A3-09", "B3-07"], "IP-11": ["A3-08"],
    "BB-01": ["A4-01", "B4-01"], "BB-02": ["B4-02"], "BB-03": ["A4-02", "B4-04"],
    "BB-04": ["A4-03"], "BB-05": ["A4-04", "B4-03"], "BB-06": ["A4-05", "A6-01"],
    "BB-07": ["B4-05"],
    "BB-08": ["A4-08", "A6-07", "A7-01"], "BB-09": ["A4-06", "B4-06"],
    "BB-10": ["A4-07", "B4-09"], "BB-11": ["A4-09"], "BB-12": ["B4-07"], "BB-13": ["B4-08"],
    "BB-14": ["A4-10"],
    "CP-01": ["A5-01", "B5-01"], "CP-02": ["A5-02", "B5-02"], "CP-03": ["A5-03"],
    "CP-04": ["B5-05"],
    "CP-05": ["B5-03"], "CP-06": ["B5-04"], "CP-07": ["A5-04"], "CP-08": ["A5-05"],
    "CP-09": ["B5-06"],
    "RT-01": ["A6-02", "B6-02"], "RT-02": ["A6-03", "B6-01"], "RT-03": ["A6-08"],
    "RT-04": ["A6-04", "B6-06"], "RT-05": ["A6-05", "B6-03"], "RT-06": ["A6-06"],
    "RT-07": ["B6-04"], "RT-08": ["B6-05"], "RT-09": ["A6-09"],
    "PI-01": ["A7-04", "B7-01"], "PI-02": ["A2-05", "A3-10", "A7-02", "B7-03"],
    "PI-03": ["A7-03", "B7-02"], "PI-04": ["A7-05"], "PI-05": ["A7-06"],
    "PI-06": ["A7-07", "B7-05", "B7-07"], "PI-07": ["B7-04"], "PI-08": ["B7-06"],
    "PI-09": ["A7-08"], "PI-10": ["A7-09"], "PI-11": ["B7-08"],
}
if os.path.isfile(os.path.join(HERE, "PI", "PI-12.md")):
    ISSUE_FINDINGS["PI-12"] = []   # closing measurement gates; no finding behind it

SEVERITY_ORDER = {"critical": 0, "high": 1, "medium": 2, "low": 3, "info": 4}


def issue_path(agent, issue):
    return os.path.join(HERE, agent, issue + ".md")


def header_rows(text):
    """The two-column table under the issue heading: {label: value}."""
    rows = {}
    for line in text.split("\n")[:40]:
        match = re.match(r"^\| ([A-Za-z][A-Za-z ]+?) \| (.*) \|\s*$", line)
        if match:
            rows[match.group(1).strip()] = match.group(2).strip()
    return rows


def main():
    check_only = "--check" in sys.argv
    out = next((a for a in sys.argv[1:] if not a.startswith("--")), None)
    findings = json.load(open(os.path.join(HERE, "findings.json"), encoding="utf-8"))
    problems = []

    assigned = {}
    for issue, ids in ISSUE_FINDINGS.items():
        for fid in ids:
            if fid in assigned:
                problems.append(f"{fid} assigned to {assigned[fid]} and {issue}")
            assigned[fid] = issue
    for fid in findings:
        if fid not in assigned:
            problems.append(f"{fid} is not assigned to an issue")

    files = []
    issues = []   # dicts
    for code, title, groups in TRACKS:
        for agent, ids in groups:
            for issue in ids:
                path = issue_path(agent, issue)
                if not os.path.isfile(path):
                    problems.append(f"missing section {agent}/{issue}.md")
                    continue
                text = open(path, encoding="utf-8").read()
                first = text.lstrip().split("\n", 1)[0]
                match = plancheck.ISSUE_RE.match(first)
                if not match or match.group("id") != issue:
                    problems.append(f"{agent}/{issue}.md does not start with '### {issue} — …'")
                    continue
                rows = header_rows(text)
                for fid in ISSUE_FINDINGS[issue]:
                    if fid not in rows.get("Findings", ""):
                        problems.append(f"{issue}: its header does not name finding {fid}")
                for other in re.findall(r"\b[AB]\d-\d\d\b", rows.get("Findings", "")):
                    if other not in ISSUE_FINDINGS[issue]:
                        print(f"note: {issue}'s header also names {other}, which belongs to {assigned.get(other)}")
                for label in ("Findings", "Severity", "Fix kind", "Reproduced here", "Packages"):
                    if label not in rows:
                        problems.append(f"{issue}: header row '{label}' is missing")
                for heading in ("#### Root cause", "#### Fix design", "#### Test that proves the fix",
                                "#### Proof that the fix introduces no new defects", "#### Work packages"):
                    if heading not in text:
                        problems.append(f"{issue}: subsection '{heading}' is missing")
                files.append(path)
                issues.append({"id": issue, "track": code, "agent": agent, "title": match.group("title"),
                               "rows": rows, "text": text.strip() + "\n"})

    parsed_issues, packages, errors = plancheck.parse(files)
    more, warnings = plancheck.validate(parsed_issues, packages, False, 5)
    tree, run_errors, applied, skipped = plancheck.dry_run(
        packages, "/Users/admin/Documents/ZTronLPOptimizer", set(plancheck.KINDS), None, False)
    for error in errors + more + run_errors:
        problems.append("plancheck: " + error)

    by_issue = {}
    for package in packages:
        by_issue.setdefault(package.issue, []).append(package)

    print(f"{len(issues)} of {len(ISSUE_FINDINGS)} issue sections, {len(packages)} packages, "
          f"{sum(p.minutes for p in packages)} min, {len(tree.overlay)} files touched")
    for problem in problems:
        print("PROBLEM:", problem)
    for warning in warnings:
        print("warning:", warning)
    if check_only or out is None:
        return 1 if problems else 0

    def package_span(issue):
        mine = by_issue.get(issue, [])
        if not mine:
            return "—", 0
        span = mine[0].id if len(mine) == 1 else f"{mine[0].id} – {mine[-1].id.split('.')[1]}"
        return span, sum(p.minutes for p in mine)

    # --- overview table -------------------------------------------------------------------
    overview = ["| Issue | Defect | Findings | Severity | Reproduced | Fix | Packages | Min |",
                "|---|---|---|---|---|---|---|---:|"]
    for item in issues:
        rows = item["rows"]
        span, minutes = package_span(item["id"])
        ids = " ".join(f"{fid}" for fid in ISSUE_FINDINGS[item["id"]]) or "—"
        reproduced = rows.get("Reproduced here", "").strip()
        if reproduced.startswith("yes"):
            reproduced = "old run"
        elif reproduced.startswith("not run"):
            reproduced = "no"
        else:
            reproduced = reproduced.split(":")[0].split(";")[0].strip()
        anchor = item["id"].lower()
        overview.append(
            f"| [{item['id']}](#{anchor}) | {item['title']} | {ids} | {rows.get('Severity', '')} | "
            f"{reproduced} | {rows.get('Fix kind', '')} | {span} | {minutes} |")

    # --- per-track totals -----------------------------------------------------------------
    totals = ["| Track | Sections | Packages | Minutes |", "|---|---:|---:|---:|"]
    grand_packages = grand_minutes = 0
    for code, title, groups in TRACKS:
        ids = [i for _, group in groups for i in group]
        mine = [p for p in packages if p.issue in ids]
        totals.append(f"| {code} — {title} | {len(ids)} | {len(mine)} | {sum(p.minutes for p in mine)} |")
        grand_packages += len(mine)
        grand_minutes += sum(p.minutes for p in mine)
    totals.append(f"| **Total** | **{len(ISSUE_FINDINGS)}** | **{grand_packages}** | **{grand_minutes}** |")

    # --- package index --------------------------------------------------------------------
    index = ["| ID | Package | Kind | Min | Needs |", "|---|---|---|---:|---|"]
    for package in packages:
        needs = ", ".join(package.needs) if package.needs else "—"
        index.append(f"| {package.id} | {package.title} | {package.kind} | {package.minutes} | {needs} |")

    # --- traceability ---------------------------------------------------------------------
    trace = ["| Finding | Severity | Verification | Issue | Packages | Title |", "|---|---|---|---|---|---|"]
    for fid in sorted(findings, key=lambda f: (f[1], f[0], f[3:])):
        record = findings[fid]
        issue = assigned.get(fid, "?")
        span, _ = package_span(issue)
        title = record["title"]
        if len(title) > 110:
            title = title[:107].rstrip() + "…"
        title = title.replace("|", "\\|")
        trace.append(f"| {fid} | {record['severity']} | {record['label']} | [{issue}](#{issue.lower()}) | {span} | {title} |")

    # --- files touched --------------------------------------------------------------------
    touched = {}
    for package in packages:
        for path in package.touched():
            touched.setdefault(path, []).append(package.id)
    meeting = ["| File | Packages, in order |", "|---|---|"]
    for path in sorted(touched):
        tracks = {pid[:2] for pid in touched[path]}
        if len(tracks) > 1:
            meeting.append(f"| `{path}` | {', '.join(touched[path])} |")
    all_files = ["| File | Packages |", "|---|---|"]
    for path in sorted(touched):
        all_files.append(f"| `{path}` | {', '.join(touched[path])} |")

    kinds = {}
    for package in packages:
        kinds[package.kind] = kinds.get(package.kind, 0) + 1

    placeholders = {
        "OVERVIEW_TABLE": "\n".join(overview),
        "TOTALS_TABLE": "\n".join(totals),
        "PACKAGE_INDEX": "\n".join(index),
        "TRACEABILITY": "\n".join(trace),
        "MEETING_FILES": "\n".join(meeting),
        "ALL_FILES": "\n".join(all_files),
        "N_ISSUES": str(len(ISSUE_FINDINGS)),
        "N_PACKAGES": str(len(packages)),
        "N_MINUTES": str(grand_minutes),
        "N_HOURS": f"{grand_minutes / 60:.1f}",
        "N_FILES": str(len(tree.overlay)),
        "KIND_COUNTS": ", ".join(f"{kinds[k]} {k}" for k in plancheck.KINDS if k in kinds),
    }
    for key, name in (("PI2_DECISIONS", "pi2-decisions.md"), ("PI2_NOT_DESIGNED", "pi2-not-designed.md")):
        path = os.path.join(HERE, name)
        placeholders[key] = open(path, encoding="utf-8").read().strip() if os.path.isfile(path) else ""

    def fill(text):
        for key, value in placeholders.items():
            text = text.replace("{{" + key + "}}", value)
        left = re.findall(r"\{\{[A-Z_]+\}\}", text)
        if left:
            print("unfilled placeholders:", sorted(set(left)))
        return text

    parts = [fill(open(os.path.join(HERE, "front.md"), encoding="utf-8").read()).rstrip() + "\n"]
    section = int(os.environ.get("FIRST_TRACK_SECTION", "6"))
    for code, title, groups in TRACKS:
        parts.append(f"\n## {section}. {title}\n")
        intro = os.path.join(HERE, f"track-{code}.md")
        if os.path.isfile(intro):
            parts.append(open(intro, encoding="utf-8").read().strip() + "\n")
        for item in issues:
            if item["track"] == code:
                text = item["text"]
                heading, rest = text.split("\n", 1)
                parts.append(f"\n<a id=\"{item['id'].lower()}\"></a>\n\n{heading}\n{rest}")
        section += 1
    placeholders["NEXT_SECTION"] = str(section)
    back = open(os.path.join(HERE, "back.md"), encoding="utf-8").read()
    for offset in range(0, 6):
        back = back.replace("{{S+" + str(offset) + "}}", str(section + offset))
    parts.append("\n" + fill(back).strip() + "\n")
    with open(out, "w", encoding="utf-8") as handle:
        handle.write("".join(parts))
    print(f"wrote {out}: {sum(part.count(chr(10)) for part in parts)} lines")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
