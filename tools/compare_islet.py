"""Build a labeled PNG from two Godot islet captures with matching camera settings."""

import argparse
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageOps


def font(size):
    for name in ("segoeui.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def camera_settings(shot):
    return {key: value for key, value in shot.items() if key != "weather"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--shots", nargs="+", help="Named views to compare, in display order")
    parser.add_argument("--diff", action="store_true", help="Append the absolute pixel difference between revisions, amplified 4x")
    parser.add_argument("--reference", type=Path, help="Add the original reference alongside the revision pair")
    args = parser.parse_args()
    folders = [args.before, args.after]
    manifests = [json.loads((folder / "shots.json").read_text(encoding="utf-8")) for folder in folders]
    shots = args.shots or list(manifests[0])
    if not args.shots and manifests[0].keys() != manifests[1].keys():
        parser.error("Select matching views with --shots or supply identical shot sets.")
    if not shots or any(name not in m for m in manifests for name in shots):
        parser.error("A requested view is missing from one or both captures.")
    if any(camera_settings(manifests[0][name]) != camera_settings(manifests[1][name]) for name in shots):
        parser.error("The selected views must use the same camera settings.")
    tile_width, tile_height = 640, 360
    margin, gap = 24, 16
    row_height = tile_height + 44
    columns = 2 + int(args.diff) + int(bool(args.reference))
    width = margin * 2 + tile_width * columns + gap * (columns - 1)
    sheet = Image.new("RGB", (width, 89 + row_height * len(shots) + margin), "#f6f5ef")
    draw = ImageDraw.Draw(sheet)
    draw.text((margin, 12), "Islet composition", fill="#242a2a", font=font(32))
    for column, folder in enumerate(folders):
        x = margin + column * (tile_width + gap)
        draw.text((x, 61), folder.name.replace("_", " ").capitalize(), fill="#475656", font=font(21))
        for row, shot in enumerate(shots):
            y = 89 + row * row_height
            draw.text((x, y + 7), shot.replace("_", " ").capitalize(), fill="#242a2a", font=font(18))
            with Image.open(folder / f"{shot}.png") as image:
                if image.size != tuple(manifests[0][shot]["resolution"]):
                    parser.error(f"Unexpected capture size for {folder / shot}")
                sheet.paste(image.resize((tile_width, tile_height), Image.Resampling.LANCZOS), (x, y + 39))
    if args.diff:
        x = margin + 2 * (tile_width + gap)
        draw.text((x, 61), "Absolute difference (4x)", fill="#475656", font=font(21))
        for row, shot in enumerate(shots):
            with Image.open(args.before / f"{shot}.png") as a, Image.open(args.after / f"{shot}.png") as b:
                diff = ImageChops.difference(a.convert("RGB"), b.convert("RGB")).point(lambda p: min(255, p * 4))
                sheet.paste(diff.resize((tile_width, tile_height), Image.Resampling.LANCZOS),
                            (x, 128 + row * row_height))
    if args.reference:
        x = margin + (columns - 1) * (tile_width + gap)
        draw.text((x, 61), "Art reference", fill="#475656", font=font(21))
        with Image.open(args.reference) as reference:
            tile = ImageOps.contain(reference, (tile_width, tile_height), Image.Resampling.LANCZOS)
            sheet.paste(tile, (x + (tile_width - tile.width) // 2, 128 + (tile_height - tile.height) // 2))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(args.output)


if __name__ == "__main__":
    main()
