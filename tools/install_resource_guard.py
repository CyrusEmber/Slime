"""Install the repository-local Git commit guard without replacing LFS hooks."""
from pathlib import Path
import os
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
MARKER = '# SlimeGame resource guard v1'


def install(root):
    git = ['git', '-c', 'safe.directory='+root.as_posix()]
    if subprocess.run([*git, 'config', '--get', 'core.hooksPath'], cwd=root,
                      stdout=subprocess.DEVNULL).returncode != 1:
        raise SystemExit('Custom hooksPath configured. Integrate tools/check_resources.py in that hook.')
    directory = subprocess.check_output([*git, 'rev-parse', '--git-path', 'hooks'],
                                        cwd=root, text=True).strip()
    hook = root / directory / 'prepare-commit-msg'
    hook.parent.mkdir(parents=True, exist_ok=True)
    if hook.is_symlink() or (hook.exists() and MARKER not in hook.read_text(encoding='utf8').splitlines()):
        raise SystemExit(f'Existing hook preserved: {hook}')
    interpreter = shlex.quote(Path(sys.executable).as_posix())
    checker = hook.parent / 'slime-check-resources.py'
    source = ROOT / 'tools/check_resources.py'
    if checker.is_symlink() or (checker.exists() and not checker.read_bytes().startswith(MARKER.encode())):
        raise SystemExit(f'Existing file preserved: {checker}')
    checker.write_bytes(MARKER.encode()+b'\n'+source.read_bytes())
    # Other worktrees may predate the checker. Enforce the history rule there
    # too, without expecting those branches to contain today's runtime assets.
    script = f"""#!/bin/sh
{MARKER}
set -eu
bad=$(git diff --cached --name-only --diff-filter=ACMR -- ':(icase,glob)production/models/**/history/**')
if test -n "$bad"; then
    printf 'Model history must stay local:\\n%s\\n' "$bad" >&2
    exit 1
fi
if git ls-files --error-unmatch tools/check_resources.py >/dev/null 2>&1; then
    exec {interpreter} -I -B "$(dirname "$0")/slime-check-resources.py" --hook
fi
"""
    temporary = hook.with_suffix('.slime-new')
    with temporary.open('x', encoding='utf8', newline='\n') as stream:
        stream.write(script)
    temporary.chmod(0o755)
    os.replace(temporary, hook)
    print('Installed', hook)


if __name__ == '__main__':
    install(ROOT)
