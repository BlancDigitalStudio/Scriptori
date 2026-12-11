#!/usr/bin/env python3
"""Status tracking, merge (Phase 5), validation (Phase 6), audit and progress reports.
Usage: finalize.py [--merge]  (restricted dir not needed; uses regen/ artifacts and the baseline git commit)
Chapter status ladder: pending -> generated -> similarity_reviewed -> biblically_reviewed -> written -> validated
(needs_review if a residual flag was escalated to human review or an accuracy issue is unresolved)."""
import json, sys, glob, pathlib, hashlib, subprocess, collections, re
R = pathlib.Path(__file__).resolve().parents[1]; ROOT = R.parent
FIELDS = ("mainIdeas", "keyTakeaways", "themes")
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
def load(p, default):
    return json.load(open(p)) if pathlib.Path(p).exists() else default
decisions = load(R / "review_decisions.json", {})
base_commit = open(R / "BASELINE_COMMIT").read().strip()
def baseline_file(name):
    r = subprocess.run(["git", "-C", str(ROOT), "show", f"{base_commit}:study_guide/{name}"], capture_output=True, text=True)
    return json.loads(r.stdout) if r.returncode == 0 else None
def flag_state(b, c, scr):
    """returns (state, unresolved flags) state in clean|cleared|human"""
    un = []; human = []
    for f in scr.get(c, {}).get("flags", []):
        d = decisions.get(f"{b}.{c}", {}).get(f"{f['field']}:{f['index']}:{h(f['text'])}")
        if not d: un.append(f)
        elif d["decision"] == "human_review": human.append(f)
    return un, human
def TEXTFIX(t):
    for a, z in (("The text", "This chapter"), ("the text", "this chapter"), ("This text", "This chapter"), ("this text", "this chapter")):
        t = re.sub(r"\b" + a + r"\b", z, t)
    return t
def to_json_fields(ch):
    return {"mainIdeas": [x["text"] for x in ch["mainIdeas"]], "keyTakeaways": [x["text"] for x in ch["keyTakeaways"]],
            "themes": [{x["title"]: x["summary"]} for x in ch["themes"]]}
def dupkeys(pairs):
    keys = [k for k, _ in pairs]
    if len(keys) != len(set(keys)): raise ValueError(f"duplicate keys {keys}")
    return dict(pairs)
progress = json.load(open(R / "progress.json")); status = {}; issues = collections.defaultdict(list)
for bk in progress["books"]:
    b = bk["osis"]
    if not bk["inStudyGuide"]: continue
    gen = load(R / "generated" / f"{b}.json", {}); scr = load(R / "screening" / f"{b}.json", {})
    acc = load(R / "accuracy" / f"{b}.json", {})
    for c in bk["chapters"]:
        s = "pending"
        if c in gen:
            s = "generated"
            if c in scr:
                un, human = flag_state(b, c, scr)
                if not un:
                    s = "similarity_reviewed"
                    if human: issues[f"{b}.{c}"].append(f"{len(human)} item(s) escalated for human copyright review")
                    a = acc.get(c)
                    chg = gen[c]
                    cur = hashlib.sha1(json.dumps([chg["mainIdeas"], chg["keyTakeaways"], chg["themes"]] + [chg[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in chg], sort_keys=True).encode()).hexdigest()[:12]
                    if a and a.get("contentHash") != cur: a = None  # content changed since review: needs re-review
                    if a and a["status"] == "ok": s = "biblically_reviewed"
                    elif a: issues[f"{b}.{c}"].append("accuracy issues unresolved"); s = "needs_review"
        status[f"{b}.{c}"] = s
# ---- merge
merged = 0
if "--merge" in sys.argv:
    for f in sorted(glob.glob(str(ROOT / "study_guide/*.json"))):
        data = json.load(open(f, encoding="utf-8"), object_pairs_hook=dupkeys); changed = False
        for o in data:
            b, c = o["id"].split(".")
            if status.get(o["id"]) in ("biblically_reviewed",):
                new = to_json_fields(load(R / "generated" / f"{b}.json", {})[c])
                for k in FIELDS:
                    if o[k] != new[k]: o[k] = new[k]; changed = True
                for k in ("intro", "reflectionQuestion"):
                    t = TEXTFIX(o[k])
                    if t != o[k]: o[k] = t; changed = True
                merged += 1
        if changed:
            open(f, "w", encoding="utf-8").write(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
# ---- validation
val = {"files": {}, "errors": [], "baselineCommit": base_commit}
seen = collections.Counter(); placeholder = re.compile(r"\b(TODO|TBD|lorem|placeholder|xxx)\b|\.\.\.$", re.I)
for f in sorted(glob.glob(str(ROOT / "study_guide/*.json"))):
    name = pathlib.Path(f).name
    try:
        cur = json.load(open(f, encoding="utf-8"), object_pairs_hook=dupkeys)
    except Exception as e:
        val["errors"].append(f"{name}: parse/duplicate-key error {e}"); continue
    raw = open(f, encoding="utf-8").read()
    if raw != json.dumps(cur, indent=2, ensure_ascii=False) + "\n": val["errors"].append(f"{name}: formatting drift")
    old = baseline_file(name); fe = []
    if old is None:  # new file created in this project (validated by build_new_file.py); record status only
        for n in cur:
            seen[n["id"]] += 1
            b, c = n["id"].split(".")
            g = load(R / "generated" / f"{b}.json", {}).get(c)
            if g and status.get(n["id"]) == "biblically_reviewed" and to_json_fields(g) == {k: n[k] for k in FIELDS}:
                status[n["id"]] = "written"
        val["files"][name] = {"chapters": len(cur), "errors": [], "newFile": True}
        continue
    if len(old) != len(cur): fe.append("chapter count changed")
    for o, n in zip(old, cur):
        seen[n["id"]] += 1
        if list(o.keys()) != list(n.keys()): fe.append(f"{n['id']}: key order/set changed")
        for k in o:
            if k not in FIELDS and o[k] != n.get(k) and not (k in ("intro", "reflectionQuestion") and TEXTFIX(o[k]) == n.get(k)):
                fe.append(f"{n['id']}: unauthorized change to {k}")
        # round-2 owner authorizations: null themes may be explained or removed; takeaways may grow (max 5)
        if len(n["mainIdeas"]) != len(o["mainIdeas"]): fe.append(f"{n['id']}: mainIdeas count changed")
        if not min(3, len(o["keyTakeaways"])) <= len(n["keyTakeaways"]) <= 5: fe.append(f"{n['id']}: keyTakeaways count outside allowed range")
        nulls = sum(1 for t in o["themes"] if list(t.values())[0] is None)
        if not len(o["themes"]) - nulls <= len(n["themes"]) <= len(o["themes"]) or not n["themes"]: fe.append(f"{n['id']}: themes count outside allowed range")
        for z in n["themes"]:
            if len(z) != 1: fe.append(f"{n['id']}: theme shape changed")
        for k in ("mainIdeas", "keyTakeaways"):
            if any(not isinstance(x, str) or not x.strip() or placeholder.search(x) for x in n[k]): fe.append(f"{n['id']}: empty/placeholder {k}")
        if any(not list(t.keys())[0].strip() or (list(t.values())[0] is not None and (not list(t.values())[0].strip() or placeholder.search(list(t.values())[0]))) for t in n["themes"]):
            fe.append(f"{n['id']}: empty/placeholder theme")
        coinc = [list(a.keys())[0] for a, z in zip(o["themes"], n["themes"]) if a == z]
        if coinc: val.setdefault("themeTitlesCoincidingWithOriginal", {})[n["id"]] = coinc
        if any(x in o[k] for k in ("mainIdeas", "keyTakeaways") for x in n[k]): fe.append(f"{n['id']}: an original sentence survived")
        if status.get(n["id"]) == "biblically_reviewed":
            b, c = n["id"].split(".")
            exp = to_json_fields(load(R / "generated" / f"{b}.json", {})[c])
            if all(exp[k] == n[k] for k in FIELDS): status[n["id"]] = "written"
    val["files"][name] = {"chapters": len(cur), "errors": fe}; val["errors"] += fe
dups = [k for k, v in seen.items() if v > 1]
if dups: val["errors"].append(f"duplicate chapter ids {dups}")
if not val["errors"]:
    for k, v in status.items():
        if v == "written": status[k] = "validated"
gs = subprocess.run(["git", "-C", str(ROOT), "status", "--porcelain"], capture_output=True, text=True).stdout.split("\n")
val["modifiedOutsideScope"] = [l for l in gs if l.strip() and not re.search(r" (study_guide/|regen/)", l)]
val["chaptersInStudyGuide"] = sum(seen.values()); val["booksInStudyGuide"] = len({k.split('.')[0] for k in seen})
val["statusCounts"] = collections.Counter(status.values())
(R / "validation_report.json").write_text(json.dumps(val, indent=1))
# ---- progress
for bk in progress["books"]:
    b = bk["osis"]
    for c in bk["chapters"]:
        if f"{b}.{c}" in status: bk["chapters"][c] = status[f"{b}.{c}"]
    v = list(bk["chapters"].values()); rank = ["pending", "needs_review", "generated", "similarity_reviewed", "biblically_reviewed", "written", "validated"]
    ge = lambda s: sum(1 for x in v if x in rank[rank.index(s):])
    bk.update({"regenerated": ge("generated") + v.count("needs_review"), "similarityReviewed": ge("similarity_reviewed") + v.count("needs_review"),
               "biblicallyReviewed": ge("biblically_reviewed"), "technicallyValidated": v.count("validated"),
               "remaining": bk["inStudyGuide"] - v.count("validated"),
               "issues": [i for i in bk["issues"] if "not present" in i] + [f"{k}: {m}" for k, ms in issues.items() if k.startswith(b + ".") for m in ms],
               "completion": "n/a (no study guide data)" if not bk["inStudyGuide"] else ("complete" if v.count("validated") == bk["inStudyGuide"] else "in progress")})
(R / "progress.json").write_text(json.dumps(progress, indent=1))
md = ["| Book | Expected | In guide | Regenerated | Similarity reviewed | Accuracy reviewed | Validated | Remaining | Status |", "|---|---|---|---|---|---|---|---|---|"]
for bk in progress["books"]:
    md.append(f"| {bk['book']} | {bk['expected']} | {bk['inStudyGuide']} | {bk.get('regenerated',0)} | {bk.get('similarityReviewed',0)} | {bk.get('biblicallyReviewed',0)} | {bk.get('technicallyValidated',0)} | {bk.get('remaining',0)} | {bk.get('completion','n/a (no study guide data)')} |")
(R / "PROGRESS.md").write_text("# Progress tracker\n\n" + "\n".join(md) + "\n")
print("merged", merged, "| status", dict(val["statusCounts"]), "| validation errors", len(val["errors"]), val["errors"][:5], "| outside scope", val["modifiedOutsideScope"])
