#!/usr/bin/env bash
# matchups.sh over several dice, added up:  bash Tools/balance.sh 0 1 2
cd "$(dirname "$0")/.."
for d in "$@"; do bash Tools/matchups.sh $d > /dev/null; cp Saved/Logs/duels.txt Saved/Logs/duels_$d.txt; done
cat $(for d in "$@"; do echo Saved/Logs/duels_$d.txt; done) | python -c "
import re,sys,collections as c
w,g,p,t=c.Counter(),c.Counter(),c.defaultdict(c.Counter),[]
for l in sys.stdin:
    m=re.search(r'DUEL (\w+) (\w+) winner (\w+) after (\d+) s',l)
    if not m: continue
    a,b,x=m[1],m[2],m[3]; t.append(int(m[4])); 
    if x=='nobody': print('NOBODY',a,b)
    if a!=b: g[a]+=1; g[b]+=1; w[x]+=1; p[tuple(sorted((a,b)))][x]+=1
print('wins:',', '.join('%s %d of %d'%(k,w[k],g[k]) for k in sorted(g)))
for k,v in sorted(p.items()): print('  %s %d - %d %s'%(k[0],v[k[0]],v[k[1]],k[1]))
print('length %d to %d s, average %.0f over %d fights'%(min(t),max(t),sum(t)/len(t),len(t)))"
