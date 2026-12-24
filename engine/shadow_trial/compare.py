"""Validate the trial's evidence, print statistics and assemble 1:1 crops."""
import csv
from pathlib import Path
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from review_media import galleries


def residual(array):
    height, width = array.shape[-2:]
    smooth = sum(array[..., j:height-4+j, i:width-4+i] for j in range(5) for i in range(5)) / 25
    return array[..., 2:-2, 2:-2] - smooth


def check_motion(folder, ffmpeg):
    def decode(name, *options):
        return subprocess.check_output([ffmpeg, "-loglevel", "error", *options, "-i", str(folder / name),
                                        "-pix_fmt", "gray", "-f", "rawvideo", "-"])

    for clip in ("orbit.mp4", "sun.mp4"):
        frames = np.frombuffer(decode(clip), np.uint8).reshape(90, 420, 1680)
        for second in ("0.35", "1.1"):
            seek = subprocess.check_output([ffmpeg, "-loglevel", "error", "-ss", second, "-i",
                                            str(folder / clip), "-frames:v", "1",
                                            "-pix_fmt", "gray", "-f", "rawvideo", "-"])
            if frames[round(float(second)*60)].tobytes() != seek:
                raise ValueError(f"Seeking failed for {clip}")
        if clip == "sun.mp4" and (folder / "edge.bin").exists():
            rgb = subprocess.check_output([ffmpeg, "-loglevel", "error", "-i", str(folder/clip),
                                           "-vf", "select='eq(n,0)+eq(n,12)+eq(n,24)+eq(n,36)'",
                                           "-fps_mode", "passthrough", "-pix_fmt", "rgb24", "-f", "rawvideo", "-"])
            views = np.frombuffer(rgb, np.uint8).reshape(4,420,4,420,3)
            strip = views[:,100:244,:,90:330,:].reshape(576,960,3)
            Image.fromarray(strip).save(folder/"transition.png")
        for i in range(4):
            signal = frames[:, 60:240, 420*i+90:420*i+330].astype(np.float32)
            high = residual(signal)
            print(clip, i+1, "detail", round(float(high.std()), 2),
                  "frame-to-frame detail change", round(float(np.diff(high, axis=0).std()), 2))
            if clip == "sun.mp4" and (folder / "edge.bin").exists():
                window = frames[21:45, 160:190, 420*i+196:420*i+231]
                print("Sun sweep glint peak, frames 21 to 44", np.median(window.max(axis=(1,2))))


def world_check(folder):
    # Use the very same highlight location for both estimators and all modes.
    paths = [folder / f"v{i}/gel.png" for i in range(1, 5)]
    paths.extend([folder / "reference128.png", folder / "world128.png"])
    regions = []
    for path in paths:
        with Image.open(path) as image:
            regions.append(np.asarray(image.convert("L"), float)[210:390, 520:760])
    y, x = np.unravel_index(regions[4][6:-6, 6:-6].argmax(), (168, 228))
    print("Highlight window center", x+526, y+216)
    for i, a in enumerate(regions):
        print(("stock", "world", "normalized", "full", "stock128", "world128")[i],
              "luma", round(a.mean(), 2), "glint", round(a[y:y+12, x:x+12].mean(), 2),
              "difference from dense world", round(abs(a-regions[5]).mean(), 2))
    print("Normalized vs full angle", round(abs(regions[2]-regions[3]).mean(), 4))
    pair = Image.new("RGB", (1024, 720))
    for i, path in enumerate(paths[:2]):
        with Image.open(path) as image:
            pair.paste(image.crop((384, 98, 896, 580)), (512*i, 0))
        with Image.open(path.parent / "bridge.png") as bridge:
            pair.paste(bridge.crop((530, 125, 1042, 363)), (512*i, 482))
    pair.save(folder / "pair.png")


def check_edges(folder):
    raw = np.fromfile(folder / "edge.bin", dtype="<f4")
    print("Pose / hour", raw[:4])
    samples = raw[4:].reshape(4, 192, 192, 4)
    if not np.isfinite(samples).all() or not np.allclose(samples[..., :3], samples[0, ..., :3], atol=0.0001):
        raise ValueError("Invalid or mismatched receivers")
    reference = np.fromfile(folder / "sun64.bin", dtype=np.uint8).reshape(192,192) / 64.0
    partial = (reference > 0) & (reference < 1)
    if not partial.any() or reference.max() > 1 or samples[..., 3].min() < 0 or samples[..., 3].max() > 1:
        raise ValueError("Invalid visibility or no partial disk")
    print("Partial pixels", partial.sum(), "reference mean", round(reference.mean(), 4))
    masks = []
    for i, values in enumerate(samples[..., 3]):
        with Image.open(folder / f"v{i+1}/occluded.png") as img:
            glint = np.asarray(img.convert("L"), float)[327:339, 652:664]
        err = values - reference
        print(i+1, "abs err partial", round(abs(err[partial]).mean(), 5),
              "abs err all", round(abs(err).mean(), 5), "residual std",
              round(residual(err)[partial[2:-2, 2:-2]].std(), 5),
              "visibility", round(values.mean(), 5), "glint", round(glint.mean(), 3))
        masks.append(values)
    if abs(raw[3]-16.55) < 0.001:
        # Median number of intermediate-visibility pixels along a side
        # of the beam. Restrict the scanlines to the near-vertical edges.
        for a in [*masks, reference]:
            band = (a[18:132] > 0.1) & (a[18:132] < 0.9)
            print("Transition pixels L/R", np.median(band[:,:96].sum(1)), np.median(band[:,96:].sum(1)))
    masks.append(reference)
    grey = Image.fromarray(np.rint(np.hstack(masks)*255).astype("uint8"))
    grey.resize((1920,384),Image.Resampling.NEAREST).save(folder / "visibility.png")


def main(folder):
    groups = galleries(ROOT, lambda p: [str(p)] if p.is_file() else None,
                       lambda p, r: p.resolve().is_relative_to(r),
                       group_id="review-自定义对比", subject_id=folder.name)
    versions = groups[0]["parts"][0]["versions"]
    edges = (folder / "edge.bin").exists()
    if len(versions) != 4 or any(not v["video"] or len(v["views"]) != (4 if edges else 3) for v in versions):
        raise RuntimeError("Missing images or motion in the comparison gallery")
    crops = Image.new("RGB", (1440, 935))
    reference = folder / "reference128.png"
    if reference.exists():
        ref = np.asarray(Image.open(reference).convert("L"), float)[210:390, 520:760]
        print("128 tap reference mean", round(ref.mean(), 2), "detail", round(residual(ref).std(), 3))
    for col in range(4):
        mode = folder / f"v{col+1}"
        with (mode / "gpu.csv").open() as file:
            rows = list(csv.DictReader(file))
        if len(rows) != 240:
            raise RuntimeError("Unexpected benchmark length")
        timings = []
        for scene in ("still", "orbit"):
            samples = np.array([float(r["gpu_ms"]) for r in rows if r["scene"] == scene])
            if len(samples) != 120 or not np.all(np.isfinite(samples) & (samples > 0)):
                raise RuntimeError("Invalid GPU timestamps")
            timings.append(round(float(np.median(samples)), 3))
        for view, x, y, top, h in (("gel", 460, 148, 0, 380),
                                   ("bridge", 620, 122, 380, 245),
                                   ("dusk", 555, 160, 625, 190)):
            image = Image.open(mode / f"{view}.png")
            if image.size != (1280, 720):
                raise RuntimeError("Resolution changed")
            crops.paste(image.crop((x, y, x+360, y+h)), (360*col, top))
            if view == "gel":
                a = np.asarray(image.convert("L"), float)[210:390, 520:760]
                print(mode.name, "median GPU ms (still/orbit)", timings,
                      "gel mean", round(a.mean(), 2), "5x5 residual", round(residual(a).std(), 3))
                crops.paste(image.crop((50, 340, 410, 460)), (360*col, 815))
                if reference.exists():
                    print("Mean absolute error vs reference", round(abs(a - ref).mean(), 2))
    crops.save(folder / "compare.png")
    if (folder / "world128.png").exists():
        world_check(folder)
    if edges:
        check_edges(folder)


if __name__ == "__main__":
    directory = Path(sys.argv[1]).resolve()
    main(directory)
    if len(sys.argv) > 2:
        check_motion(directory, sys.argv[2])
