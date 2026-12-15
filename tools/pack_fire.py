"""Pack the 96-cell Mantaflow bake into a looping 48-frame scalar volume."""
from pathlib import Path
import struct
import zlib

import numpy as np


def write_grid(path, samples):
    # 8-bit grayscale, no color transform. Time runs across, depth down.
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    height, width = samples.shape
    header = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    scanlines = np.pad(samples, ((0, 0), (1, 0))).tobytes()
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
                     + chunk(b"IDAT", zlib.compress(scanlines, 9)) + chunk(b"IEND", b""))


def pack(folder, output):
    def read(frame):
        data = np.load(folder / f"flame_{frame:03}.npy", allow_pickle=False)
        if data.shape != (96, 58, 77) or data.dtype != np.uint8:
            raise ValueError("Expected a 96-cell Blender gas domain")
        # Crop the empty margins, keeping the emitter centred in the volume.
        return data[5:93, 13:45, 6:70].transpose(1, 0, 2).astype(np.float32)

    tiles = []
    for index in range(48):
        grid = read(33 + index)
        # Crossfade into the pre-roll, then frame 32 naturally advances into 33.
        if index >= 40:
            weight = (index - 39) / 8
            grid += (read(index - 15) - grid) * (weight * weight * (3 - 2 * weight))
        grid *= np.clip(np.minimum(np.arange(32), np.arange(31, -1, -1)) / 3, 0, 1)[:, None, None]
        grid[:, -8:] *= np.linspace(1, 0, 8)[None, :, None]
        tiles.append(grid.round().astype(np.uint8))
    data = np.concatenate(tiles, axis=2).reshape(32 * 88, 48 * 64)
    write_grid(output, data)
    print("Fire atlas", data.shape, "peak", int(data.max()), "bytes", output.stat().st_size)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    pack(root / "screenshots/fire_bake/mantle_a", root / "assets/textures/slime_fire.png")
