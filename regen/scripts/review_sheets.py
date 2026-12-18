#!/usr/bin/env python3
"""Build owner review sheets: regen/REVIEW_COPYRIGHT.md (+ regen/review_copyright.csv to fill in)
and regen/REVIEW_THEOLOGY.md, from recorded pipeline data."""
import json, pathlib, re, hashlib, csv
R = pathlib.Path(__file__).resolve().parents[1]
import sys
args = sys.argv[1:]; SUF = ""
if "--suffix" in args: i = args.index("--suffix"); SUF = "_" + args[i + 1]; del args[i:i + 2]
import os; CH = set(filter(None, os.environ.get("CHAPTERS", "").split(","))); ONLY = set(args); SUF = SUF or (("_" + "_".join(sorted(ONLY))) if ONLY else "")
dec = json.load(open(R / "review_decisions.json"))
names = {b["osis"]: b["book"] for b in json.load(open(R / "progress.json"))["books"]}
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
SRC = {"NIV": "NIV Bible", "EverydayScripture": "Everyday Scripture", "OriginalGuide": "old study guide"}
def item(ch, field, i):
    f = field.split(".")[0]
    if f in ("intro", "reflectionQuestion"): return ch[f], "whole chapter"
    x = ch[f][i]
    return (f"{x['title']} — {x['summary']}" if f == "themes" else x["text"]), x["refs"]
rows = []; md = ["# Copyright review sheet", "",
 "For each item: read **Current text** and **Matched**. Ask: is the matched wording just ordinary words or a",
 "Bible fact anyone would write (e.g. 'the ark of the covenant', 'the king of Babylon')? Then KEEP.",
 "Is it a distinctive phrase that sounds lifted from the NIV or a study guide? Then REWRITE.",
 "Record your choice in `regen/review_copyright.csv` (column `decision`: keep or rewrite).", ""]
for p in sorted(R.glob("screening/*.json")):
    if p.name.endswith("runs.jsonl"): continue
    b = p.stem
    if ONLY and b not in ONLY: continue
    scr = json.load(open(p)); gen = json.load(open(R / "generated" / f"{b}.json"))
    for c in sorted(scr, key=int):
        for f in scr[c]["flags"]:
            d = dec.get(f"{b}.{c}", {}).get(f"{f['field']}:{f['index']}:{h(f['text'])}")
            if not d or d["decision"] != "human_review": continue
            if CH and f"{b}.{c}" not in CH: continue
            text, refs = item(gen[c], f["field"], f["index"])
            m = "; ".join(f"\"{x}\" ({SRC.get(s, s)})" for s, v in f["matches"].items() for x in v[:3]) or "overall sentence shape resembles the old study guide"
            rows.append({"chapter": f"{b}.{c}", "book": names[b], "field": f["field"].split(".")[0], "index": f["index"],
                         "kjv_refs": refs, "current_text": text, "matched": m, "decision": "", "comment": ""})
            md += [f"### {len(rows)}. {names[b]} {c} — {f['field'].split('.')[0]} #{f['index']+1} (KJV v. {refs})",
                   f"- **Current text:** {text}", f"- **Matched:** {m}", ""]
(R / f"REVIEW_COPYRIGHT{SUF}.md").write_text("\n".join(md) + "\n")
with open(R / f"review_copyright{SUF}.csv", "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys())); w.writeheader(); w.writerows(rows)
# theology sheet
HIGH = re.compile(r"rape|sexual|same-sex|child|infant|suicide|slave|cannibal|kill|destr|violen|atrocit|women|wife|wives|Jew|antisemit|prosper|healing|divorce|hate|curse|revenge|vengeance", re.I)
ABBR = {v.upper(): k for k, v in names.items()}
notes = []
for line in open(R / "generator_notes.md"):
    line = line.strip()
    if not line.startswith("- "): continue
    refs = re.findall(r"\b((?:[1-3])?[A-Z]{2,3}) (\d+)", line)
    refs = [(b, c) for b, c in refs if b in names and (not ONLY or b in ONLY)]
    if ONLY and not refs: continue
    notes.append((bool(HIGH.search(line)), line[2:], refs))
out = ["# Theology review sheet", "",
 "Each note is a caution the writer recorded. Below each note is the chapter's CURRENT content.",
 "Check only: (1) is it faithful to what the chapter says? (2) is the tone respectful for a hurting reader?",
 "(3) does it avoid taking sides on the debated point? If all yes, tick it. If not, note the chapter and item.", ""]
for prio, title in ((True, "## Part A — sensitive topics (read every one)"), (False, "## Part B — debated or technical points (skim)")):
    out += [title, ""]
    for hi, text, refs in notes:
        if hi != prio: continue
        out.append(f"- [ ] {text}")
        for b, c in dict.fromkeys(refs):
            g = json.load(open(R / "generated" / f"{b}.json")).get(c)
            if not g: continue
            out.append(f"  - **{names[b]} {c}**")
            for x in g["mainIdeas"]: out.append(f"    - Main idea: {x['text']}")
            for x in g["keyTakeaways"]: out.append(f"    - Takeaway: {x['text']}")
            for x in g["themes"]: out.append(f"    - Theme: {x['title']}" + (f" — {x['summary']}" if x["summary"] else ""))
    out.append("")
(R / f"REVIEW_THEOLOGY{SUF}.md").write_text("\n".join(out) + "\n")
print(len(rows), "copyright items;", sum(1 for n in notes if n[0]), "high-priority and", sum(1 for n in notes if not n[0]), "other theology notes")
