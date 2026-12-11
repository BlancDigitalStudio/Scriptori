#!/usr/bin/env python3
"""Print KJV chapters. Usage: python3 regen/scripts/kjv.py <OSIS> <first> [last]"""
import sys, json, pathlib
R = pathlib.Path(__file__).resolve().parents[2]
d = json.load(open(R / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV" / f"{sys.argv[1]}.json"))
a = int(sys.argv[2]); z = int(sys.argv[3]) if len(sys.argv) > 3 else a
for c in range(a, z + 1):
    print(f"\n## {d['name']} {c}")
    for i, v in enumerate(d["chapters"][c - 1], 1): print(f"{i}. {v}")
