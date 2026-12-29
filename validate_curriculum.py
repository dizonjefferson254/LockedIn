#!/usr/bin/env python3
"""Validate LockedIn's six-month curriculum and the links embedded in lessons."""
from __future__ import annotations

import json
from collections import Counter
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent
DATA = json.loads((ROOT / "assets" / "curriculum.json").read_text(encoding="utf-8"))
lessons = DATA["lessons"]
resources = DATA["resources"]
errors: list[str] = []

if len(lessons) != 180:
    errors.append(f"Expected 180 lessons; found {len(lessons)}")
if [item.get("index") for item in lessons] != list(range(180)):
    errors.append("Lesson indices must be sequential from 0 to 179")
if [item.get("day") for item in lessons] != list(range(1, 181)):
    errors.append("Lesson days must be sequential from 1 to 180")

month_counts = Counter(item.get("month") for item in lessons)
for month in range(1, 7):
    if month_counts[month] != 30:
        errors.append(f"Month {month} should contain 30 missions; found {month_counts[month]}")

for month in range(1, 7):
    month_lessons = [item for item in lessons if item.get("month") == month]
    reviews = [item for item in month_lessons if item.get("kind") == "review"]
    challenges = [item for item in month_lessons if item.get("kind") == "challenge"]
    if [item.get("monthDay") for item in reviews] != [7, 14, 21, 28]:
        errors.append(f"Month {month} must have weekly reviews on days 7, 14, 21 and 28")
    if len(challenges) != 1 or challenges[0].get("monthDay") != 30:
        errors.append(f"Month {month} must have one monthly challenge on day 30")

required = ("title", "task", "minutes", "resource", "resourceName", "resourceUrl", "resourceNote", "quizQuestion", "choices", "answerIndex", "explanation", "xp")
questions: set[str] = set()
for lesson in lessons:
    day = lesson.get("day", "?")
    for field in required:
        if field not in lesson or lesson[field] in (None, "", []):
            errors.append(f"Day {day}: missing {field}")
    choices = lesson.get("choices", [])
    if len(choices) != 4:
        errors.append(f"Day {day}: quiz must have four answer choices")
    elif len(set(choices)) != 4:
        errors.append(f"Day {day}: quiz choices must be distinct")
    if not isinstance(lesson.get("answerIndex"), int) or lesson.get("answerIndex", -1) not in range(4):
        errors.append(f"Day {day}: answerIndex must be 0..3")
    q = lesson.get("quizQuestion")
    if q in questions:
        errors.append(f"Day {day}: duplicate quiz prompt")
    questions.add(q)
    resource = resources.get(lesson.get("resource"))
    if resource is None:
        errors.append(f"Day {day}: unknown resource key {lesson.get('resource')!r}")
        continue
    if lesson.get("resourceUrl") != resource.get("url"):
        errors.append(f"Day {day}: lesson URL differs from the resource directory URL")
    if lesson.get("resourceName") != resource.get("name") or lesson.get("resourceNote") != resource.get("free"):
        errors.append(f"Day {day}: lesson resource label/note differs from the resource directory")
    if urlparse(resource.get("url", "")).scheme != "https":
        errors.append(f"Resource {lesson.get('resource')}: URL must use HTTPS")
    if not resource.get("free"):
        errors.append(f"Resource {lesson.get('resource')}: missing free-access explanation")

if errors:
    print("LOCKEDIN CURRICULUM VALIDATION FAILED")
    for error in errors:
        print(f" - {error}")
    raise SystemExit(1)

print("LOCKEDIN CURRICULUM VALIDATION PASSED")
print(f"Missions: {len(lessons)} across 6 months")
print(f"Weekly reviews: {sum(x['kind'] == 'review' for x in lessons)}")
print(f"Monthly challenges: {sum(x['kind'] == 'challenge' for x in lessons)}")
print(f"Unique quiz prompts: {len(questions)}")
print(f"Curated resource pages: {len(resources)}")
