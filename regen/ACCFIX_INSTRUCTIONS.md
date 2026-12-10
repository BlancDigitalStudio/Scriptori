# Resolving accuracy issues (Phase 4 corrective action)

Read regen/INSTRUCTIONS.md first (all writing rules apply). For each book you are given:
1. `python3 regen/scripts/accfix.py list <OSIS>` shows each open issue, the reviewer's complaint and the current item.
2. Read the KJV chapter (`python3 regen/scripts/kjv.py <OSIS> <ch>`) and decide: is the complaint correct?
   - Correct: rewrite the item so it is accurate (fresh wording, same field; keep theme summary null if it is null).
   - Mistaken (reviewers can miscount or misread): reject with a short note citing the verses.
3. Save: `python3 regen/scripts/accfix.py save <OSIS> <<'JSON'
{"7": [{"field": "keyTakeaways", "index": 1, "action": "rewrite", "text": "...", "refs": "2-5", "note": "removed unsupported claim"}],
 "3": [{"field": "mainIdeas", "index": 0, "action": "reject", "note": "vv5-8: 4 + 9 = 13 sons"}]}
JSON`
Do not open study_guide/, other translations, regen/screening/ or regen/history/.

Guidance on "modern wording" complaints: the content is SUPPOSED to use plain modern English. Replacing an
archaic KJV word with its ordinary modern equivalent (ass -> donkey, raiment -> clothes, money/silver,
butler -> cupbearer or wine steward) is fine — reject such complaints, noting that it is ordinary English.
Accept the complaint (and rewrite) only when the wording is a distinctive multi-word rendering or
interpretive gloss that sounds lifted from a particular modern translation, or when it changes the meaning.

Round-2 guidance on Old Testament "points ahead to Jesus/the cross" complaints: the OWNER explicitly asked for modest
links from guilt/repentance to God's mercy in Jesus where natural. So don't simply delete them. If the complaint is
that the link overclaims, rewrite it as a clearly labelled Christian reading ("Christians see in this a picture of..."
/ "For Christians, this echoes...") tied to what the chapter actually shows, or, if the chapter really gives no natural
connection, turn it into a plain today-application. Reject only if the link is already modest and clearly labelled.

Owner directives take precedence: if a complaint targets content the owner explicitly requested (see
`python3 regen/scripts/revise.py show <OSIS> <ch>` → OWNER FIX lines, e.g. LEV 25's link to Lev 19:34, GEN 9's note),
keep the owner's requested point and only fix genuine inaccuracies in its wording; say so in your note.
