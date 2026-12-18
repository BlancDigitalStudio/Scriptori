#!/usr/bin/env python3
"""Resolve accuracy issues. Usage:
  accfix.py list OSIS            -> prints open issues with the current item text (our own content)
  accfix.py save OSIS < {"<ch>": [{"field","index","action":"rewrite","text"|("title","summary"),"refs","note"}
                                  | {"field","index","action":"reject","note":"why the issue is mistaken"}]}
A chapter whose issues are all resolved is marked ok (contentHash refreshed, resolution logged)."""
import json, sys, pathlib, hashlib, datetime, fcntl
R = pathlib.Path(__file__).resolve().parents[1]; cmd, b = sys.argv[1], sys.argv[2]
_lock = open(R / "generated" / ".lock", "w"); fcntl.flock(_lock, fcntl.LOCK_EX)
ap = R / "accuracy" / f"{b}.json"; acc = json.load(open(ap)); gp = R / "generated" / f"{b}.json"; gen = json.load(open(gp))
def chash(ch): return hashlib.sha1(json.dumps([ch["mainIdeas"], ch["keyTakeaways"], ch["themes"]] + [ch[k] for k in ("intro", "reflectionQuestion", "feelingOptions") if k in ch], sort_keys=True).encode()).hexdigest()[:12]
if cmd == "list":
    for c, v in acc.items():
        if v["status"] != "issues": continue
        for i in v["issues"]:
            f0 = i["field"]
            it = gen[c][f0] if f0 in ("intro", "reflectionQuestion", "feelingOptions") else gen[c][f0][i["index"]]
            print(json.dumps({"chapter": c, "field": i["field"], "index": i["index"], "problem": i["problem"], "current": it}, ensure_ascii=False))
    sys.exit()
new = json.load(sys.stdin); now = datetime.datetime.now(datetime.timezone.utc).isoformat()
for c, items in new.items():
    v = acc[str(c)]; open_ = {(i["field"], i["index"]) for i in v["issues"]}
    for it in items:
        k = (it["field"], it["index"]); assert k in open_, f"{c}: {k} not an open issue"
        if it["action"] == "rewrite" and k[0] in ("intro", "reflectionQuestion", "feelingOptions"):
            old = gen[str(c)][k[0]]
            if k[0] == "feelingOptions":
                o = it.get("options"); assert isinstance(o, list) and len(o) == 4 and len(set(o)) == 4 and all(x.isalpha() and x[0].isupper() for x in o), "options: 4 distinct capitalized words"
                gen[str(c)][k[0]] = o
            else:
                t = it.get("text", "").strip(); assert t, "text required"
                if k[0] == "reflectionQuestion": assert t.endswith("?"), "question must end with ?"
                gen[str(c)][k[0]] = t
            with open(R / "history" / f"{b}.jsonl", "a") as h:
                h.write(json.dumps({"chapter": f"{b}.{c}", "field": k[0], "index": 0, "old": old, "at": now, "reason": "accuracy"}, ensure_ascii=False) + "\n")
        elif it["action"] == "rewrite":
            old = gen[str(c)][k[0]][k[1]]
            if k[0] == "themes":
                assert it.get("title") and len(it["title"].split()) <= 3
                gen[str(c)][k[0]][k[1]] = {"title": it["title"], "summary": it["summary"] if old["summary"] is not None else None, "refs": it["refs"]}
            else:
                assert it.get("text", "").strip()
                gen[str(c)][k[0]][k[1]] = {"text": it["text"], "refs": it["refs"]}
            with open(R / "history" / f"{b}.jsonl", "a") as h:
                h.write(json.dumps({"chapter": f"{b}.{c}", "field": k[0], "index": k[1], "old": old, "at": now, "reason": "accuracy"}, ensure_ascii=False) + "\n")
        else:
            assert it["action"] == "reject" and it.get("note")
        v.setdefault("resolutions", []).append({"field": k[0], "index": k[1], "action": it["action"], "note": it.get("note", ""), "at": now})
        v["issues"] = [i for i in v["issues"] if (i["field"], i["index"]) != k]
    if not v["issues"]:
        v["status"] = "ok"; v["contentHash"] = chash(gen[str(c)])
gp.write_text(json.dumps(gen, indent=1, ensure_ascii=False)); ap.write_text(json.dumps(acc, indent=1, ensure_ascii=False))
print("resolved", sum(len(x) for x in new.values()))
