# Continuation guide (resume from the last checkpoint)

State lives in regen/: generated/ (new content + verse refs), screening/ (similarity results + run history),
fix_tasks/, history/ (replaced items), review_decisions.json (triage/qualitative clearances), accuracy/
(Phase 4 reviews), progress.json / PROGRESS.md, validation_report.json, generator_notes.md.
Restricted reference texts (NIV PDF extract, Everyday Scripture pages, baseline JSONs) are NOT committed;
kept at /root/.regen_restricted (outside the agents' shared scratchpad; rebuild if lost, see "restricted dir" below) — they are used only for screening.

Pipeline per book:
1. Generate: agent follows regen/INSTRUCTIONS.md, saves via scripts/save_gen.py (KJV only).
2. Screen: `python3 regen/scripts/screen.py <restricted_dir> <OSIS...>`
3. Fix: `python3 regen/scripts/make_fix_tasks.py <OSIS...>` then an agent follows regen/FIX_INSTRUCTIONS.md.
   Repeat 2-3 until make_fix_tasks reports 0 items (max ~3 rounds; then mark leftovers human_review in
   review_decisions.json).
4. Accuracy review: agent follows regen/ACCURACY_INSTRUCTIONS.md (`scripts/acc_todo.py` lists chapters needing review; saves to accuracy/ with a content hash). Resolve issues with an agent following regen/ACCFIX_INSTRUCTIONS.md (`scripts/accfix.py`), then rescreen.
5. `python3 regen/scripts/finalize.py --merge` writes the three fields into study_guide/ and validates.

restricted dir layout: niv/<OSIS>.txt (pdftotext of the NIV PDF split by book title lines after the TOC),
es/<NAME>.txt (Everyday Scripture .mhtml pages from study_guide/*.zip converted to text),
baseline/*.json (original study_guide JSONs; also recoverable from git commit in regen/BASELINE_COMMIT).

To find remaining generation work: compare regen/specs/<OSIS>.json keys against regen/generated/<OSIS>.json.

## Status
COMPLETE as of this commit: all 1,072 study-guide chapters regenerated, screened, accuracy-reviewed, merged and validated. See regen/FINAL_REPORT.md.

## Round 2 (owner feedback, Dec 2026) — in progress
Directives: regen/revision_directives.json (built by scripts/build_directives.py from the owner's review sheets/CSVs).
Revision agents follow regen/REVISION_INSTRUCTIONS.md and save with scripts/revise.py (show/save). Progress:
regen/revision_progress.json (chapters revised). To find remaining chapters, compare specs against that file.
Follow-ups to handle after the pass: regen/round2_followups.md (e.g. remove LUK 7 and GEN 34 replacement takeaways).
After the pass: rescreen all books, fix/escalate flags, sync accuracy hashes for revised chapters, independent check of
OT Christ-link takeaways, build_new_file.py --write + finalize.py --merge, regenerate review sheet for unlisted Part A
chapters, update reports.

## Controversial-passages review (round 3) — state
- Audit: DONE for all 1,189 chapters (regen/controversy/progress.json; 503 items changed in 409 chapters; flags NUM 31, NAM 3).
- Similarity fix round 1: tasks in regen/controversy/fix_round1.json (4 groups). Group 0 done; groups 1-3 were
  interrupted by the usage limit (partly saved). To resume: re-run screen.py on all books, then
  make_fix_tasks.py --later, rebuild the remaining list, and rerun fix agents (CONTROVERSY_INSTRUCTIONS.md,
  "Similarity fix pass"). After a second round use make_fix_tasks.py --final to escalate leftovers to human review.
- Then: accuracy re-review of changed chapters (acc_todo.py lists them; ACCURACY_INSTRUCTIONS.md round 3),
  accfix for issues, build_new_file.py --write, finalize.py --merge, audit.py, and a FINAL_REPORT_ROUND3.md.
- Open owner question: Jonah 4 takeaway ends with a crisis-line pointer — keep or remove?
- Round 3 COMPLETE (2026-12-11): merged and validated; report regen/FINAL_REPORT_ROUND3.md; owner review files
  regen/review_copyright_ROUND3.csv and regen/CONTROVERSY_CHANGES.md (flagged: NUM 31, NAM 3).
