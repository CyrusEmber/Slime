"""Read-only inventory of the legacy model workspace."""
import hashlib
import json
import os
import re
import subprocess
from collections import Counter
from pathlib import Path

if __package__:
    from . import model_board as board
else:
    import model_board as board


ORIGINALS = Path('assets/models/Ledenary')
SOURCES = Path('assets/models/source')
OUTPUT = Path('output')


def classify(path):
    if path.is_relative_to(ORIGINALS):
        name = path.relative_to(ORIGINALS).parts[0]
        return {'Hero1': 'hero1', 'Ashen Dawn': 'ashen_dawn',
                '20261216175816的全部文件.zip': 'hero1'}.get(name), 'original', None
    if path.is_relative_to(board.ART):
        dawn = path.relative_to(board.ART).parts[0] == 'Ashen Dawn'
        return 'ashen_dawn' if dawn else 'hero1', 'art', None
    if path.is_relative_to(board.REVIEW):
        return 'hero1', 'review', None
    if path.is_relative_to(SOURCES):
        return 'hero1', 'source', None
    if path.parts[0] in ('tools', 'scripts') or path.name == 'model-board.cmd':
        owner = next((m for m in board.MODELS if m in path.stem), 'shared')
        return owner, 'probe' if path.suffix == '.gd' else 'script', None
    archived = path.is_relative_to(board.ARCHIVE)
    relative = path.relative_to(board.ARCHIVE if archived else OUTPUT)
    name = relative.parts[0]
    if name in ('shoulder_review_v11.py', 'shoulder_sheet_v11.py', 'Hero1-Arm-References.png'):
        return 'hero1', 'review', None
    if name == 'hero1_run':
        return 'hero1', 'animation', None
    key = board.identify(name)
    if not key or key[0] not in board.MODELS or key[1] not in board.PARTS:
        return None, 'unclassified', None
    model, part, number = key
    if model == 'ashen_dawn' and part in ('greave', 'leg'):
        part += '_l'
    alias = re.fullmatch(r'V(\d+)-[\w-]+', path.stem, re.I)
    if alias and path.suffix.lower() in board.TYPES:
        number = int(alias[1])
    version = f'v{number}' if isinstance(number, int) else number
    target = Path('assets/models/production') / model
    if archived:
        target /= 'archive'
    target = target / 'parts' / part / version / 'legacy' / relative
    return model, 'archive' if archived else 'output', target.as_posix()


def files(root):
    for folder in (OUTPUT, board.ARCHIVE, ORIGINALS, board.ART, board.REVIEW):
        parent = root / folder
        if not board.safe(parent, root):
            raise ValueError(f'Linked inventory directory: {folder}')
        if not parent.is_dir():
            continue
        for directory, dirs, names in os.walk(parent, onerror=raise_error):
            directory = Path(directory)
            for name in dirs + names:
                path = directory / name
                if not board.safe(path, root):
                    raise ValueError(f'Linked inventory entry: {path}')
            for name in names:
                if name != '.gdignore':
                    yield directory / name
    for pattern in ('assets/models/source/Hero1*', 'tools/hero1*.py', 'tools/ashen_dawn*.py',
                    'tools/model_board.*', 'tools/probe_hero1*.gd', 'scripts/hero1*.gd', 'model-board.cmd'):
        for path in root.glob(pattern):
            if board.safe(path, root) and path.is_file():
                yield path


def raise_error(error):
    raise error


def script_paths(path):
    text = path.read_text(encoding='utf-8-sig')
    probe = re.search(r'const OUT\s*:?=\s*"res://([^"]+)"', text)
    for number, line in enumerate(text.splitlines(), 1):
        for match in re.finditer(r'''['"](?:res://)?((?:[A-Za-z]:[\\/]|assets/models/|ref/art-direction/|tools/|scripts/|output/|hero1_|ashen_dawn_)[^'"\n]*)['"]''', line):
            name = match[1].replace('\\', '/').rstrip('/')
            if name.startswith(('hero1_', 'ashen_dawn_')):
                if path.name == 'model_board.py':
                    continue
                if 'out.parent' in line and '/work' in text:
                    model = 'hero1' if name.startswith('hero1_') else 'ashen_dawn'
                    name = f'assets/models/production/{model}/work/{name}'
                else:
                    name = 'output/' + name
            if 'out.parent' in line and '.is_file()' in line and 'Study-' in line:
                yield number, name, 'optional_view'
                continue
            yield number, name, 'destination' if re.match(r'\s*(?:out|OUT)\s*:?=', line) else 'script'
        for name in re.findall(r'''g\.out\s*/\s*['"]([^'"]+)['"]''', line):
            yield number, 'output/ashen_dawn_02/' + name, 'script'
        for module in re.findall(r'\b(?:from|import) ((?:hero1|ashen_dawn)\w*)', line):
            yield number, 'tools/' + module + '.py', 'script'
        if probe:
            for name in re.findall(r'_load_glb\("([^"]+\.glb)"', line):
                yield number, probe[1] + name, 'script'


def blend_paths(blender, paths, origins=None):
    command = [blender, '--background', '--factory-startup', '--disable-autoexec', '--python-exit-code', '1',
               '--python', str(Path(__file__).with_name('model_blend_paths.py')), '--', *map(str, paths)]
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if result.returncode:
        raise RuntimeError(result.stdout[-2000:].decode(errors='replace'))
    for line in result.stdout.splitlines():
        if line.startswith(b'MODEL_PATHS '):
            source, external, packed, weak = json.loads(line[12:])
            if origins is not None:
                origins[Path(source)] = weak
            yield Path(source), external, packed


def stamp(path):
    info = path.stat()
    return info.st_ino, info.st_size, info.st_mtime_ns


def inventory(root, blender=None):
    root = root.resolve()
    entries, snapshots, dependencies, blends = {}, {}, [], []
    active, unreadable = set(), {}

    def edge(consumer, name, kind, line=None):
        path = root / name
        if not path.is_relative_to(root) or '..' in path.parts:
            state = 'external'
        elif '{' in name or '*' in name or name.endswith('_'):
            state = 'dynamic'
        elif not board.safe(path, root):
            state = 'linked'
        else:
            state = 'present' if path.exists() else 'missing'
            name = path.relative_to(root).as_posix()
        dependencies.append(dict(consumer=consumer.relative_to(root).as_posix(), path=name, kind=kind,
                                 line=line, state=state))

    initial = set(files(root))
    for path in sorted(initial):
        relative = path.relative_to(root)
        name = relative.as_posix()
        owner, kind, target = classify(relative)
        item = entries[name] = dict(source=name, owner=owner, kind=kind, target=target, sha256=None)
        try:
            snapshots[path] = stamp(path)
            item['bytes'] = snapshots[path][1]
            if path.suffix.lower() in ('.tmp', '.part', '.lock', '.partial') or not item['bytes']:
                active.add(name)
            if owner is None:
                continue
            with path.open('rb') as stream:
                item['sha256'] = hashlib.file_digest(stream, 'sha256').hexdigest()
            if path.suffix.lower() == '.blend' and name not in active:
                blends.append(path)
            if path.suffix in ('.gd', '.py'):
                for line, dependency, role in script_paths(path):
                    edge(path, dependency, role, line)
        except OSError as error:
            unreadable[name] = str(error)
    if blender and blends:
        origins = {}
        for source, external, packed in blend_paths(blender, blends, origins):
            entries[source.relative_to(root).as_posix()].update(packed=packed, appended_from=origins[source])
            for name in external:
                edge(source, Path(name).as_posix(), 'blend')
    for path in initial.symmetric_difference(files(root)):
        active.add(path.relative_to(root).as_posix())
    for path, before in snapshots.items():
        try:
            if stamp(path) == before:
                continue
        except OSError:
            pass
        active.add(path.relative_to(root).as_posix())
    for name in active:
        if name in entries:
            entries[name]['sha256'] = None
    unresolved = [name for name, item in entries.items() if item['owner'] is None]
    unchecked = [name for name, item in entries.items() if name.lower().endswith('.blend') and 'packed' not in item]
    summary = dict(counts=dict(Counter(i['kind'] for i in entries.values())), unresolved=unresolved,
                   active_writes=sorted(active), unreadable=unreadable, unchecked_blends=unchecked,
                   archive_present=(root / board.ARCHIVE).is_dir(),
                   dependencies=dict(Counter(d['state'] for d in dependencies if d['kind'] != 'destination')),
                   optional_views=sorted({d['path'] for d in dependencies
                                          if d['kind'] == 'optional_view' and d['state'] == 'missing'}),
                   missing_inputs=sorted({d['path'] for d in dependencies
                                          if d['kind'] not in ('destination', 'optional_view') and d['state'] == 'missing'}))
    return dict(dry_run=True, summary=summary, files=list(entries.values()), dependencies=dependencies)
