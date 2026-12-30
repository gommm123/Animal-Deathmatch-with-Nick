"""Puts pictures side by side: python Tools/sheet.py out.png columns width crop(l,t,r,b as shares) pictures..."""
import sys
from PIL import Image
out, cols, w, crop = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), [float(v) for v in sys.argv[4].split(",")]
ims = []
for n in sys.argv[5:]:
    im = Image.open(n).convert("RGB"); W, H = im.size
    im = im.crop((int(crop[0]*W), int(crop[1]*H), int(crop[2]*W), int(crop[3]*H))); ims.append(im.resize((w, w * im.size[1] // im.size[0])))
h = ims[0].size[1]; o = Image.new("RGB", (w * cols, h * ((len(ims) + cols - 1) // cols)))
for i, im in enumerate(ims): o.paste(im, (i % cols * w, i // cols * h))
o.save(out)
