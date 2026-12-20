#!/usr/bin/env python3
"""
Write _data/roadmap.json from the cards of the Galette roadmap that are about
the mobile application: https://github.com/orgs/galette/projects/5

Run it from anywhere, with the GitHub CLI signed in: bin/roadmap.py
"""

import datetime
import json
import re
import subprocess
from pathlib import Path

OUTPUT = Path(__file__).resolve().parent.parent / "_data" / "roadmap.json"
PREFIX = "Mobile application: "
STATUSES = {"Released": "done", "Done": "done", "In progress": "progress",
            "Planned": "planned", "On hold": "hold", "Idea": "idea"}
ORDER = ["done", "progress", "planned", "hold", "idea"]


def parse(body):
    """First paragraph of a card, and its checklist"""
    paragraphs = re.split(r"\n\s*\n", body.strip())
    summary = "" if paragraphs[0].startswith("- ") else " ".join(paragraphs[0].split())
    steps = [{"text": text.strip(), "done": mark != " "}
             for mark, text in re.findall(r"^- \[([ xX])\] (.+)$", body, re.M)]
    return summary, steps


def main():
    answer = subprocess.run(
        ["gh", "project", "item-list", "5", "--owner", "galette", "--limit", "1000", "--format", "json"],
        check=True, capture_output=True, text=True).stdout
    cards = []
    for item in json.loads(answer)["items"]:
        body = item["content"].get("body") or ""
        if item.get("area") != "Mobile" and "mobile application" not in body.lower():
            continue
        title = item["title"].removeprefix(PREFIX)
        summary, steps = parse(body)
        cards.append({
            "title": title[0].upper() + title[1:],
            "status": STATUSES.get(item.get("status"), "idea"),
            "progress": round(100 * sum(s["done"] for s in steps) / len(steps)) if steps else None,
            "summary": summary,
            "steps": steps,
        })
    if not cards:
        raise SystemExit("No card about the mobile application: the data is left as is.")
    # The order of the project is kept within a status
    cards.sort(key=lambda card: ORDER.index(card["status"]))
    data = {"updated": datetime.date.today().isoformat(), "cards": cards}
    OUTPUT.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


if __name__ == "__main__":
    main()
