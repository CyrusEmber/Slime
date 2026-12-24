from dataclasses import replace
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch
import zipfile

from production.music import shared, storage, water
from tools import music_production as music


class ProductionTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.cache = self.root / "cache"
        self.score = self.root / "score"
        self.score.write_bytes(b"part one")
        self.stage = shared.Stage("take", ("score",), ("out",), (
            "-c", "import pathlib,sys; p=pathlib.Path(sys.argv[1]); "
            "(p/'out').write_bytes((p/'score').read_bytes())", "{root}"), ("strings",))

    def render(self, library="v1", fresh=False):
        return shared.run_stage(self.stage, self.root, self.cache,
                                {"strings": library}, "test", fresh)

    def test_reuse_requires_intact_inputs_and_library(self):
        self.assertFalse(self.render())
        self.assertTrue(self.render())
        self.score.write_bytes(b"part two")
        self.assertFalse(self.render())
        self.assertFalse(self.render("v2"))
        self.assertTrue(self.render("v2"))
        self.assertFalse(self.render("v2", fresh=True))
        self.score.unlink()
        with self.assertRaises(FileNotFoundError):
            self.render("v2")

    def test_damaged_cache_and_digest_mismatch_are_rebuilt(self):
        self.render()
        path = self.cache / "take.zip"
        with zipfile.ZipFile(path) as bundle:
            manifest = json.loads(bundle.read("manifest.json"))
        with zipfile.ZipFile(path, "w") as bundle:
            bundle.writestr("manifest.json", json.dumps(manifest))
            bundle.writestr("out", b"tampered")
        self.assertFalse(self.render())
        self.assertEqual((self.root / "out").read_bytes(), b"part one")
        path.write_bytes(b"truncated")
        self.assertFalse(self.render())

    def test_failed_render_does_not_replace_cache(self):
        self.render()
        with patch("production.music.shared.subprocess.run", side_effect=RuntimeError):
            with self.assertRaises(RuntimeError):
                self.render(fresh=True)
        self.assertTrue(self.render())

    def test_sampler_and_pack_changes_invalidate_only_affected_takes(self):
        paths = {}
        for name in ("MuseScore", "MuseSampler", "Muse Strings", "Muse Woodwinds"):
            paths[name] = self.root / name
            paths[name].mkdir()
            (paths[name] / "data").write_bytes(b"v1")
        stages = {s.name: s for s in water.recipe()}

        def render(name):
            stage = replace(self.stage, name=name, libraries=stages[name].libraries)
            hashes = {k: shared.fingerprint(paths[k]) for k in stage.libraries}
            return shared.run_stage(stage, self.root, self.cache, hashes, "test")

        for name in ("a19-cello", "a27-crossing", "a27-breath"):
            self.assertFalse(render(name))
            self.assertTrue(render(name))
        (paths["Muse Strings"] / "data").write_bytes(b"v2")
        self.assertFalse(render("a19-cello"))
        self.assertFalse(render("a27-crossing"))
        self.assertTrue(render("a27-breath"))
        (paths["Muse Woodwinds"] / "data").write_bytes(b"v2")
        self.assertFalse(render("a27-breath"))
        self.assertTrue(render("a27-crossing"))
        (paths["MuseSampler"] / "data").write_bytes(b"v2")
        self.assertFalse(render("a27-crossing"))
        self.assertFalse(render("a27-breath"))
        self.assertNotIn("MuseSampler", stages["a28-finish"].libraries)

    def test_muse_sampler_uses_configured_instrument_root(self):
        sampler = self.root / "AppData/Local/MuseSampler"
        sampler.mkdir(parents=True)
        default = water.muse_libraries(self.root)
        self.assertEqual(default["Muse Strings"], self.root / "Muse Hub/Instruments/Muse Strings")
        custom = self.root / "custom instruments"
        config = sampler / ".config"
        config.write_text(str(custom) + "\n", encoding="utf-8-sig")
        paths = water.muse_libraries(self.root)
        self.assertEqual(paths["MuseSampler"], sampler / "lib/MuseSamplerCoreLib.dll")
        self.assertEqual(paths["Muse Woodwinds"], custom / "Muse Woodwinds")
        self.assertEqual(paths["Muse Strings"], custom / "Muse Strings")
        config.write_text("", encoding="utf8")
        with self.assertRaises(ValueError):
            water.muse_libraries(self.root)

    def test_restore_interrupted_copy_can_retry(self):
        dest = self.root / "published"
        dest.mkdir()
        (dest / "existing").write_bytes(b"original")
        (self.root / "existing").write_bytes(b"original")
        (self.root / "second").write_bytes(b"part two")
        names = ("existing", "score", "second")
        approved = {n: shared.digest(self.root / n) for n in names}
        copy = shutil.copyfileobj

        def interrupt(src, dst):
            if Path(src.name).name == "second":
                dst.write(src.read(1))
                raise OSError("disk full")
            copy(src, dst)

        with patch.object(shutil, "copyfileobj", side_effect=interrupt):
            with self.assertRaisesRegex(OSError, "disk full"):
                shared.restore(self.root, dest, names, approved)
        self.assertEqual(list(dest.iterdir()), [dest / "existing"])
        shared.restore(self.root, dest, names, approved)
        shared.verify(dest, approved)

    def test_restore_rejects_bad_staged_copy_before_publication(self):
        dest = self.root / "published"
        with patch.object(shutil, "copyfileobj", side_effect=lambda src, dst: dst.write(b"bad")):
            with self.assertRaises(ValueError):
                shared.restore(self.root, dest, ["score"], {"score": shared.digest(self.score)})
        self.assertFalse((dest / "score").exists())

    def test_restore_never_replaces_concurrent_recording(self):
        dest = self.root / "published"
        copy = shutil.copyfileobj

        def concurrent_write(src, dst):
            copy(src, dst)
            (dest / "score").write_bytes(b"other take")

        with patch.object(shutil, "copyfileobj", side_effect=concurrent_write):
            with self.assertRaises(FileExistsError):
                shared.restore(self.root, dest, ["score"], {"score": shared.digest(self.score)})
        self.assertEqual((dest / "score").read_bytes(), b"other take")

    def test_conflict_and_wrong_master_block_entire_restore(self):
        dest = self.root / "published"
        dest.mkdir()
        self.render()
        valid = {"out": shared.digest(self.root / "out")}
        for approved in ({"out": "wrong"}, valid):
            if approved == valid:
                (dest / "out").write_bytes(b"original")
            with self.assertRaises(ValueError):
                shared.restore(self.root, dest, ["score", "out"], approved)
            self.assertFalse((dest / "score").exists())
        self.assertEqual((dest / "out").read_bytes(), b"original")

    def test_water_graph_and_missing_base(self):
        stages = water.recipe()
        selected = music.select_stages(stages, ["a28-finish"])
        self.assertEqual(stages, selected)
        self.assertEqual([s.name for s in stages if water.BASE in s.outputs], ["a27-mix"])
        self.assertIn(water.BASE, stages[-1].inputs)
        self.assertEqual([s.name for s in stages if water.FINISH in s.inputs], ["a28-finish"])
        self.assertEqual(len(music.select_stages(stages, ["a27-crossing"])), 1)
        self.assertIn("water-ocarina-02/A.mid", music.dependencies(stages))
        available = set(music.dependencies(stages))
        for stage in stages:
            self.assertTrue(available.issuperset(stage.inputs))
            self.assertTrue(available.isdisjoint(stage.outputs))
            available.update(stage.outputs)
        self.assertTrue(available.issuperset(water.RESTORE))
        with self.assertRaises(ValueError):
            music.select_stages(stages, ["typo"])

    def test_standalone_mix_declares_scores_read_by_sessions(self):
        mix = next(s for s in water.recipe() if s.name == "a27-mix")
        for score in ("07/A07", "16/bass", "16/strings"):
            self.assertIn(f"water-ocarina-{score}.musicxml", mix.inputs)

    def test_cache_scope(self):
        self.cache.mkdir()
        for name in ("take.zip", "other.zip", "master.wav"):
            (self.cache / name).touch()
        with patch.object(music, "CACHE", self.cache):
            self.assertEqual(list(music.cache_entries([self.stage])), [self.cache / "take.zip"])

    def test_review_is_separate_and_repeatable(self):
        reviews = self.root / "reviews"
        for name in water.RESTORE:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(name.encode())
        with patch.object(music, "REVIEWS", reviews):
            music.save_review(self.root)
            music.save_review(self.root)
        review, = reviews.iterdir()
        info = json.loads((review / "review.json").read_text())
        self.assertEqual(info["status"], "unapproved")
        shared.verify(review, info["sha256"])
        with self.assertRaises(ValueError):
            shared.verify(review, water.APPROVED)

    def test_same_wav_different_mp3_or_take_preserves_legacy_review(self):
        reviews = self.root / "reviews"
        for name in water.RESTORE:
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(name.encode())
        hashes = {name: shared.digest(self.root / name) for name in water.RESTORE}
        legacy = reviews / ("water-" + hashes["water-ocarina-28/A28.wav"][:12])
        shared.restore(self.root, legacy, water.RESTORE, hashes)
        (legacy / "review.json").write_text(json.dumps({"status": "unapproved", "sha256": hashes}))
        with patch.object(music, "REVIEWS", reviews):
            music.save_review(self.root)
            self.assertEqual(list(reviews.iterdir()), [legacy])
            for name in ("water-ocarina-28/A28.mp3", "water-ocarina-27/swell.wav"):
                (self.root / name).write_bytes(b"new version")
                music.save_review(self.root)
                music.save_review(self.root)
        self.assertEqual(len(list(reviews.iterdir())), 3)
        shared.verify(legacy, hashes)
        for review in reviews.iterdir():
            shared.verify(review, json.loads((review / "review.json").read_text())["sha256"])

    def test_compaction_scope(self):
        for name in ("fire-13-melody", "fire-18", "water-ocarina-27", "water-ocarina-28",
                     "water-ocarina-29", "fire-new", "unrelated"):
            directory = self.root / name
            directory.mkdir()
            (directory / "take.wav").touch()
            (directory / "master.mp3").touch()
        self.assertEqual(list(storage.history(self.root)), [self.root / "fire-13-melody/take.wav"])

    def test_album_uses_existing_recipe(self):
        inputs = list(music.fire_inputs())
        self.assertIn(Path("fire-15/violin.wav"), inputs)
        self.assertIn(Path("fire-13-melody/03-spring.musicxml"), inputs)
        self.assertNotIn(Path("fire-13-melody/03-spring.wav"), inputs)


if __name__ == "__main__":
    unittest.main()
