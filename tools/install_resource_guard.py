"""Install the repository-local Git commit guard without replacing LFS hooks."""
from pathlib import Path
import os
import shlex
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
MARKER = '# SlimeGame resource guard v1'


def write_hook(hook, script):
    temporary = hook.with_suffix('.slime-new')
    with temporary.open('x', encoding='utf8', newline='\n') as stream:
        stream.write(script)
    temporary.chmod(0o755)
    os.replace(temporary, hook)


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
    push = hook.parent / 'pre-push'
    if push.is_symlink():
        raise SystemExit(f'Existing hook preserved: {push}')
    original = push.read_text(encoding='utf8') if push.exists() else ''
    if MARKER in original.splitlines():
        original = original.partition('# Original pre-push hook\n')[2].removesuffix(')\n')
    if original and not original.strip().endswith('git lfs pre-push "$@"'):
        raise SystemExit(f'Existing hook preserved: {push}')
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
    {interpreter} -I -B "$(dirname "$0")/slime-check-resources.py" --hook
fi
if git ls-files --error-unmatch tools/performance.py >/dev/null 2>&1 || git cat-file -e HEAD:tools/performance.py 2>/dev/null; then
    suite=auto
    case "$(git branch --show-current)" in
        main|master)
            if test "${{2-}}" = merge || test "${{2-}}" = squash || git rev-parse -q --verify MERGE_HEAD >/dev/null; then
                suite=all
            fi ;;
    esac
    {interpreter} -B tools/performance.py "$suite" --commit-check
fi
"""
    # Replay the exact ref list to LFS after checking the outgoing release.
    release = f"""#!/bin/sh
{MARKER}
set -eu
refs=$(cat)
if test -n "$refs"; then
    full=no
    while read -r local_ref oid remote_ref old; do
        case "$remote_ref" in
            refs/tags/v[0-9]*|refs/tags/release-*|refs/tags/[0-9]*)
                test "$local_ref" != "(delete)" || continue
                if test "$(git rev-parse "$oid^{{tree}}")" != "$(git write-tree)"; then
                    echo "Check out the tagged release before pushing it." >&2
                    exit 1
                fi
                full=yes ;;
        esac
    done <<EOF
$refs
EOF
    if test "$full" = yes; then
        {interpreter} -B tools/performance.py all --commit-check
    fi
fi
"""
    if original:
        release += 'if test -n "$refs"; then printf "%s\\n" "$refs"; fi | (\n# Original pre-push hook\n' + original.rstrip() + '\n)\n'
    write_hook(push, release)
    write_hook(hook, script)
    # A fast-forward produces no commit and would bypass prepare-commit-msg.
    for branch in ('main', 'master'):
        option = f'branch.{branch}.mergeOptions'
        if subprocess.run([*git, 'config', '--get', option], cwd=root, stdout=subprocess.DEVNULL).returncode == 1:
            subprocess.run([*git, 'config', '--local', option, '--no-ff'], cwd=root, check=True)
    print('Installed', hook)


if __name__ == '__main__':
    install(ROOT)
