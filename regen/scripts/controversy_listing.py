#!/usr/bin/env python3
"""Write regen/CONTROVERSY_CHANGES.md: every theme/takeaway changed in the controversial-passages review, as it reads now."""
import json, glob, pathlib, collections
R = pathlib.Path(__file__).resolve().parents[1]
books = json.load(open(R / "progress.json"))["books"]; names = {b["osis"]: b["book"] for b in books}; order = [b["osis"] for b in books]
prog = json.load(open(R / "controversy/progress.json")); changed = collections.defaultdict(set)
for f in glob.glob(str(R / "history/*.jsonl")):
    for l in open(f):
        h = json.loads(l)
        if h.get("reason") in ("controversy", "owner-concise-revision"): changed[h["chapter"]].add((h["field"], h["index"]))
def cur(k): b, c = k.split("."); return json.load(open(R / f"generated/{b}.json"))[c]
md = ["# Controversial passages review: what changed", "",
      "Every theme and takeaway changed in the controversial-passages review, as it reads now (after the owner's concise revision and the copyright and accuracy fixes).",
      "Chapters flagged for scholarly or pastoral review are listed first.", "", "## Flagged for scholarly or pastoral review", ""]
for k, v in prog.items():
    if v.get("flag"):
        b, c = k.split("."); ch = cur(k); md += [f"### {names[b]} {c}", f"- **Why flagged:** {v['flag']}"]
        md += [f"- Takeaway {i+1}: {t['text']}" for i, t in enumerate(ch["keyTakeaways"])] + [""]
md += ["## All changed items", ""]
for k in sorted(changed, key=lambda k: (order.index(k.split(".")[0]), int(k.split(".")[1]))):
    b, c = k.split("."); ch = cur(k); md.append(f"### {names[b]} {c}")
    for f, i in sorted(changed[k]):
        if f == "keyTakeaways" and i < len(ch[f]): md.append(f"- **Takeaway {i+1}:** {ch[f][i]['text']}")
        elif f == "themes" and i < len(ch[f]): t = ch[f][i]; md.append(f"- **Theme \"{t['title']}\":** {t['summary']}")
    md.append("")
(R / "CONTROVERSY_CHANGES.md").write_text("\n".join(md) + "\n"); print(len(changed), "chapters listed")
