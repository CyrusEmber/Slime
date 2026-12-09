#!/usr/bin/env python3
"""
doc_drift.py — detects owner_files in docs/modules/ that changed without
their module doc changing in the same commit (or in the working tree).

Usage: python tools/doc_drift.py
Exit 0 if clean, 1 if drift detected.
"""
import subprocess
import sys
import re
from pathlib import Path

ROOT = Path(__file__).parent.parent
MODULES = ROOT / "docs" / "modules"


def _owner_files(doc: Path) -> list[str]:
    text = doc.read_text(encoding="utf-8")
    m = re.search(r"owner_files:\s*\n((?:\s+-\s+\S+\n)+)", text)
    if not m:
        return []
    return [line.strip().lstrip("- ") for line in m.group(1).splitlines() if line.strip()]


def _changed_files() -> set[str]:
    """Files changed in working tree (staged + unstaged) relative to HEAD."""
    result = subprocess.run(
        ["git", "-C", str(ROOT), "diff", "--name-only", "HEAD"],
        capture_output=True, text=True
    )
    return set(result.stdout.splitlines())


def main():
    changed = _changed_files()
    drift = []

    for doc in sorted(MODULES.glob("*.md")):
        owners = _owner_files(doc)
        if not owners:
            continue
        doc_rel = doc.relative_to(ROOT).as_posix()
        doc_changed = doc_rel in changed
        for src in owners:
            if src in changed and not doc_changed:
                drift.append((doc.name, src))

    if not drift:
        print("DOC_DRIFT none")
        return 0

    for doc_name, src in drift:
        print(f"DOC_DRIFT {doc_name} <- {src} changed without doc update")
    return 1


if __name__ == "__main__":
    sys.exit(main())
