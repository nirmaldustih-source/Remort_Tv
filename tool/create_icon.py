from pathlib import Path
from PIL import Image, ImageDraw

out = Path("assets/remort_tv_icon.png")
out.parent.mkdir(parents=True, exist_ok=True)
im = Image.new("RGBA", (512, 512), (5, 5, 5, 255))
d = ImageDraw.Draw(im)
d.rounded_rectangle((28, 28, 484, 484), radius=96, fill=(8, 8, 8), outline=(255, 212, 41), width=12)
d.line((196, 116, 232, 153), fill=(255, 255, 255), width=14)
d.line((316, 116, 280, 153), fill=(255, 255, 255), width=14)
d.ellipse((184, 101, 208, 125), fill=(255, 255, 255))
d.ellipse((304, 101, 328, 125), fill=(255, 255, 255))
d.rounded_rectangle((90, 150, 422, 386), radius=42, fill=(244, 244, 244))
d.rounded_rectangle((113, 174, 399, 360), radius=28, fill=(12, 12, 12))
d.polygon([(222, 211), (222, 322), (316, 266)], fill=(255, 212, 41))
d.line((165, 394, 145, 422), fill=(245, 245, 245), width=16)
d.line((346, 394, 366, 422), fill=(245, 245, 245), width=16)
im.save(out, format="PNG", optimize=True)
print(f"Created {out}")
