import sys
from PIL import Image, ImageDraw

REF = "ref/models/rock_slime/artwork/PureStoneSlime.png"
SHOTS = ["screenshots/rock_slime/facets_round_01/front.png",
         "screenshots/rock_slime/facets_round_01/oblique.png",
         "screenshots/rock_slime/facets_round_01/back.png"]
OUT = "screenshots/rock_slime/facets_round_01/compare.png"

CELL_W, CELL_H = 560, 470
LABEL_H = 34

# Reference: crop the hero slime out of the sheet.
ref = Image.open(REF).convert("RGB")
ref_crop = ref.crop((90, 60, 780, 660)).resize((CELL_W, CELL_H), Image.LANCZOS)

shots = [Image.open(p).convert("RGB").resize((CELL_W, CELL_H), Image.LANCZOS) for p in SHOTS]

cols = 2
rows = 2
sheet = Image.new("RGB", (CELL_W * cols, (CELL_H + LABEL_H) * rows), (24, 22, 24))
draw = ImageDraw.Draw(sheet)

cells = [(ref_crop, "REFERENCE"), (shots[0], "CURRENT front"),
         (shots[1], "CURRENT oblique"), (shots[2], "CURRENT back")]

for i, (img, label) in enumerate(cells):
    x = (i % cols) * CELL_W
    y = (i // cols) * (CELL_H + LABEL_H)
    sheet.paste(img, (x, y + LABEL_H))
    draw.text((x + 12, y + 10), label, fill=(232, 228, 220))

sheet.save(OUT)
print(OUT, sheet.size)
