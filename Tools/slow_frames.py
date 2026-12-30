"""Lists the slow frames of a benchmark run: python Tools/slow_frames.py Saved/Bench/x.csv [ms]"""
import csv, sys
lim = float(sys.argv[2]) if len(sys.argv) > 2 else 12
rows = list(csv.DictReader(open(sys.argv[1]))); t = 0
for i, r in enumerate(rows):
    t += float(r["ms"]) / 1000; n = rows[min(i + 1, len(rows) - 1)]
    if float(r["ms"]) > lim: print("%5d %6.2fs %6.1f ms | next: game %s wait %s render %s rhi %s gpu %s | steps %s %s fight %s" % (i, t, float(r["ms"]), n["game"], n["gamewait"], n["render"], n["rhi"], n["gpu"], r["steps"], r["what"], r["fight"]))
