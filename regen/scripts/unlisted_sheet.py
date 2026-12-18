#!/usr/bin/env python3
"""Chapters mentioned in Part A theology notes but not printed under them -> regen/REVIEW_THEOLOGY_UNLISTED.md"""
import json, re, pathlib
R = pathlib.Path(__file__).resolve().parents[1]
books = {b["osis"]: b["book"] for b in json.load(open(R / "progress.json"))["books"]}
names = {v: k for k, v in books.items()}
out = ["# Theology review — chapters mentioned in Part A notes but not shown before", "",
       "Same method as Part A: read the content under each chapter; add `- FIX: ...` under anything that needs changing.", ""]
total = 0
for sheet in ["REVIEW_THEOLOGY.md", "REVIEW_THEOLOGY_GENESIS_TO_LEVITICUS.md"]:
    lines = open(R / sheet, encoding="utf-8").read().splitlines(); part = None; note = None; shown = set(); items = []
    def flush():
        global total
        if not note: return
        refs = []; cur = None
        for tok in re.finditer(r"\b((?:[1-3])?[A-Z]{2,3})\b(?:\s+(\d+))?|(?<=[,;] )(\d+)\b|(?<=, )(\d+)(?=[:\s,])", note):
            if tok.group(1) and tok.group(1) in books:
                cur = tok.group(1)
                refs.append((cur, int(tok.group(2) or (1 if len(json.load(open(R / "specs" / f"{cur}.json"))) == 1 else 0))))
            elif (tok.group(3) or tok.group(4)) and cur:
                refs.append((cur, int(tok.group(3) or tok.group(4))))
        missing = [(b, c) for b, c in dict.fromkeys(refs) if c and f"{b}.{c}" not in shown]
        if missing:
            items.append((note, missing))
    for ln in lines:
        if ln.startswith("## Part A"): part = "A"; continue
        if ln.startswith("## Part B"): flush(); note = None; part = "B"; continue
        if part != "A": continue
        m = re.match(r"- \[[ xX]?\] ?(.*)", ln)
        if m: flush(); note = m.group(1); shown = set(); continue
        m = re.match(r"\s*- \*\*(.+?) (\d+)\*\*", ln)
        if m and m.group(1) in names: shown.add(f"{names[m.group(1)]}.{m.group(2)}")
    flush()
    for note, missing in items:
        out.append(f"- [ ] {note}")
        for b, c in missing:
            g = json.load(open(R / "generated" / f"{b}.json")).get(str(c))
            if not g: continue
            total += 1
            out.append(f"  - **{books[b]} {c}**")
            for x in g["mainIdeas"]: out.append(f"    - Main idea: {x['text']}")
            for x in g["keyTakeaways"]: out.append(f"    - Takeaway: {x['text']}")
            for x in g["themes"]: out.append(f"    - Theme: {x['title']}" + (f" — {x['summary']}" if x["summary"] else ""))
        out.append("")
(R / "REVIEW_THEOLOGY_UNLISTED.md").write_text("\n".join(out) + "\n")
print(total, "chapter entries")
