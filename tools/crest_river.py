"""Prepare local review inputs from the supplied Crest Shallow Water 1.4.7 package."""
import argparse
import json
import re
import struct
import tarfile
from pathlib import Path

import numpy as np


def sources(path):
    records = {}
    with tarfile.open(path, "r:gz") as archive:
        for entry in archive:
            if not entry.isfile() or entry.size > 2_000_000 or "/" not in entry.name:
                continue
            key, part = entry.name.rsplit("/", 1)
            if part in ("asset", "pathname"):
                records.setdefault(key, {})[part] = archive.extractfile(entry).read()
    names = {k: r["pathname"].decode().splitlines()[0].split("/")[-1]
             for k, r in records.items() if "pathname" in r}
    return names, {r["pathname"].decode().splitlines()[0].split("/")[-1]: r["asset"]
            for r in records.values() if "pathname" in r and "asset" in r}


def transform(prefab, name, key="Position"):
    block = prefab.split("m_Name: " + name + "\n", 1)[1].split("Transform:", 1)[1]
    values = re.search(r"m_Local" + key + r": \{x: (.*?), y: (.*?), z: (.*?)\}", block)
    return tuple(map(float, values.groups()))


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("package", type=Path)
    names, assets = sources(cli.parse_args().package)
    scene = assets["River_Scene.prefab"].decode().replace("\r", "")
    terrain = assets["River_Terrain.asset"]
    # Unity 2022.3 TerrainData. Verify the count and serialized resolution/scale.
    base = struct.unpack_from(">Q", terrain, 32)[0]
    start = terrain.index(struct.pack("<I", 513**2), base) + 4
    side, _, dx, dy, dz = struct.unpack_from("<ii3f", terrain, 560688)
    if (side, dx, dy, dz) != (513, 100/512, 600, 100/512) or "_MaximumResolution: 768" not in scene:
        raise ValueError("Unexpected terrain layout or River preset")
    data = np.frombuffer(terrain, "<u2", side**2, start).reshape(side, side) * (dy / 32767)
    cx, _, cz = transform(scene, "River")
    tx, ty, tz = transform(scene, "Terrain")

    def grid(n):
        axis = ((np.arange(n) + 0.5) / n - 0.5) * 70
        return cx + axis[None, :], cz + axis[:, None]

    x, z = grid(1024)
    u, v = (x-tx)/dx, (z-tz)/dz
    a, b = np.clip(u.astype(int), 0, side-2), np.clip(v.astype(int), 0, side-2)
    def row(j):
        return data[j, a] * (1-(u-a)) + data[j, a+1] * (u-a)
    height = ty + row(b) * (1-(v-b)) + row(b+1) * (v-b)
    height[(v<0).repeat(1024, axis=1)] = -1
    x, z = grid(768)
    levels = np.zeros((768, 768))
    for name in ("Lower Lake", "Upper Lake"):
        px, py, pz = transform(scene, name)
        w, length, _ = transform(scene, name, "Scale")
        levels[(abs(x-px)<w/2) & (abs(z-pz)<length/2)] = py
    out = Path(__file__).resolve().parents[1] / ".godot"
    out.mkdir(exist_ok=True)
    height.astype("<f4").tofile(out / "river-bed.raw")
    levels.astype("<f4").tofile(out / "river-levels.raw")
    rocks = []
    for block in scene.split("\nPrefabInstance:")[1:]:
        guid = re.search(r"m_SourcePrefab: .*guid: (.*?),", block)[1]
        name = re.fullmatch(r"River_Rocks_(\d+).prefab", names.get(guid, ""))
        if not name:
            continue
        props = {key: float(value) for key, value in re.findall(
            r"propertyPath: m_Local((?:Scale|Position|Rotation)\.[xyzw])\n +value: (.*)", block)}
        rocks.append(dict(mesh="rock" + name[1] + "_low",
                          position=[props["Position.x"]-cx, props["Position.y"], props["Position.z"]-cz],
                          scale=[props.get("Scale."+k, 1.0) for k in "xyz"],
                          rotation=[props["Rotation."+k] for k in "xyzw"]))
    (out / "river-rocks.json").write_text(json.dumps(rocks))
    (out / "river-rocks.fbx").write_bytes(assets["rocks_low.fbx"])
    print("Rocks", len(rocks))
    print("River probe", height.shape, "level inputs", np.unique(levels))


if __name__ == "__main__":
    main()
