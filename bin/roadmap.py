#!/usr/bin/env python3
"""
Write _data/roadmap.json from the cards of the Galette roadmap that have a
"Mobile version": https://github.com/orgs/galette/projects/5

Run it from anywhere, with the GitHub CLI signed in: bin/roadmap.py
"""

import datetime
import json
import re
import subprocess
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "_data" / "roadmap.json"
PREFIX = "Mobile application: "
FIELD = "Mobile version"
STATUSES = {"Released": "done", "Done": "done", "In progress": "progress",
            "Planned": "planned", "On hold": "hold", "Idea": "idea"}


def parse(body):
    """First paragraph of a card, and its checklist"""
    paragraphs = re.split(r"\n\s*\n", body.strip())
    summary = "" if paragraphs[0].startswith("- ") else " ".join(paragraphs[0].split())
    steps = [{"text": text.strip(), "done": mark != " "}
             for mark, text in re.findall(r"^- \[([ xX])\] (.+)$", body, re.M)]
    return summary, steps


def project(command):
    """What the GitHub CLI knows about the project"""
    return json.loads(subprocess.run(
        ["gh", "project", command, "5", "--owner", "galette", "--limit", "1000", "--format", "json"],
        check=True, capture_output=True, text=True).stdout)


def main():
    versions = [option["name"] for field in project("field-list")["fields"]
                if field["name"] == FIELD for option in field["options"]]
    cards = []
    for item in project("item-list")["items"]:
        version = item.get(FIELD.lower())
        if not version:
            continue
        body = item["content"].get("body") or ""
        title = item["title"].removeprefix(PREFIX)
        summary, steps = parse(body)
        cards.append({
            "title": title[0].upper() + title[1:],
            "version": version,
            "status": STATUSES.get(item.get("status"), "idea"),
            "progress": round(100 * sum(s["done"] for s in steps) / len(steps)) if steps else None,
            "summary": summary,
            "steps": steps,
        })
    if not cards:
        raise SystemExit("No card about the mobile application: the data is left as is.")
    # The order of the project is kept within a version
    cards.sort(key=lambda card: versions.index(card["version"]))
    data = {"updated": datetime.date.today().isoformat(), "cards": cards}
    OUTPUT.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
