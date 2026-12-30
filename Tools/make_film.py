"""Joins numbered pictures and a wav into an AVI any player opens. Pictures are deleted afterwards.
    python make_film.py <folder of MovieFrame*.bmp> <wav> <output without extension>"""
import glob, io, os, struct, sys, wave
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
folder, sound, out = sys.argv[1:4]
FPS = 30
names = sorted(glob.glob(folder + "/**/*.bmp", recursive=True) + glob.glob(folder + "/**/*.png", recursive=True))
def squeeze(n):
    im = Image.open(n).convert("RGB"); b = io.BytesIO(); im.save(b, "JPEG", quality=90); return im.size, b.getvalue()
with ThreadPoolExecutor(8) as pool:
    frames = list(pool.map(squeeze, names))
if not frames:
    sys.exit("no pictures in " + folder)
(w, h), _ = frames[0]
pcm, rate, ch = b"", 48000, 2
if os.path.exists(sound):
    with wave.open(sound) as f:
        assert f.getsampwidth() == 2
        rate, ch, pcm = f.getframerate(), f.getnchannels(), f.readframes(f.getnframes())
per = rate * ch * 2
def chunk(tag, data): return tag + struct.pack("<I", len(data)) + data + (b"\0" if len(data) & 1 else b"")
def lst(kind, data): return chunk(b"LIST", kind + data)
movi, index, at = [], [], 4
def put(tag, data):
    global at
    c = chunk(tag, data); index.append(tag + struct.pack("<III", 16, at, len(data))); movi.append(c); at += len(c)
for i, (_, jpg) in enumerate(frames):
    put(b"00dc", jpg)
    a, b = (rate * i // FPS) * ch * 2, (rate * (i + 1) // FPS) * ch * 2
    if pcm[a:b]: put(b"01wb", pcm[a:b])
n, big = len(frames), max(len(j) for _, j in frames)
strh = lambda kind, codec, scale, r, length, buf, size, rect: struct.pack("<4s4sIHHIIIIIIII4H", kind, codec, 0, 0, 0, 0, scale, r, 0, length, buf, 0xFFFFFFFF, size, *rect)
video = lst(b"strl", chunk(b"strh", strh(b"vids", b"MJPG", 1, FPS, n, big, 0, (0, 0, w, h))) + chunk(b"strf", struct.pack("<IiiHH4sIiiII", 40, w, h, 1, 24, b"MJPG", w * h * 3, 0, 0, 0, 0)))
audio = lst(b"strl", chunk(b"strh", strh(b"auds", b"\0\0\0\0", ch * 2, per, len(pcm) // (ch * 2), per, ch * 2, (0, 0, 0, 0))) + chunk(b"strf", struct.pack("<HHIIHH", 1, ch, rate, per, ch * 2, 16)))
head = chunk(b"avih", struct.pack("<14I", 1000000 // FPS, big * FPS + per, 0, 0x110, n, 0, 2 if pcm else 1, big, w, h, 0, 0, 0, 0))
body = b"AVI " + lst(b"hdrl", head + video + (audio if pcm else b"")) + lst(b"movi", b"".join(movi)) + chunk(b"idx1", b"".join(index))
open(out + ".avi", "wb").write(b"RIFF" + struct.pack("<I", len(body)) + body)
for f in names: os.remove(f)
print("%d pictures of %dx%d, %.1f s of sound" % (n, w, h, len(pcm) / per))
