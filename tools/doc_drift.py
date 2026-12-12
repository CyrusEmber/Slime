#!/usr/bin/env python3
"""Check script coverage, module owner_files and inline `file.json#nested.key` references."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_KEY = re.compile(r"`([^`\s]+\.json)#([^`\n]*)`")


def check_module(doc: Path, root: Path, owned=None) -> list[str]:
    text = doc.read_text(encoding="utf-8")
    lines = text.splitlines()
    if not lines or lines[0] != "---" or "---" not in lines[1:]:
        return ["missing owner_files front matter"]
    header = lines[1:lines.index("---", 1)]
    if "owner_files:" not in header:
        return ["missing owner_files declaration"]

    owners = []
    for line in header[header.index("owner_files:") + 1:]:
        if line and not line[0].isspace():
            break
        if line.strip():
            marker, _, path = line.strip().partition(" ")
            if marker != "-" or not path.strip():
                return [f"invalid owner_files entry {line.strip()!r}"]
            owners.append(path.strip())
    if not owners:
        return ["empty owner_files declaration"]

    if owned is not None:
        owned.update(owners)
    errors = [f"missing file {path}" for path in owners if not (root / path).is_file()]
    references = {}
    for path, key in CONFIG_KEY.findall(text):
        references.setdefault(path, set()).add(key)

    for path, keys in references.items():
        try:
            config = json.loads((root / path).read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            errors.append(f"{path}: {exc}")
            continue
        for key in sorted(keys):
            value = config
            for field in key.split("."):
                if not field or not isinstance(value, dict) or field not in value:
                    errors.append(f"missing key {path}#{key}")
                    break
                value = value[field]
    return errors


def main() -> int:
    modules = sorted((ROOT / "docs" / "modules").glob("*.md"))
    if not modules:
        print("DOC_DRIFT no module guides in docs/modules")
        return 1
    passed = True
    owned = set()
    for doc in modules:
        for error in check_module(doc, ROOT, owned):
            print(f"DOC_DRIFT {doc.relative_to(ROOT).as_posix()}: {error}")
            passed = False
    for script in sorted((ROOT / "scripts").rglob("*.gd")):
        path = script.relative_to(ROOT).as_posix()
        if path not in owned:
            print(f"DOC_DRIFT no module owner for {path}")
            passed = False
    if passed:
        print("DOC_DRIFT none")
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
