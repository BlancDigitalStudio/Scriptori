#!/usr/bin/env python3
"""Print generated content (our own text, no restricted material) compactly. Usage: show_gen.py OSIS first [last]"""
import json, sys, pathlib
R = pathlib.Path(__file__).resolve().parents[1]
g = json.load(open(R / "generated" / f"{sys.argv[1]}.json")); a = int(sys.argv[2]); z = int(sys.argv[3]) if len(sys.argv) > 3 else a
for c in range(a, z + 1):
    ch = g.get(str(c))
    if not ch: print(f"## {c}: MISSING"); continue
    print(f"## {sys.argv[1]} {c}")
    for f in ("intro", "reflectionQuestion", "feelingOptions"):
        if f in ch: print(f"{f}: {ch[f]}")
    for f in ("mainIdeas", "keyTakeaways"):
        for i, x in enumerate(ch[f]): print(f"{f}[{i}] ({x['refs']}): {x['text']}")
    for i, x in enumerate(ch["themes"]): print(f"themes[{i}] ({x['refs']}): {x['title']} — {x['summary']}")
