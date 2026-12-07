#!/usr/bin/env python3
"""Deliverables B and D: per-chapter copyright/originality + accuracy audit (copyright_audit.jsonl),
AUDIT_SUMMARY.md and FINAL_REPORT.md, built only from recorded pipeline data (no new judgments)."""
import json, glob, pathlib, collections, hashlib
R = pathlib.Path(__file__).resolve().parents[1]
def load(p, d): p = pathlib.Path(p); return json.load(open(p)) if p.exists() else d
decisions = load(R / "review_decisions.json", {})
val = load(R / "validation_report.json", {})
progress = load(R / "progress.json", {"books": []})
def h(s): return hashlib.sha1(s.encode()).hexdigest()[:10]
NO_ES = {"ZEC"}
out = open(R / "copyright_audit.jsonl", "w"); tot = collections.Counter(); human = []; acc_open = []
for bk in progress["books"]:
    b = bk["osis"]
    if not bk["inStudyGuide"]: continue
    gen = load(R / "generated" / f"{b}.json", {}); scr = load(R / "screening" / f"{b}.json", {})
    acc = load(R / "accuracy" / f"{b}.json", {})
    runs = [json.loads(l) for l in open(R / "screening" / f"{b}.runs.jsonl")] if (R / "screening" / f"{b}.runs.jsonl").exists() else []
    hist = [json.loads(l) for l in open(R / "history" / f"{b}.jsonl")] if (R / "history" / f"{b}.jsonl").exists() else []
    for c in sorted(gen, key=int):
        ch = gen[c]; cid = f"{b}.{c}"
        first = next((r["results"][c] for r in runs if c in r["results"]), {"flags": []})
        init = collections.Counter(f["risk"] for f in first["flags"])
        h_sim = [e for e in hist if e["chapter"] == cid and e.get("reason") != "accuracy"]
        h_acc = [e for e in hist if e["chapter"] == cid and e.get("reason") == "accuracy"]
        final_flags = scr.get(c, {}).get("flags", [])
        dec = decisions.get(cid, {})
        fin = []
        for f in final_flags:
            d = dec.get(f"{f['field']}:{f['index']}:{h(f['text'])}")
            fin.append({"field": f["field"], "index": f["index"], "risk": f["risk"],
                        "decision": d["decision"] if d else "unresolved", "basis": d["note"] if d else "",
                        "matchedFragments": [x for v in f["matches"].values() for x in v][:3]})
        hr = [x for x in fin if x["decision"] == "human_review"]
        if hr: human.append((cid, len(hr)))
        a = acc.get(c, {})
        if a.get("status") == "issues": acc_open.append(cid)
        risk = "elevated" if any(x["decision"] == "unresolved" and x["risk"] == "elevated" for x in fin) else \
               "needs_review" if hr or any(x["decision"] == "unresolved" for x in fin) else "low"
        rec = {"chapter": cid, "book": bk["book"], "kjvSource": "bible_versions/public_domain/kjv.pdf (biblical text only)",
               "fieldsReviewed": ["mainIdeas", "keyTakeaways", "themes"],
               "supportingVerses": {"mainIdeas": [x["refs"] for x in ch["mainIdeas"]], "keyTakeaways": [x["refs"] for x in ch["keyTakeaways"]],
                                    "themes": [x["refs"] for x in ch["themes"]]},
               "restrictedSourcesCompared": ["NIV Bible PDF (book-level text)"] + ([] if b in NO_ES else ["Everyday Scripture book page"]) + ["Original study guide (same chapter, all three fields)"],
               "sourcesNotAccessible": ["Insights / informational popups behind chapterReferenceUrl (online, not supplied)"] + (["Everyday Scripture page for Zechariah (not in supplied zip)"] if b in NO_ES else []),
               "initialScreen": {"flaggedItems": len(first["flags"]), "byRisk": dict(init)},
               "correctiveActions": {"itemsRegeneratedForSimilarity": len(h_sim), "itemsRewrittenForAccuracy": len(h_acc)},
               "finalScreen": fin, "finalCopyrightRisk": risk,
               "accuracyReview": {"status": a.get("status", "not_reviewed"), "openIssues": a.get("issues", []), "resolutions": a.get("resolutions", [])},
               "humanReviewRequired": bool(hr) or a.get("status") == "issues" or not a}
        out.write(json.dumps(rec, ensure_ascii=False) + "\n")
        tot["chapters"] += 1; tot["mainIdeas"] += len(ch["mainIdeas"]); tot["keyTakeaways"] += len(ch["keyTakeaways"]); tot["themes"] += len(ch["themes"])
        tot["initialFlags"] += len(first["flags"]); tot["initialElevated"] += init["elevated"]
        tot["regenSim"] += len(h_sim); tot["rewriteAcc"] += len(h_acc); tot["risk_" + risk] += 1
        tot["clearedFlags"] += sum(1 for x in fin if x["decision"] == "cleared"); tot["humanFlags"] += len(hr)
        tot["accResolutions"] += len(a.get("resolutions", [])); tot["accRejected"] += sum(1 for x in a.get("resolutions", []) if x["action"] == "reject")
out.close()
(R / "AUDIT_SUMMARY.json").write_text(json.dumps({"totals": tot, "humanReviewCopyright": human, "accuracyOpen": acc_open}, indent=1))
print(json.dumps(tot)); print("human-review chapters:", len(human), "| accuracy open:", len(acc_open))
