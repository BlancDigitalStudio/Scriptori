#!/usr/bin/env python3
"""Parse the owner's regen/CONTROVERSY_CHANGES_REVISED.md against the exported regen/CONTROVERSY_CHANGES.md and the
current generated content. Writes regen/concise/owner_revisions.json: [{chapter, index, base, owner, current, conflict}]."""
import json, re, pathlib
R = pathlib.Path(__file__).resolve().parents[1]
names = {b["book"]: b["osis"] for b in json.load(open(R / "progress.json"))["books"]}
def parse(p):
    out = {}; sec = None; ch = None
    for line in open(p):
        line = line.rstrip("\n")
        if line.startswith("## "): sec = "flag" if "Flagged" in line else "all"
        m = re.match(r"### (.+) (\d+)$", line)
        if m: ch = f"{names[m.group(1)]}.{m.group(2)}"; continue
        m = re.match(r"- (?:\*\*)?Takeaway (\d+):(?:\*\*)? (.*)$", line)
        if m and ch: out.setdefault((ch, int(m.group(1)) - 1), {})[sec] = m.group(2).strip()
        m = re.match(r'- \*\*Theme "(.+)":\*\* (.*)$', line)
        if m and ch: out.setdefault((ch, "theme:" + m.group(1)), {})[sec] = m.group(2).strip()
    return out
base, own = parse(R / "CONTROVERSY_CHANGES.md"), parse(R / "CONTROVERSY_CHANGES_REVISED.md")
res = []; gens = {}
for k, v in own.items():
    ch, i = k
    b, c = ch.split(".")
    g = gens.setdefault(b, json.load(open(R / "generated" / f"{b}.json")))[c]
    for sec, txt in v.items():
        bt = base.get(k, {}).get(sec)
        if isinstance(i, str):
            if txt != bt: res.append({"chapter": ch, "theme": i[6:], "section": sec, "base": bt, "owner": txt, "note": "theme changed"})
            continue
        cur = g["keyTakeaways"][i]["text"] if i < len(g["keyTakeaways"]) else None
        res.append({"chapter": ch, "index": i, "section": sec, "base": bt, "owner": txt, "current": cur,
                    "changedByOwner": txt != bt, "conflict": cur != bt})
json.dump(res, open(R / "concise" / "owner_revisions.json", "w"), indent=1, ensure_ascii=False)
import collections
print(len(res), collections.Counter((r.get("section"), r.get("changedByOwner"), r.get("conflict")) for r in res))
print("theme changes:", [r for r in res if "theme" in r][:3])
