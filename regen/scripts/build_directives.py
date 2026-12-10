#!/usr/bin/env python3
"""Collect owner directives per chapter: FIX notes from the theology sheets (Part A), copyright decisions
with comments, approved chapters, and null-theme exemptions -> regen/revision_directives.json"""
import json, re, csv, pathlib, collections
R = pathlib.Path(__file__).resolve().parents[1]
names = {b["book"]: b["osis"] for b in json.load(open(R / "progress.json"))["books"]}
d = collections.defaultdict(lambda: {"fix": [], "copyright": [], "approvedPartA": False, "shownInPartA": False})
for sheet in ["REVIEW_THEOLOGY.md", "REVIEW_THEOLOGY_GENESIS_TO_LEVITICUS.md"]:
    cur = None; part = None; block = []
    lines = open(R / sheet, encoding="utf-8").read().splitlines()
    for ln in lines:
        if ln.startswith("## Part A"): part = "A"
        elif ln.startswith("## Part B"): part = "B"
        m = re.match(r"\s*- \*\*(.+?) (\d+)\*\*", ln)
        if m and part == "A":
            cur = f"{names[m.group(1)]}.{m.group(2)}"; d[cur]["shownInPartA"] = True
        elif re.match(r"\s*- \[[ xX]?\]", ln): cur = None if part == "A" else cur
        elif "FIX:" in ln and cur:
            d[cur]["fix"].append(ln.split("FIX:", 1)[1].strip())
for f in ["review_copyright.csv", "review_copyright_genesis_to_leviticus.csv"]:
    rows = list(csv.reader(open(R / f, encoding="utf-8-sig")))
    head, body = rows[0], rows[1:]
    for r in body:
        rec = dict(zip(head, r)); dec = (r[-2] if len(r) >= 2 else "").strip().lower()
        if dec == "rewrite":
            d[rec["chapter"]]["copyright"].append({"field": rec["field"], "index": int(rec["index"]), "current": rec["current_text"],
                                                   "matched": rec["matched"], "ownerComment": rec["comment"].strip()})
        elif rec["comment"].strip():
            d[rec["chapter"]]["copyright"].append({"field": rec["field"], "index": int(rec["index"]), "current": rec["current_text"],
                                                   "keepButNote": rec["comment"].strip()})
for k, v in d.items():
    if v["shownInPartA"] and not v["fix"]: v["approvedPartA"] = True
EXEMPT = {"MAT.26": ["Betrayal"], "MAT.27": ["Mockery", "Faithful Witness"], "JHN.21": ["Provision", "Discipleship"], "ACT.11": ["Inclusion"]}
for k, t in EXEMPT.items(): d[k]["keepThemes"] = t
out = {k: v for k, v in sorted(d.items())}
(R / "revision_directives.json").write_text(json.dumps(out, indent=1, ensure_ascii=False))
print(len(out), "chapters;", sum(len(v["fix"]) for v in out.values()), "FIX;", sum(len(v["copyright"]) for v in out.values()), "copyright;",
      sum(v["approvedPartA"] for v in out.values()), "approved")
print([k for k, v in out.items() if v["fix"]])
