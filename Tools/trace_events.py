"""Reads an Insights export (threads.csv, timernames.csv, events.csv in one folder) and says what was slow.
python Tools/trace_events.py Saved/Trace long 12        everything that took over 12 ms, but not the waiting
python Tools/trace_events.py Saved/Trace gpu 6.0 6.05   the graphics card's outer passes in that stretch, gaps included"""
import csv, re, sys
D, what = sys.argv[1], sys.argv[2]
name = {int(r["Id"]): r["Name"] for r in csv.DictReader(open(D + "/timernames.csv", encoding="utf-8", errors="replace"))}
thread = {int(r["Id"]): r["Name"] for r in csv.DictReader(open(D + "/threads.csv"))}
idle = re.compile("Wait|idle|Oversub|Sleep|LookingForWork|FWaiting|InterruptQueue|Curl|WebSock")
skip = {k for k, v in name.items() if idle.search(v)}
f = open(D + "/events.csv"); f.readline()
if what == "long":
    lim = float(sys.argv[3]) / 1000
    for l in f:
        a = l.split(","); s, e = float(a[2]), float(a[3])
        if e - s > lim and e - s < 0.4 and int(a[1]) not in skip:
            print("%8.3f %6.1f ms %2s %-24s %s" % (s, (e - s) * 1000, a[4].strip(), thread.get(int(a[0]), "?")[:24], name.get(int(a[1]), "?")[:120]))
else:
    t0, t1 = float(sys.argv[3]), float(sys.argv[4]); most = int(sys.argv[5]) if len(sys.argv) > 5 else 2; who = sys.argv[6] if len(sys.argv) > 6 else "GPU"
    rows = []
    for l in f:
        a = l.split(","); s = float(a[2])
        if s > t1: 
            if who == "GPU" and not thread.get(int(a[0]), "").startswith("GPU"): continue
        if t0 <= s <= t1 and who in thread.get(int(a[0]), "") and int(a[4]) <= most: rows.append((thread[int(a[0])], s, float(a[3]), int(a[4]), name.get(int(a[1]), "?")))
    for r in sorted(rows): print("%-18s %.5f %7.3f ms %s%s" % (r[0][:18], r[1], (r[2] - r[1]) * 1000, "  " * r[3], r[4][:90]))
