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
