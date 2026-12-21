"""Read one part's status or one game's cue bindings without loading media."""
import argparse
import json
from pathlib import Path
import re

if __package__:
    from .model_records import LOCAL, local, unit
else:
    from model_records import LOCAL, local, unit


def model_status(root, model, part):
    home = local(root, unit(model, part))
    profile = local(home, 'part.json')
    draft = local(root, LOCAL / model / part / 'draft.blend')
    if not profile.is_file() and not draft.is_file():
        raise ValueError('No part profile or local draft for this unit')
    data = json.loads(profile.read_text(encoding='utf8')) if profile.is_file() else {}
    result = dict(current=data.get('current'), design=data.get('design'))
    for key, path in [('draft', draft), ('project', local(home, 'model.blend'))]:
        if path.is_file():
            result[key] = path.relative_to(root).as_posix()
    return result


def cue_settings(root, cue):
    if not re.fullmatch('[a-z][a-z0-9_]*', cue):
        raise ValueError('Expected one cue ID')
    field = cue + r'(?:_db|_range)?\b'
    result = {}
    for name, pattern in [
        ('data/GameAudio.tres', rf'^(?:{field}\s*=|\[ext_resource .* id="{cue}"\])'),
        ('scripts/audio/game_audio.gd', rf'\bvar {field}'),
    ]:
        match = re.compile(pattern)
        with local(root, name).open(encoding='utf8') as stream:
            lines = [f'{i} {line.strip()}' for i, line in enumerate(stream, 1) if match.search(line)]
        if lines:
            result[name] = lines
    if not result:
        raise ValueError('Unknown game audio cue')
    return result


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='kind', required=True)
    model = commands.add_parser('model')
    model.add_argument('model')
    model.add_argument('part')
    commands.add_parser('audio').add_argument('cue')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    try:
        result = (model_status(root, args.model, args.part) if args.kind == 'model'
                  else cue_settings(root, args.cue))
    except (ValueError, OSError) as error:
        parser.error(str(error))
    print(json.dumps(result, ensure_ascii=False, separators=(',', ':')))
