"""Points of a skin that sit in the same place at rest but do not move together: there it tears.
   python Tools/find_tears.py SourceAssets/crocodile/SK_Crocodile.glb"""
import sys, json, struct, collections
T={5121:'B',5123:'H',5125:'I',5126:'f'}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
f=sys.argv[1]
d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=d[28+n:]
def acc(i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; k=N[a['type']]; t=T[a['componentType']]; z=struct.calcsize(t)
    o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',z*k); s=struct.Struct('<%d%s'%(k,t))
    m=(255. if z==1 else 65535.) if a.get('normalized') else 1
    r=[s.unpack_from(b,o+q*st) for q in range(a['count'])]
    return [tuple(x/m for x in y) for y in r] if m!=1 else r
place,W,edges={}, collections.defaultdict(list), collections.Counter(); names=[j['nodes'][x].get('name') for x in j['skins'][0]['joints']]
for mi,m in enumerate(j['meshes']):
    for p in m['primitives']:
        A=p['attributes']
        if 'JOINTS_0' not in A: continue
        P=acc(A['POSITION']); q=[tuple(round(c*2000) for c in x) for x in P]
        w=[dict() for _ in P]
        for s in '01':
            if 'JOINTS_'+s in A:
                for i,(J,V) in enumerate(zip(acc(A['JOINTS_'+s]),acc(A['WEIGHTS_'+s]))):
                    for a,c in zip(J,V):
                        if c: w[i][a]=w[i].get(a,0)+c
        for x,y in zip(q,w): W[x].append(y)
        I=[x[0] for x in acc(p['indices'])]; print(' ',m.get('name'),len(P),'points',len(I)//3,'triangles')
        for i in range(0,len(I),3):
            t=[q[x] for x in I[i:i+3]]
            for a,c in ((0,1),(1,2),(2,0)):
                if t[a]!=t[c]: edges[tuple(sorted((t[a],t[c])))]+=1
bad=[]
for x,l in W.items():
    if len(l)>1:
        g=max(abs(l[0].get(k,0)-o.get(k,0)) for o in l[1:] for k in set(l[0])|set(o))
        if g>0.02: bad.append((g,x))
op=[e[0] for e,c in edges.items() if c==1]
print(f,len(W),'places;',len(bad),'tear, worst %.0f%%;'%(100*max(bad,default=(0,))[0]),len(op),'open edges')
for t,l in (('tear',[x for _,x in bad]),('open',op)):
    c=collections.Counter(tuple(round(v/2000*100/20)*20 for v in x) for x in l)
    print('  ',t,'near (cm):',c.most_common(8))
if len(sys.argv)>2: # every open edge between two depths, cm
    lo,hi=float(sys.argv[2]),float(sys.argv[3])
    for a,c in sorted(op_edges:=[e for e,k in edges.items() if k==1],key=lambda e:e[0][2]):
        z=a[2]/20
        if lo<z<hi: print('    ',[round(v/20,1) for v in a],[round(v/20,1) for v in c])
