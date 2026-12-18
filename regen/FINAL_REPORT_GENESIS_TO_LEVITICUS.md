# Genesis–Leviticus completion summary (Deliverable D, phase 2)

## Deliverable A
- New file: `study_guide/Bible_Study_Genesis_to_Leviticus.json`. It uses the same naming convention, field set, field order, data types and formatting (2-space indent, UTF-8, trailing newline) as the other study-guide files.
- 117 chapters: Genesis 50, Exodus 40, Leviticus 27. No chapters are missing or duplicated, and no IDs collide with the other files.
- Every field was written new from the KJV: mainIdeas (351), keyTakeaways (532: 5 for chapters with 30+ verses, otherwise 4), themes (351, all with summaries), plus intro, reflectionQuestion and feelingOptions.
- `chapterReferenceUrl` follows the existing convention, a BibleGateway link with `version=NIV`. **Decision for you:** the whole app links to the NIV; change the convention if you'd rather link to the KJV.

## Process
The same pipeline as phase 1:
- Isolated generation from the KJV text only.
- Automated screening of every item, including intro and reflection questions, against the NIV PDF and the Everyday Scripture pages for Genesis, Exodus and Leviticus. No original study-guide content existed for these books, so there was nothing to compare against.
- Independent regeneration of flagged items, capped at 3 rounds.
- KJV accuracy review of every chapter, with corrections.
- Building and validating the file.

## Results
- Similarity: the first screen flagged 163 items (26 elevated). There were 122 independent regenerations, and 62 residual short overlaps were cleared as ordinary wording. **9 items in 8 chapters are escalated for human review**: GEN 1, 4, 24, 47; EXO 37, 38; LEV 17, 27. No elevated findings remain unresolved.
- Accuracy: all 117 chapters reviewed against the KJV. There were 65 rewrites and 16 rejected complaints; the rejections were mostly ordinary modern words such as donkey, cupbearer, acacia and bronze. 0 issues remain open. Wording borrowed from modern translations was removed, for example "hovered", "sin is crouching at the door", "breastpiece" and "goat-demons".
- Validation (`regen/validation_report_gen_lev.json`): built 117/117, errors 0, re-parse OK. No duplicate keys and no placeholders. The existing 9 study-guide files are unchanged. The tracker now shows all 1,189 chapters of the Bible as validated.
- Style: 7 main ideas run slightly long (more than 38 words). No archaic KJV wording.

## Could not be reviewed
- Insights popups (online, not supplied).
- No original study-guide text exists for these books, so that comparison doesn't apply.

## Your review (same method as before)
- `regen/REVIEW_COPYRIGHT_GENESIS_TO_LEVITICUS.md` and `regen/review_copyright_genesis_to_leviticus.csv`: the 9 items, each marked keep or rewrite.
- `regen/REVIEW_THEOLOGY_GENESIS_TO_LEVITICUS.md`: 8 sensitive and 26 other notes. The sensitive ones include Genesis 19 and 34, the Leviticus 18 and 20 sexual laws, and slavery in Exodus 21 and Leviticus 25.
- Then run `python3 scripts/build_guides.py`. Its report mode shows that all 66 books and 1,189 chapters are now picked up.

## Legal
This reduces risk but is not legal clearance. The KJV is under Crown rights in the UK, so have an IP attorney review before commercial release.
