#!/usr/bin/env python3
"""Phase 3 stage 1: automated similarity screening of regen/generated/<OSIS>.json.
Usage: python3 regen/scripts/screen.py <restricted_dir> [OSIS ...]
restricted_dir holds niv/<OSIS>.txt (NIV PDF text by book), es/*.txt (Everyday Scripture pages) and
baseline/*.json (original study guide). Restricted texts are never written into the repo; only
short matched n-grams are recorded in regen/screening/<OSIS>.json.
Comparisons per generated item: NIV book text, Everyday Scripture page for the book, original
study-guide fields of the same chapter (all three), and the KJV chapter (quotation check)."""
import json, re, sys, glob, pathlib, difflib
R = pathlib.Path(__file__).resolve().parents[1]; ROOT = R.parent
RD = pathlib.Path(sys.argv[1])
STOP = set("""a an the and or but of to in on at by for with from as is are was were be been being it its this that these those
he she they them his her their him we us our you your i me my not no so if then than when who whom which what how all
into out up down over about after before through do does did done have has had will would shall can could may might
must just also there here one own more most very""".split())
ES = {"GEN":"GENESIS","EXO":"EXODUS","LEV":"LEVITICUS","NUM":"NUMBERS","DEU":"DEUTERONOMY","JOS":"JOSHUA","JDG":"JUDGES","RUT":"RUTH","1SA":"1_and_2_SAMUEL","2SA":"1_and_2_SAMUEL",
 "1KI":"1_and_2_KINGS","2KI":"1_and_2_KINGS","1CH":"1_and_2_CHRONICLES","2CH":"1_and_2_CHRONICLES","EZR":"EZRA","NEH":"NEHEMIAH",
 "EST":"ESTHER","JOB":"JOB","PSA":"PSALMS","PRO":"PROVERBS","ECC":"ECCLESIASTES","SNG":"SONG_OF_SOLOMON","ISA":"ISAIAH",
 "JER":"JEREMIAH","LAM":"LAMENTATIONS","EZK":"EZEKIEL","DAN":"DANIEL","HOS":"HOSEA","JOL":"JOEL","AMO":"AMOS","OBA":"OBADIAH",
 "JON":"JONAH","MIC":"MICAH","NAM":"NAHUM","HAB":"HABAKKUK","ZEP":"ZEPHANIAH","HAG":"HAGGAI","ZEC":None,"MAL":"MALACHI",
 "MAT":"MATTHEW","MRK":"MARK","LUK":"LUKE","JHN":"JOHN","ACT":"ACTS","ROM":"ROMANS","1CO":"1_and_2_CORINTHIANS",
 "2CO":"1_and_2_CORINTHIANS","GAL":"GALATIANS","EPH":"EPHESIANS","PHP":"PHILIPPIANS","COL":"COLOSSIANS",
 "1TH":"1_and_2_THESSALONIANS","2TH":"1_and_2_THESSALONIANS","1TI":"1_and_2_TIMOTHY","2TI":"1_and_2_TIMOTHY","TIT":"TITUS",
 "PHM":"PHILEMON","HEB":"HEBREWS","JAS":"JAMES","1PE":"1_and_2_PETER","2PE":"1_and_2_PETER","1JN":"1_2_and_3_JOHN",
 "2JN":"1_2_and_3_JOHN","3JN":"1_2_and_3_JOHN","JUD":"JUDE","REV":"REVELATION"}
def toks(s): return re.findall(r"[a-z0-9]+", s.lower().replace("’", "'").replace("'", ""))
def grams(t, n): return {tuple(t[i:i+n]) for i in range(len(t) - n + 1)}
def content(g): return [w for w in g if w not in STOP]
baseline = {}
for f in glob.glob(str(RD / "baseline/*.json")):
    for o in json.load(open(f)): baseline[o["id"]] = o
kjv_all = {p.stem: json.load(open(p)) for p in (ROOT / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV").glob("*.json")}
def matches(t, ref_grams_by_n, minn):
    """longest shared n-grams (>= minn) between token list t and reference gram sets"""
    found = []
    for n in range(max(ref_grams_by_n), minn - 1, -1):
        for g in grams(t, n) & ref_grams_by_n[n]:
            if not any(" ".join(g) in f for f in found) and len(content(g)) >= 2:
                found.append(" ".join(g))
    return found
def gramsets(text, lo, hi):
    t = toks(text); return {n: grams(t, n) for n in range(lo, hi + 1)}
books = sys.argv[2:] or sorted(p.stem for p in (R / "generated").glob("*.json"))
summary = {}
for b in books:
    gen = json.load(open(R / "generated" / f"{b}.json"))
    niv = gramsets(open(RD / "niv" / f"{b}.txt").read(), 4, 12)
    es = gramsets(open(RD / "es" / f"{ES[b]}.txt").read(), 4, 12) if ES.get(b) else None
    res = {}
    for c, ch in gen.items():
        cid = f"{b}.{c}"; orig = baseline.get(cid)
        otexts = (orig["mainIdeas"] + orig["keyTakeaways"] + [x for t in orig["themes"] for k, v in t.items() for x in (k, v) if x]) if orig else []
        og = gramsets(" ".join(otexts), 4, 12) if otexts else None
        kj = gramsets(" ".join(kjv_all[b]["chapters"][int(c) - 1]), 4, 14)
        kjv_words = set(toks(" ".join(kjv_all[b]["chapters"][int(c) - 1])))
        otitles = {k.lower() for t in orig["themes"] for k in t} if orig else set()
        items = [("mainIdeas", i, x["text"]) for i, x in enumerate(ch["mainIdeas"])] + \
                [("keyTakeaways", i, x["text"]) for i, x in enumerate(ch["keyTakeaways"])] + \
                [("themes.summary", i, x["summary"]) for i, x in enumerate(ch["themes"]) if x["summary"]] + \
                [(f, 0, ch[f]) for f in ("intro", "reflectionQuestion") if ch.get(f)]
        flags = []
        for fld, i, text in items:
            t = toks(text); f = {}
            for name, gs in (("NIV", niv), ("EverydayScripture", es), ("OriginalGuide", og)):
                if gs is None: continue
                m = matches(t, gs, 4)
                # 4-grams are common; keep 4-grams only if they hold a word absent from the KJV chapter (translation-specific)
                m = [x for x in m if len(x.split()) >= 5 or any(w not in kjv_words and w not in STOP for w in x.split())]
                if m: f[name] = m
            best = max((difflib.SequenceMatcher(None, t, toks(o)).ratio() for o in otexts), default=0)
            q = [x for x in matches(t, kj, 7)]
            longest = max([len(x.split()) for v in f.values() for x in v] + [0])
            nonkjv = any(any(w not in kjv_words and w not in STOP for w in x.split()) and len(x.split()) >= 5
                         for v in f.values() for x in v)
            if longest >= 8 or best >= 0.6: risk = "elevated"
            elif nonkjv or longest >= 6 or best >= 0.45 or q: risk = "needs_review"
            else: risk = "low"
            if risk != "low":
                flags.append({"field": fld, "index": i, "text": text, "risk": risk, "matches": f,
                              "maxSeqSimToOriginal": round(best, 2), "kjvQuote": q})
        same_titles = [x["title"] for x in ch["themes"] if x["title"].lower() in otitles]
        res[c] = {"flags": flags, "themeTitlesSameAsOriginal": same_titles,
                  "sources": ["NIV PDF (book text)"] + (["Everyday Scripture page"] if es else []) + (["Original study guide"] if orig else [])}
    (R / "screening" / f"{b}.json").write_text(json.dumps(res, indent=1, ensure_ascii=False))
    with open(R / "screening" / f"{b}.runs.jsonl", "a") as log:
        log.write(json.dumps({"at": __import__("datetime").datetime.now(__import__("datetime").timezone.utc).isoformat(), "results": res}, ensure_ascii=False) + "\n")
    n = sum(len(v["flags"]) for v in res.values())
    summary[b] = {"chapters": len(res), "flagged": n,
                  "elevated": sum(1 for v in res.values() for x in v["flags"] if x["risk"] == "elevated")}
print(json.dumps(summary))
