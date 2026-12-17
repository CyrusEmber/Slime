"""Isolated Hero1 builder checks. Execute with system Python and a Blender executable."""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILDERS = ('knee_parts', 'knee_wing', 'greave', 'boot', 'boot_crest', 'boot_v2',
            'cuisse', 'fauld', 'cuirass', 'shoulders')


def check(blender, builders):
    with tempfile.TemporaryDirectory(dir=ROOT / 'assets/models/production') as temp:
        root = Path(temp)
        files = ['assets/models/source/Hero1-Armor.blend', 'assets/models/production/hero1/model.json',
                 'assets/models/production/.gdignore', 'ref/art-direction/传奇/Ashen Pilgrim/Boot-Concept.png',
                 'tools/model_records.py', 'tools/hero1_source.py', *[f'tools/hero1_{b}.py' for b in builders]]
        files.extend(p.relative_to(ROOT) for p in (ROOT/'assets/models/Ledenary/Hero1').glob('*.glb'))
        for path in files:
            (root / path).parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(ROOT / path, root / path)
        for builder in builders:
            command = [blender, '--background', '--factory-startup', '--disable-autoexec', '--python-exit-code', '1']
            command.extend(['-P', str(root / f'tools/hero1_{builder}.py')])
            if builder == 'boot_v2':
                command.extend(['--', '--refined'])
            print('Checking', builder, flush=True)
            result = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if result.returncode:
                print(result.stdout[-2800:].decode(errors='replace'))
                raise SystemExit(result.returncode)
            print(result.stdout[-480:].decode(errors='replace'), flush=True)
        from PIL import Image
        work = root / 'assets/models/production/hero1/work'
        for path in work.rglob('*.png'):
            if path.name.startswith(('Study-', 'GLB-')):
                with Image.open(path) as image:
                    assert image.getbbox(), path
        for builder in builders:
            folder = {'knee_wing': 'knee_lower', 'boot_v2': 'boot_v5', 'cuisse': 'cuisse_v2',
                      'cuirass': 'cuirass_v3', 'shoulders': 'shoulders_v11'}.get(builder, builder)
            directory = work / ('hero1_' + folder)
            assert (directory / 'Study-Front.png').is_file(), directory
            if builder in ('boot', 'greave', 'cuisse'):
                assert (directory / 'GLB-Front.png').is_file(), directory
            if builder != 'boot_crest':
                assert len(list(directory.glob('*.blend'))) == 1, directory


if __name__ == '__main__':
    check(sys.argv[1], sys.argv[2:] or BUILDERS)
