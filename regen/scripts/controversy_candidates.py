#!/usr/bin/env python3
"""Screen every KJV chapter for controversial / hard topics (lexicon + curated list).
Writes regen/controversy/candidates.json: {"OSIS.ch": [topics...]}. A screening aid only;
agents still scan every chapter's themes and takeaways in their range."""
import json, re, glob, pathlib
R = pathlib.Path(__file__).resolve().parents[2]
LEX = {
 "slavery": r"\bbond(?:man|men|maid|maids|woman|women|servants?)\b|bought with (?:his|thy) money|\bmaidservants?\b|servants?,? be obedient|\bmasters?\b.*\bservants?\b|\bservants?\b.*\bmasters?\b|\bpossession for ever\b",
 "women": r"\bconcubines?\b|\bkeep silence\b|\busurp authority\b|head of the woman|\bsubjection\b.*\b(?:wives|women)\b|\bwives\b.*\bsubmit|\bin childbearing\b|\bher uncleanness\b|\bmany wives\b|\bstrange (?:wives|women)\b|\bcaptive\b.*\bwoman\b|\bwoman\b.*\bcaptive\b",
 "divorce": r"\bdivorce(?:ment|d)?\b|\bput away (?:his|her|your|thy) wife\b|\bputteth away\b",
 "sexual_violence": r"\bforced her\b|\bhumbled her\b|\bravish|\babused her\b|\blay with her\b|\bdefiled her\b|\bknow them\b",
 "warfare_destruction": r"\butterly destroy|\bsave alive nothing\b|\bslew all\b|\bleft none remaining\b|\bboth man and woman\b|\binfant and suckling\b|\blittle ones\b.*\b(?:dash|slay|kill)|\bdash(?:ed|eth)?\b.*\blittle ones\b|\bedge of the sword\b",
 "ethnic_foreigners": r"\bstrangers?\b|\bforeigners?\b|\bgentiles\b|\bsamaritans?\b|\bshall not enter into the congregation\b|\bdogs\b",
 "collective_generational": r"visiting the iniquity|\bchildren'?s? teeth\b|\bthird and fourth generation\b|\bhis sons, and his daughters\b.*\bstoned\b|\ball that he had\b.*\bburned\b|\bhouse(?:hold)?\b.*\bswallowed\b",
 "judgment_eternal": r"\bhell\b|\beverlasting (?:fire|punishment|destruction)\b|\blake of fire\b|\bouter darkness\b|\bgnashing of teeth\b|\bworm dieth not\b|\bfire (?:is not|shall never be) quenched\b|\bdamnation\b",
 "authority_submission": r"\bpowers that be\b|\bbe subject\b|\bsubmit yourselves\b|\bordinance of man\b|\bobey them that have the rule\b|\bobey (?:god|your|them)\b|\bhonour the king\b",
 "family_discipleship_cost": r"\bhate not his father\b|\blet the dead bury\b|\bnot to send peace, but a sword\b|\bat variance against\b|\bfather against the son\b|\bforsake(?:th)? not all\b|\bleft (?:house|all)\b",
 "wealth_poverty": r"\busury\b|\bsell (?:that|whatsoever) thou hast\b|\bcamel\b.*\bneedle\b|\brich man\b|\bricher?\b|\bthe poor\b|\briches\b|\bprosper",
 "sexuality": r"\blie with mankind\b|\bagainst nature\b|\beffeminate\b|\babusers of themselves\b|\bsodom\b|\bfornication\b|\badulter(?:y|er|ers|ess)\b|\bwhoredoms?\b|\buncover (?:the )?nakedness\b",
 "religious_exclusivity": r"no man cometh unto the father|none other name|\bhe that believeth not\b|\bno other gods\b|\bother gods\b",
 "church_discipline": r"deliver such an one unto satan|put away from among|\bheretick\b|\bwithdraw yourselves\b|\bhave no company\b|\bexcommunicat|\bbe unto thee as an heathen\b",
 "predestination": r"\bpredestinat|\belect\b|\bfore-?ordained\b|\bharden(?:ed|eth)?\b.*\bheart\b|\bvessels of wrath\b|\bpotter\b|\bchosen us\b",
 "forgiveness_after_harm": r"\bseventy times seven\b|\bforgive (?:not|us|them|men)\b|\btrespass against\b",
 "capital_punishment_harsh_law": r"\bshall surely be put to death\b|\bstone (?:him|her|them) with stones\b|\bstoned (?:him|her|them)\b|\bsuffer a witch\b|\beye for (?:an )?eye\b|\bstubborn and rebellious son\b|\bcut off her hand\b",
 "imprecation_violence_prayer": r"\blet his children be fatherless\b|\bdasheth thy little ones\b|\bbreak their teeth\b|\bwash his feet in the blood\b|\blet them be confounded\b",
 "disability_purity": r"\bblind\b.*\blame\b|\bhath a blemish\b|\bunclean\b|\bleprosy\b",
 "suffering_god_hidden": r"\bwhy hast thou forsaken\b|\bcurse god\b|\blet the day perish\b|\bhow long, o lord\b|\bdestroy him without cause\b",
}
CURATED = """GEN 3 4 6 9 16 19 20 21 22 29 30 34 38 39; EXO 4 7 9 11 12 20 21 22 32 34; LEV 10 12 15 18 19 20 21 24 25 27;
NUM 5 12 15 16 21 25 31 33; DEU 2 3 7 13 17 20 21 22 23 24 25 28; JOS 6 7 8 10 11; JDG 1 3 4 11 15 16 19 20 21;
RUT 1 3 4; 1SA 6 15 18 22 25 28 30 31; 2SA 6 11 12 13 16 21 24; 1KI 2 11 18 20; 2KI 2 3 6 9 10 17 23; 1CH 13 21;
2CH 25 28; EZR 9 10; NEH 13; EST 2 9; JOB 1 2 3 9 38 42; PSA 2 22 44 58 69 88 109 137 139; PRO 7 13 22 23 31;
ECC 7 9; SNG 1 5 8; ISA 13 45 53 63; JER 5 18 20 44; LAM 2 3; EZK 9 16 18 20 23; DAN 12; HOS 1 2 3 9 13; AMO 3;
JON 4; NAM 3; MAL 1 2; MAT 5 7 10 13 15 16 18 19 22 24 25 27; MRK 7 9 10 16; LUK 12 14 16 18 19; JHN 2 6 8 14 15;
ACT 5 10 15; ROM 1 8 9 11 13 14; 1CO 5 6 7 11 14 16; 2CO 6; GAL 3; EPH 1 5 6; COL 3; 1TH 4; 2TH 1 3; 1TI 2 3 5 6;
TIT 1 2; PHM 1; HEB 6 10 12; JAS 2 5; 1PE 2 3; 2PE 2; 1JN 5; JUD 1; REV 2 14 17 19 20 21"""
cur = {}
for grp in CURATED.replace("\n", " ").split(";"):
    p = grp.split()
    for c in p[1:]: cur.setdefault(f"{p[0]}.{c}", []).append("curated")
out = {}
for p in glob.glob(str(R / "ScriptoriKit/Sources/ScriptoriKit/Resources/Bible/KJV/*.json")):
    b = pathlib.Path(p).stem; d = json.load(open(p))
    for i, ch in enumerate(d["chapters"], 1):
        t = " ".join(ch).lower(); hits = [k for k, rx in LEX.items() if re.search(rx, t)]
        weak = {"wealth_poverty", "ethnic_foreigners", "disability_purity", "religious_exclusivity"}
        key = f"{b}.{i}"
        if key in cur or [h for h in hits if h not in weak] or len(hits) >= 3:
            out[key] = sorted(set(hits + cur.get(key, [])))
json.dump(out, open(R / "regen/controversy/candidates.json", "w"), indent=0)
print(len(out), "candidate chapters")
