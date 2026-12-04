#!/usr/bin/env python3
"""Builds the bundled chapter guides from the study guide JSON files.

Usage:
    python3 scripts/build_guides.py [--report]

Reads study_guide/*.json (one entry per chapter: intro, themes, mainIdeas, feelingOptions,
keyTakeaways, reflectionQuestion) and the bundled Bible text, and writes

    ScriptoriKit/Sources/ScriptoriKit/Resources/Guides/<OSIS>.json
        {"<OSIS>.<chapter>": {"intro", "themes": [{"title", "summary", "keyVerse"}], "mainIdeas",
                              "feelingOptions", "keyTakeaways", "reflectionQuestion"}}

Everything is copied verbatim except `themes`, which the study guide stores as
`[{"Title": "what the chapter says" | null}]`. The app labels each theme with the verse it is about
("v. 3"), which the study guide doesn't record, so the verse is found here: the verse whose wording
best covers the theme's description, checked against every bundled translation (the descriptions are
modern English, so the WEB matches best; the others rescue renamed people and places). A theme with
no description has no verse.
"""

import argparse
import collections
import glob
import json
import math
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
RESOURCES = ROOT / "ScriptoriKit" / "Sources" / "ScriptoriKit" / "Resources"
STUDY_GUIDE = ROOT / "study_guide"
TRANSLATIONS = ["WEB", "KJV", "ASV", "YLT"]

# A match needs at least this share of the description's (weighted) words to be believed.
MIN_COVERAGE = 0.33

STOPWORDS = set(
    """a about above after again all also am an and any are as at be because been before being both but by
    can could did do does doing down during each few for from further had has have having he her here hers him his
    how i if in into is it its itself just let may me more most my no nor not of off on once only or other our out
    over own same she should so some such than that the their them then there these they this those through to too
    under until up us very was we were what when where which while who whom why will with would you your yours
    shall thee thou thy thine ye hath doth saith unto upon""".split()
)


def stem(word):
    for suffix in ("ing", "ed", "es", "s", "ly"):
        if len(word) > len(suffix) + 3 and word.endswith(suffix):
            return word[: -len(suffix)]
    return word


# Words the NIV-style descriptions use for what the bundled translations say differently.
SYNONYMS = {
    "path": "way", "road": "way", "journey": "way", "lord": "yahweh", "jehovah": "yahweh", "god": "yahweh",
    "ruin": "perish", "destruction": "perish", "destroy": "perish", "watches": "knows", "watch": "knows",
    "teaching": "law", "instruction": "law", "righteous": "right", "upright": "right",
}


def tokens(text):
    words = re.findall(r"[a-z]+", text.lower().replace("’", "'").replace("'s", ""))
    return {SYNONYMS.get(w, stem(w)) for w in words if w not in STOPWORDS and len(w) > 2}


def load_text():
    text = {}
    for translation in TRANSLATIONS:
        for path in glob.glob(str(RESOURCES / "Bible" / translation / "*.json")):
            book = json.load(open(path))
            for number, verses in enumerate(book["chapters"], start=1):
                text[(translation, f"{book['id']}.{number}")] = verses
    return text


def match_verse(description, chapter_id, text):
    """Returns (verse number, coverage) for the verse that best covers `description`.

    A verse's words are those of every translation that numbers the chapter like the KJV (the
    NIV-style descriptions and the KJV disagree on names and wording, the other versions fill gaps).
    """
    wanted = tokens(description)
    kjv = text.get(("KJV", chapter_id))
    if not wanted or not kjv:
        return None, 0.0
    verse_tokens = [set() for _ in kjv]
    for translation in TRANSLATIONS:
        verses = text.get((translation, chapter_id))
        if verses and len(verses) == len(kjv):
            for index, verse in enumerate(verses):
                verse_tokens[index] |= tokens(verse)

    document_frequency = collections.Counter(t for have in verse_tokens for t in have)
    count = len(kjv)
    weight = {t: math.log(1 + count / document_frequency[t]) if document_frequency[t] else 0.5 for t in wanted}
    total = sum(weight.values())
    best = (0, 0.0, 0.0)  # verse, coverage, precision
    for index, have in enumerate(verse_tokens, start=1):
        shared = wanted & have
        if not shared:
            continue
        coverage = sum(weight[t] for t in shared) / total
        precision = len(shared) / max(len(have), 1)
        if (coverage, precision) > (best[1], best[2]):
            best = (index, coverage, precision)
    return best[0], best[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--report", action="store_true", help="print match quality, write nothing")
    args = parser.parse_args()

    text = load_text()
    guides = collections.defaultdict(dict)
    weak = []
    total_themes = 0
    for path in sorted(glob.glob(str(STUDY_GUIDE / "*.json"))):
        for chapter in json.load(open(path)):
            chapter_id = chapter["id"]
            book_id = chapter_id.split(".")[0]
            themes = []
            for entry in chapter["themes"]:
                (title, description), = entry.items()
                theme = {"title": title}
                if description:
                    theme["summary"] = description
                    verse, coverage = match_verse(description, chapter_id, text)
                    total_themes += 1
                    if verse and coverage >= MIN_COVERAGE:
                        theme["keyVerse"] = verse
                    else:
                        weak.append((chapter_id, title, verse, round(coverage, 2), description))
                themes.append(theme)
            guides[book_id][chapter_id] = {
                "intro": chapter["intro"],
                "themes": themes,
                "mainIdeas": chapter["mainIdeas"],
                "feelingOptions": chapter["feelingOptions"],
                "keyTakeaways": chapter["keyTakeaways"],
                "reflectionQuestion": chapter["reflectionQuestion"],
            }

    print(f"{sum(len(g) for g in guides.values())} chapters in {len(guides)} books; "
          f"{total_themes} themes with a description, {len(weak)} without a confident verse")
    for item in weak[:40]:
        print("   weak:", item)
    if args.report:
        return

    out = RESOURCES / "Guides"
    for stale in out.glob("*.json"):
        stale.unlink()
    out.mkdir(parents=True, exist_ok=True)
    for book_id, chapters in guides.items():
        ordered = dict(sorted(chapters.items(), key=lambda kv: int(kv[0].split(".")[1])))
        with open(out / f"{book_id}.json", "w", encoding="utf-8") as f:
            json.dump(ordered, f, ensure_ascii=False, indent=1)
            f.write("\n")


if __name__ == "__main__":
    main()
