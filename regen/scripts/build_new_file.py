#!/usr/bin/env python3
"""Build study_guide/Bible_Study_Genesis_to_Leviticus.json from regen/generated/{GEN,EXO,LEV}.json and validate it
against the schema of the existing study-guide files. Usage: build_new_file.py [--write]"""
import json, sys, glob, pathlib, hashlib, collections, re
R = pathlib.Path(__file__).resolve().parents[1]; ROOT = R.parent
OUT = ROOT / "study_guide" / "Bible_Study_Genesis_to_Leviticus.json"
BOOKS = [("GEN", "Genesis"), ("EXO", "Exodus"), ("LEV", "Leviticus")]
KEYS = ["id", "book", "chapter", "themes", "intro", "mainIdeas", "reflectionQuestion", "feelingOptions", "chapterReferenceUrl", "keyTakeaways"]
def chash(ch): return hashlib.sha1(json.dumps([ch["mainIdeas"], ch["keyTakeaways"], ch["themes"]] + [ch[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in ch], sort_keys=True).encode()).hexdigest()[:12]
dec = json.load(open(R / "review_decisions.json"))
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
errs = []; entries = []; status = {}
for b, name in BOOKS:
    gen = json.load(open(R / "generated" / f"{b}.json")) if (R / "generated" / f"{b}.json").exists() else {}
    spec = json.load(open(R / "specs" / f"{b}.json")); scr = json.load(open(R / "screening" / f"{b}.json")) if (R / "screening" / f"{b}.json").exists() else {}
    acc = json.load(open(R / "accuracy" / f"{b}.json")) if (R / "accuracy" / f"{b}.json").exists() else {}
    for c in sorted(spec, key=int):
        ch = gen.get(c)
        if not ch: errs.append(f"{b}.{c}: not generated"); continue
        un = [f for f in scr.get(c, {}).get("flags", []) if f"{f['field']}:{f['index']}:{h(f['text'])}" not in dec.get(f"{b}.{c}", {})]
        a = acc.get(c)
        if c not in scr or un: errs.append(f"{b}.{c}: similarity review incomplete"); continue
        if not a or a["status"] != "ok" or a.get("contentHash") != chash(ch): errs.append(f"{b}.{c}: accuracy review incomplete"); continue
        entries.append({"id": f"{b}.{c}", "book": name, "chapter": int(c),
            "themes": [{t["title"]: t["summary"]} for t in ch["themes"]], "intro": ch["intro"],
            "mainIdeas": [x["text"] for x in ch["mainIdeas"]], "reflectionQuestion": ch["reflectionQuestion"],
            "feelingOptions": ch["feelingOptions"],
            "chapterReferenceUrl": f"https://www.biblegateway.com/passage/?search={name}+{c}&version=NIV",
            "keyTakeaways": [x["text"] for x in ch["keyTakeaways"]]})
# schema validation against existing files
others = {}
for f in glob.glob(str(ROOT / "study_guide/*.json")):
    if pathlib.Path(f) == OUT: continue
    for o in json.load(open(f)): others[o["id"]] = o
ref = next(iter(others.values()))
for e in entries:
    if list(e) != list(ref) or list(e) != KEYS: errs.append(f"{e['id']}: key order differs")
    for k in KEYS:
        if type(e[k]) is not type(ref[k]): errs.append(f"{e['id']}: type of {k}")
    if e["id"] in others: errs.append(f"{e['id']}: duplicate id in another file")
    if len(e["mainIdeas"]) != 3 or len(e["themes"]) != 3 or not 3 <= len(e["keyTakeaways"]) <= 5: errs.append(f"{e['id']}: item counts")
    if any(len(t) != 1 for t in e["themes"]): errs.append(f"{e['id']}: theme shape")
    vals = e["mainIdeas"] + e["keyTakeaways"] + [e["intro"], e["reflectionQuestion"]] + [v for t in e["themes"] for v in t.values()] + list(e["feelingOptions"])
    if any(not isinstance(v, str) or not v.strip() or re.search(r"TODO|TBD|lorem|placeholder", v, re.I) for v in vals): errs.append(f"{e['id']}: empty/placeholder")
ids = collections.Counter(e["id"] for e in entries)
errs += [f"duplicate {i}" for i, n in ids.items() if n > 1]
report = {"file": OUT.name, "chaptersBuilt": len(entries), "expected": sum(len(json.load(open(R / "specs" / f"{b}.json"))) for b, _ in BOOKS), "errors": errs}
if "--write" in sys.argv and not errs:
    OUT.write_text(json.dumps(entries, indent=2, ensure_ascii=False) + "\n")
    reread = json.load(open(OUT), object_pairs_hook=lambda p: dict(p) if len(p) == len({k for k, _ in p}) else (_ for _ in ()).throw(ValueError("dup key")))
    report["written"] = True; report["reparseOK"] = reread == entries
(R / "validation_report_gen_lev.json").write_text(json.dumps(report, indent=1))
print(json.dumps({k: v if k != "errors" else v[:5] for k, v in report.items()}), len(errs), "errors")
