"""How fights went, out of Saved/Logs/duel_*.log or the files given: python Tools/tale.py [logs]"""
import re, sys, glob, collections as c
files = sys.argv[1:] or glob.glob("Saved/Logs/duel_[0-9].log") + glob.glob("Saved/Logs/duel_[0-9][0-9].log")
rows, pair = c.defaultdict(list), c.defaultdict(list)
for f in files:
    for l in open(f, encoding="utf8", errors="replace"):
        m = re.search(r"TALE (\w+) v (\w+) (.*)", l)
        if m:
            d = {k: v for k, v in (x.split("=") for x in m[3].split())}
            r = {}
            for k, v in d.items():
                if "/" in v: r[k], r[k + "D"] = map(float, v.split("/"))
                else: r[k] = float(v)
            if m[1] != m[2]: rows[m[1]].append(r); pair[m[1], m[2]].append(r)
K = ["blunt", "slash", "bite", "crush", "wrench", "ground"]
E = ["missed", "whiffed", "fell", "leapt", "pounced", "grabbed", "kicked", "charged", "swept", "lost", "thrown", "out"]
print("per minute of fighting; harm = share of the harm it does; self = harm by the ground to itself")
print("%-10s %4s %4s %5s %5s %5s %5s %5s %5s |%s |%s" % ("", "win%", "sec", "down%", "jaws%", "paws%", "gap", "quie%", "longe", "".join("%8s" % k for k in K), "".join("%7s" % k[:6] for k in E)))
for a, R in sorted(rows.items()):
    T = sum(r["time"] for r in R); H = sum(r[k + "D"] for r in R for k in K[:5]) or 1
    s = lambda k: sum(r[k] for r in R)
    print("%-10s %4.0f %4.0f %5.0f %5.0f %5.0f %5.0f %5.0f %5.0f |%s |%s" % (a, 100 * s("won") / len(R), T / len(R), 100 * s("down") / T, 100 * s("jaws") / T, 100 * s("paws") / T, s("gap") / len(R), 100 * s("quiet") / T, max(r["longest"] for r in R),
        "".join("%4.1f/%2.0f%%" % (60 * s(k) / T, 100 * s(k + "D") / H) for k in K), "".join("%7.1f" % (60 * s(k) / T) for k in E)))
w = sorted(((sum(r["quiet"] for r in R) / sum(r["time"] for r in R), k) for k, R in pair.items() if k[0] < k[1]), reverse=True)[:8]
print("most time with nothing happening:", ", ".join("%s v %s %.0f%%" % (*k, 100 * q) for q, k in w))
