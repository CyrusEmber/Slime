import hashlib
import unittest
import subprocess
import tempfile
from pathlib import Path
from tools.check_resources import ALBUM_TRACKS, forbidden
from tools.install_resource_guard import install


class ResourceGuardTest(unittest.TestCase):
    def test_performance_hook_blocks_failed_check_even_with_no_verify(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)

            def git(*args):
                return subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                       "-c", "commit.gpgsign=false", *args], cwd=root, capture_output=True)

            git("init", "-q").check_returncode()
            install(root)
            (root / "tools").mkdir()
            runner = root / "tools/performance.py"
            runner.write_text('import sys\nprint(sys.argv[1:])\nsys.exit(1)\n')
            git("add", "tools/performance.py").check_returncode()
            failed = git("commit", "--no-verify", "-qm", "blocked")
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn(b"['auto', '--commit-check']", failed.stdout + failed.stderr)
            self.assertNotEqual(git("rev-parse", "--verify", "HEAD").returncode, 0)
            runner.write_text("import sys\nsys.exit(0)\n")
            git("add", "tools/performance.py").check_returncode()
            git("commit", "-qm", "passed").check_returncode()

    def test_main_merge_and_version_push_require_full_suite(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)

            def git(*args):
                return subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid",
                                       "-c", "commit.gpgsign=false", *args], cwd=root, capture_output=True)

            git("init", "-q", "-b", "main").check_returncode()
            # Preserve the LFS input stream on reinstallation without contacting a server.
            push = root / ".git/hooks/pre-push"
            push.write_text('#!/bin/sh\ncat > .git/pushed-refs\nexit 0\ngit lfs pre-push "$@"\n')
            install(root)
            install(root)
            (root / "tools").mkdir()
            (root / "tools/performance.py").write_text(
                'import sys, subprocess\nsubprocess.check_call(["git", "write-tree"])\n'
                'print(sys.argv[1:])\nsys.exit(int(sys.argv[1] == "all"))\n')
            git("add", ".").check_returncode()
            git("commit", "-qm", "base").check_returncode()
            git("switch", "-qc", "feature").check_returncode()
            git("commit", "--allow-empty", "-qm", "feature").check_returncode()
            git("switch", "-q", "main").check_returncode()
            failed = git("merge", "--no-edit", "feature")
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn(b"['all', '--commit-check']", failed.stdout + failed.stderr)
            git("merge", "--abort").check_returncode()
            git("init", "-q", "--bare", "remote.git").check_returncode()
            git("push", "remote.git", "main").check_returncode()
            refs = (root / ".git/pushed-refs").read_text()
            self.assertTrue(refs.startswith("refs/heads/main "))
            self.assertTrue(refs.endswith(" 0000000000000000000000000000000000000000\n"))
            git("tag", "v1.0").check_returncode()
            failed = git("push", "remote.git", "v1.0")
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn(b"['all', '--commit-check']", failed.stdout + failed.stderr)
            self.assertEqual((root / ".git/pushed-refs").read_text(), refs)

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
