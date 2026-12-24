"""Validate the matched views, then bound the full disk without sampling."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from compare import ROOT, galleries


def cone_bound(points, axis, boxes, slope):
    # Each box is the intersection of six half spaces. At distance t along
    # the solar axis the cone has radius t*slope in the perpendicular plane.
    # Its maximum projection on a plane normal n is t*slope*|n_perp|.
    # Intersect the six linear inequalities for t to find a section of
    # the entire cone contained in a single solid. Use a 0.1 mm inset.
    normals = boxes[:, :, :3]
    q = np.einsum("pi,bji->pbj", points, normals) + boxes[:, :, 3]
    d = normals @ axis
    norm = np.linalg.norm(normals, axis=-1)
    pad = slope * np.sqrt(np.maximum(0.0, norm**2 - d**2))
    k = np.concatenate((d+pad, -d+pad), axis=-1)
    b = np.concatenate((0.5-q-0.0001*norm, 0.5+q-0.0001*norm), axis=-1)
    ratio = np.divide(b, k, out=np.zeros_like(b), where=k != 0)
    low = np.maximum(0.0001, np.where(k < 0, ratio, -np.inf).max(axis=-1))
    high = np.where(k > 0, ratio, np.inf).min(axis=-1)
    valid = (low <= high) & np.all((k != 0) | (b >= 0), axis=-1)
    distances = np.where(valid, low, np.inf)
    return distances.min(axis=1), distances.argmin(axis=1)


def analyze(folder):
    groups = galleries(ROOT, lambda p: [str(p)] if p.is_file() else None,
                       lambda p, r: p.resolve().is_relative_to(r),
                       group_id="review-自定义对比", subject_id=folder.name)
    versions = groups[0]["parts"][0]["versions"]
    if len(versions) != 3 or any(not v["video"] or len(v["views"]) != 1 for v in versions):
        raise RuntimeError("Comparison gallery incomplete")
    data = np.fromfile(folder / "probe.bin", dtype="<f4").astype(float).reshape(-1,4)
    center, slope = data[0,:3], data[0,3]
    axis, blur = data[1,:3], data[1,3]
    axis = axis / np.linalg.norm(axis)
    if not np.allclose(center, [-48.00273, 5.731289, -12.74002], atol=0.001, rtol=0):
        raise ValueError("Wrong pose")
    if not np.isclose(slope, np.tan(np.radians(0.25))) or blur != 2:
        raise ValueError("Unexpected angular diameter or blur")
    boxes = data[434:].reshape(-1,3,4)
    records = data[2:434].reshape(3,144,4)
    points = records[2,:,:3]
    if not np.isfinite(data).all() or (points[:,0] < 0.3).any() or not np.allclose(records[:,:,:3], points, atol=0.0001):
        raise ValueError("Unmatched or missing receiver positions")
    print("Box count",len(boxes),"center",center,"axis",axis)
    print("Receiver bounds",points.min(0),points.max(0))
    crops = Image.new("RGB",(3*456,456))
    for i, mode in enumerate(("PCSS","B","Ray")):
        with Image.open(folder / f"v{i+1}/gel.png") as image:
            if image.size != (1280,720):
                raise ValueError("Resolution changed")
            crops.paste(image.crop((412,126,868,582)),(456*i,0))
            y = np.asarray(image.convert("L"), float)
            vis = records[i,:,3]
            print(mode,"glint luma",round(y[327:339,652:664].mean(),3),
                  "visibility mean/min/max",round(vis.mean(),6),vis.min(),vis.max())
    crops.save(folder / "compare.png")
    for factor in (0, 1, blur):
        distances, ids = cone_bound(points,axis,boxes,slope*factor)
        hit = np.isfinite(distances)
        print("Cone factor",factor,"fully covered",int(hit.sum()),"of 144",
              "distance range",distances.min(),distances.max(),"box ids",np.unique(ids[hit]))
        if factor == 1 and (records[2,hit,3] != 0).any():
            raise ValueError("GPU ray visibility contradicts full disk bound")


if __name__ == "__main__":
    analyze(Path(sys.argv[1]).resolve())
