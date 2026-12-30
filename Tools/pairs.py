"""Wins by animal and by pair out of duels files: python Tools/pairs.py Saved/Logs/duels_1.txt ..."""
import re, sys, collections as c
w, g, p = c.Counter(), c.Counter(), c.defaultdict(c.Counter)
for f in sys.argv[1:]:
    for l in open(f, encoding="utf8", errors="replace"):
        m = re.search(r"DUEL (\w+) (\w+) winner (\w+)", l)
        if m and m[1] != m[2]:
            for a in m.groups()[:2]: g[a] += 1
            w[m[3]] += 1; p[tuple(sorted(m.groups()[:2]))][m[3]] += 1
print(", ".join("%s %.0f%% (%d of %d)" % (k, 100 * w[k] / g[k], w[k], g[k]) for k in sorted(g)))
print("; ".join("%s %d-%d %s" % (k[0], v[k[0]], v[k[1]], k[1]) for k, v in sorted(p.items())))
