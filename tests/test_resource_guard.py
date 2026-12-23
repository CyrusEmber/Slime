import hashlib
import unittest
import subprocess
import tempfile
from pathlib import Path
from tools.check_resources import ALBUM_TRACKS, forbidden
from tools.install_resource_guard import install


class ResourceGuardTest(unittest.TestCase):
    def test_album_masters(self):
        root = Path(__file__).resolve().parents[1]
        self.assertIn('output/bgm/dawdreamer/fire-16/fire-16.mp3', ALBUM_TRACKS)
        self.assertIn('output/bgm/dawdreamer/fire-18/fire-18.mp3', ALBUM_TRACKS)
        for path, expected in ALBUM_TRACKS.items():
            with self.subTest(path=path):
                self.assertEqual(hashlib.sha256((root/path).read_bytes()).hexdigest(), expected)

    def test_tracking_rules(self):
        for name in ['build/test.pck','screenshots/a.png','tools/x.pyc','x.blend1',
                     'production/models/a/history/v2/version.json','production/models/a/model.glb',
                     'ref/models/a/registration/b/parts/c/front/registration.png']:
            self.assertTrue(forbidden(name),name)
        for name in ['ref/models/a/artwork/a.png','production/models/a/model.blend',
                     'production/runtime/hero1/assembly.glb','data/crest510/settings.json']:
            self.assertFalse(forbidden(name),name)

    def test_real_commit_hook(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)

            def git(*args, reject=None):
                result = subprocess.run(['git','-c','user.name=Test','-c','user.email=test@example.invalid',
                                         '-c','commit.gpgsign=false',*args],cwd=root,
                                        stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
                if reject:
                    self.assertNotEqual(result.returncode,0)
                    self.assertIn(reject.encode(),result.stdout)
                else:
                    self.assertEqual(result.returncode,0,result.stdout)
                return result.stdout

            git('init','-q')
            install(root)
            install(root)
            (root/'.gitignore').write_text('history/\n')
            git('add','.gitignore')
            git('commit','-qm','baseline')
            before = git('rev-parse','HEAD')
            name = 'production/models/hero1/parts/solar_wheel/history/v1/Front.png'
            image = root/name
            image.parent.mkdir(parents=True)
            image.write_bytes(b'fixture')
            git('add','-f',name)
            git('commit','-qm','reject',reject=name)
            git('commit','--no-verify','-qm','reject',reject=name)
            self.assertEqual(git('rev-parse','HEAD'),before)
            self.assertEqual(image.read_bytes(),b'fixture')
            git('restore','--staged',name)
            # Real dependencies exist in the worktree but are absent from the index.
            files = ['tools/check_resources.py','scripts/example.gd','scripts/helper.gd',
                     'assets/shaders/test.gdshader','production/models/sample/assembly/part.json']
            for path in files:
                (root/path).parent.mkdir(parents=True,exist_ok=True)
                (root/path).touch()
            (root/files[1]).write_text('preload("res://scripts/helper.gd")\npreload("res://assets/shaders/test.gdshader")')
            (root/files[-1]).write_text('{"current":"v1"}')
            album = 'output/bgm/dawdreamer/fire-18/fire-18.mp3'
            master = root / album
            master.parent.mkdir(parents=True)
            master.write_bytes(b'unapproved')
            git('add',files[0],files[1],files[-1],album)
            git('commit','-qm','replaced master',reject='Album master digest mismatch')
            master.write_bytes((Path(__file__).resolve().parents[1] / album).read_bytes())
            demo = master.with_name('opening-ABC.mp3')
            demo.write_bytes(master.read_bytes())
            git('add',album,demo.relative_to(root).as_posix())
            output = git('commit','--no-verify','-qm','dependencies',reject=files[2])
            self.assertIn(b'Unexpected tracked artifact '+demo.relative_to(root).as_posix().encode(),output)
            self.assertNotIn(b'Unexpected tracked artifact '+album.encode(),output)
            self.assertIn(files[3].encode(),output)
            self.assertIn(b'production/models/sample/assembly/model.blend',output)
