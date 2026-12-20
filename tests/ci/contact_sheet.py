"""Builds one contact sheet per screenshot folder (ci-shots/<shape>/sheet.jpg) for a quick visual review.
Usage: python3 tests/ci/contact_sheet.py ci-shots"""
import base64
import os
import sys

from PIL import Image

root = sys.argv[1]
to_log = os.environ.get("SHEETS_TO_LOG") == "1"
for folder in sorted(os.listdir(root)):
    d = os.path.join(root, folder)
    if not os.path.isdir(d):
        continue
    files = sorted(f for f in os.listdir(d) if f.endswith(".png"))
    if not files:
        continue
    thumbs = []
    for f in files:
        im = Image.open(os.path.join(d, f)).convert("RGB")
        im.thumbnail((400 if to_log else 240, 860 if to_log else 420))
        thumbs.append((f, im))
    cols = 4 if to_log else 6
    tw = max(t.width for _, t in thumbs)
    th = max(t.height for _, t in thumbs)
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * th), (20, 20, 24))
    for i, (_, t) in enumerate(thumbs):
        sheet.paste(t, ((i % cols) * tw, (i // cols) * th))
    out = os.path.join(d, "sheet.jpg")
    sheet.save(out, quality=72)
    print(f"{out}: {len(files)} shots: " + ", ".join(f for f, _ in thumbs))
    if to_log:
        print(f"::group::sheet {folder} base64")
        print("SHEET_B64_BEGIN " + folder)
        print(base64.b64encode(open(out, "rb").read()).decode())
        print("SHEET_B64_END " + folder)
        print("::endgroup::")
