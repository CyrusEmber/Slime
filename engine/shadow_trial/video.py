"""Encode identical camera sweeps and compose synchronous close-ups."""
from pathlib import Path
import subprocess
import sys

import imageio_ffmpeg as ff


def encode(inputs, destination):
    subprocess.run([ff.get_ffmpeg_exe(), "-loglevel", "error", *inputs, "-c:v", "libx264",
                    "-crf", "10", "-pix_fmt", "yuv420p", "-g", "15", "-movflags", "+faststart",
                    str(destination)], check=True)
    if ff.count_frames_and_secs(str(destination)) != (90, 1.5):
        raise ValueError(f"Bad frame count or duration for {destination}")


def render(folder, scratch, rays=False):
    count = 3 if rays else 4
    filters = [f"[{i}:v]crop=420:420:430:150[c{i}]" for i in range(count)]
    filters.append("".join(f"[c{i}]" for i in range(count)) + f"hstack=inputs={count}")
    for suffix, result in (("", "orbit.mp4"), ("-sun", "sun.mp4")):
        if rays and suffix:
            continue
        inputs = []
        for index in range(1, count+1):
            raw = scratch / f"v{index}{suffix}.rgb"
            source = ["-f", "rawvideo", "-pixel_format", "rgb24", "-video_size",
                      "1280x720", "-framerate", "60", "-i", str(raw)]
            if not suffix:
                encode(source, folder / f"v{index}" / "motion.mp4")
            inputs.extend(source)
        encode(inputs + ["-filter_complex", ";".join(filters)], folder / result)


if __name__ == "__main__":
    render(Path(sys.argv[1]), Path(sys.argv[2]), "--rays" in sys.argv)
