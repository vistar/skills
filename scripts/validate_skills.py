#!/usr/bin/env python3
"""Validate every skill in skills/ against the Agent Skills spec (agentskills.io)."""
import json
import re
import sys
from pathlib import Path

import yaml

NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")


def check_skill(skill_dir: Path, errors: list[str]) -> None:
    rel = skill_dir.relative_to(skill_dir.parent.parent)
    md = skill_dir / "SKILL.md"
    if not md.is_file():
        errors.append(f"{rel}: missing SKILL.md")
        return
    text = md.read_text(encoding="utf-8")
    if not text.startswith("---"):
        errors.append(f"{rel}: SKILL.md has no YAML frontmatter")
        return
    try:
        meta = yaml.safe_load(text.split("---", 2)[1])
    except yaml.YAMLError as e:
        errors.append(f"{rel}: invalid frontmatter: {e}")
        return
    if not isinstance(meta, dict):
        errors.append(f"{rel}: frontmatter is not a mapping")
        return
    name = meta.get("name")
    if not isinstance(name, str) or not NAME_RE.match(name) or len(name) > 64:
        errors.append(f"{rel}: bad name {name!r} (lowercase letters/digits/hyphens, max 64)")
    elif name != skill_dir.name:
        errors.append(f"{rel}: name {name!r} must equal folder name")
    desc = meta.get("description")
    if not isinstance(desc, str) or not desc.strip():
        errors.append(f"{rel}: description is required")
    elif len(desc) > 1024:
        errors.append(f"{rel}: description too long ({len(desc)} > 1024)")
    if len(text.splitlines()) > 500:
        print(f"WARNING: {rel}: SKILL.md is over 500 lines", file=sys.stderr)


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    skills = root / "skills"
    errors: list[str] = []
    count = 0
    for skill_dir in sorted(skills.iterdir()):
        if not skill_dir.is_dir():
            continue
        count += 1
        check_skill(skill_dir, errors)
    try:
        json.loads((root / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
    except Exception as e:
        errors.append(f".claude-plugin/marketplace.json: invalid JSON: {e}")
    if errors:
        for e in errors:
            print(f"ERROR: {e}", file=sys.stderr)
        print(f"{len(errors)} problem(s) in {count} skill(s)", file=sys.stderr)
        return 1
    print(f"OK: {count} skill(s) valid, marketplace.json parses")
    return 0


if __name__ == "__main__":
    sys.exit(main())
