#!/usr/bin/env python3
"""List Old Testament items that reference Jesus/Christ/the cross/the NT, with each chapter's main ideas for context."""
import json, re, sys, pathlib
R = pathlib.Path(__file__).resolve().parents[1]
OT = "GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SNG ISA JER LAM EZK DAN HOS JOL AMO OBA JON MIC NAM HAB ZEP HAG ZEC MAL".split()
pat = re.compile(r"\b(Jesus|Christ|cross|gospel|New Testament|Hebrews|Matthew|Paul|Revelation)\b")
books = sys.argv[1:] or OT
for b in books:
    g = json.load(open(R / "generated" / f"{b}.json"))
    for c in sorted(g, key=int):
        ch = g[c]; hits = []
        for f in ("mainIdeas", "keyTakeaways"):
            for i, x in enumerate(ch[f]):
                if pat.search(x["text"]): hits.append(f"  {f}[{i}] (v{x['refs']}): {x['text']}")
        for i, t in enumerate(ch["themes"]):
            if t["summary"] and pat.search(t["summary"]): hits.append(f"  themes[{i}] (v{t['refs']}): {t['title']} — {t['summary']}")
        if hits:
            print(f"## {b} {c}  (context: " + " | ".join(x["text"] for x in ch["mainIdeas"]) + ")")
            print("\n".join(hits))
