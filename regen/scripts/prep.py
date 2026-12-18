#!/usr/bin/env python3
"""Phase 1: build KJV generation sources, per-book specs (counts only), and progress tracker."""
import json, glob, pathlib, collections, hashlib
ROOT = pathlib.Path(__file__).resolve().parents[2]
R = ROOT / "regen"
KJV = ROOT / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV"
ORDER = ("GEN EXO LEV NUM DEU JOS JDG RUT 1SA 2SA 1KI 2KI 1CH 2CH EZR NEH EST JOB PSA PRO ECC SNG ISA JER LAM "
         "EZK DAN HOS JOL AMO OBA JON MIC NAM HAB ZEP HAG ZEC MAL MAT MRK LUK JHN ACT ROM 1CO 2CO GAL EPH PHP COL "
         "1TH 2TH 1TI 2TI TIT PHM HEB JAS 1PE 2PE 1JN 2JN 3JN JUD REV").split()
specs = collections.defaultdict(dict); names = {}; files = {}
for f in sorted(glob.glob(str(ROOT / "study_guide/*.json"))):
    for o in json.load(open(f)):
        b, c = o["id"].split(".")
        names[b] = o["book"]; files[b] = pathlib.Path(f).name
        specs[b][c] = {"mainIdeas": len(o["mainIdeas"]), "keyTakeaways": len(o["keyTakeaways"]),
                       "themeSummary": ["null" if list(t.values())[0] is None else "sentence" for t in o["themes"]]}
progress = {"books": []}
for b in ORDER:
    d = json.load(open(KJV / f"{b}.json"))
    n = len(d["chapters"])
    out = [f"# {d['name']} (KJV, extracted from bible_versions/public_domain/kjv.pdf)\n"]
    for i, ch in enumerate(d["chapters"], 1):
        out.append(f"\n## {d['name']} {i}\n")
        out += [f"{v}. {t}" for v, t in enumerate(ch, 1)]
    (R / "kjv" / f"{b}.txt").write_text("\n".join(out) + "\n")
    if b in specs:
        (R / "specs" / f"{b}.json").write_text(json.dumps(specs[b], indent=1))
    progress["books"].append({"osis": b, "book": d["name"], "file": files.get(b), "expected": n,
        "inStudyGuide": len(specs.get(b, {})),
        "chapters": {str(i): ("pending" if str(i) in specs.get(b, {}) else "absent_from_study_guide") for i in range(1, n + 1)},
        "issues": [] if b in specs else ["Book not present in any study_guide JSON file; nothing to regenerate."]})
(R / "progress.json").write_text(json.dumps(progress, indent=1))
print(sum(p["expected"] for p in progress["books"]), sum(p["inStudyGuide"] for p in progress["books"]))
