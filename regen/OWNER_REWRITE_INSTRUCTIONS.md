# Applying the owner's round-2 copyright "rewrite" decisions

`regen/owner_round2_rewrites.json` lists 23 items the owner marked "rewrite". Each entry gives the chapter, field and
index, the item text as the owner saw it, and the owner's comment. For each item:
1. Read the KJV chapter: `python3 regen/scripts/kjv.py <OSIS> <ch>`. Then read the current content:
   `python3 regen/scripts/revise.py show <OSIS> <ch>`.
2. Rewrite the item so that it follows the owner's comment.
   - Where the comment proposes KJV wording (for example "fountain of living waters", "old serpent", "broken in
     pieces"), use it.
   - Where the comment asks for more colloquial wording, write plain modern English.
   - Where the comment only names a phrase to change, rephrase that part and adjust the sentence so it reads naturally.
   - JON 2: the owner's suggested idea came from the restricted Everyday Scripture page. Express the IDEA (Jonah thanks
     God for sparing his life and credits him with his rescue) in your own words. Do not reuse the phrase
     "source of salvation", and lean on the KJV's own "Salvation is of the LORD" (v9) instead.
   - JON 4: the owner found the sentence unclear. Restructure it so it plainly says that God asks Jonah whether He
     should not spare Nineveh, a city of more than 120,000 people who "cannot discern between their right hand and
     their left hand", and also much cattle.
3. Keep the item accurate to the KJV. Keep theme titles (1-3 words) unless the comment asks otherwise. Theme summaries
   are one or two full sentences, and main ideas one sentence of about 12-30 words.
4. Save with `python3 regen/scripts/revise.py save <OSIS>` using
   {"<ch>": {"set": [{"field": "themes", "index": i, "title": "...", "summary": "...", "refs": "..."}], "kjvRead": true,
   "note": "owner round-2 copyright rewrite"}}.
   For mainIdeas or keyTakeaways, use {"field": ..., "index": i, "text": "...", "refs": "..."}.
Do not use the NIV, modern translations, regen/screening, regen/history, or /root/.regen_restricted.
