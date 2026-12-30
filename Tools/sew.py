"""Sews up cracks in a skin: thin slits where the sculptor left a few triangles out. Mouths, seams
   between shells and the open ends of claws are wide or on the head, and stay as they are.
   python Tools/sew.py SK_X.glb        (writes the same file again)"""
import sys, json, struct, collections, math
T={5121:'B',5123:'H',5125:'I',5126:'f'}; N={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
f=sys.argv[1]; dry='-n' in sys.argv
d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n]); b=bytearray(d[28+n:])
def acc(i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; k=N[a['type']]; t=T[a['componentType']]; z=struct.calcsize(t)
    o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',z*k); s=struct.Struct('<%d%s'%(k,t))
    return [s.unpack_from(b,o+q*st) for q in range(a['count'])]
names=[j['nodes'][x].get('name') for x in j['skins'][0]['joints']]
p=max((p for m in j['meshes'] for p in m['primitives']),key=lambda p:j['accessors'][p['attributes']['POSITION']]['count'])
P=acc(p['attributes']['POSITION']); J=acc(p['attributes']['JOINTS_0']); W=acc(p['attributes']['WEIGHTS_0']); I=[x[0] for x in acc(p['indices'])]
key=[tuple(round(c*2000) for c in x) for x in P]
# Islands of a few triangles that float beside the body, hair and all: gone.
up={}
def top(x):
    while up.setdefault(x,x)!=x: up[x]=up[up[x]]; x=up[x]
    return x
for i in range(0,len(I),3):
    a,c,e=(top(key[v]) for v in I[i:i+3]); up[a]=c; up[top(e)]=top(c)
size=collections.Counter(top(k) for k in set(key[v] for v in I)); whole=sum(size.values()); before=len(I)
I=[v for i in range(0,len(I),3) if size[top(key[I[i]])]>=whole/50 for v in I[i:i+3]]; dropped=(before-len(I))//3
half={}
for i in range(0,len(I),3):
    t=I[i:i+3]
    for a,c in ((0,1),(1,2),(2,0)):
        if key[t[a]]!=key[t[c]]: half[(key[t[a]],key[t[c]])]=(t[a],t[c])
nxt=collections.defaultdict(list)
for (a,c),v in half.items():
    if (c,a) not in half: nxt[c].append((a,v[1],v[0])) # Walk the hole the other way round from its neighbours.
loops=[]
while nxt:
    s=next(iter(nxt)); path=[]; at=s; seen={}
    while at in nxt:
        seen[at]=len(path); to,vi,_=nxt[at].pop()
        if not nxt[at]: del nxt[at]
        path.append((at,vi)); at=to
        if at in seen: # A closed ring: cut it off, whatever led to it goes on.
            k=seen[at]; loops.append(path[k:]); 
            for q,_ in path[k:]: seen.pop(q,None)
            path=path[:k]
            if at not in nxt: break
new=[]; D=math.dist
for L in loops:
    if not 6<=len(L)<=160: 
        if 3<=len(L)<6: new+=[L[q][1] for k in range(1,len(L)-1) for q in (0,k,k+1)]
        continue
    X=[P[v] for _,v in L]; m=len(X)
    long=max(D(X[a],X[c]) for a in range(0,m,2) for c in range(0,m,2))
    # Half way round from a point near one end lies the other lip of a slit.
    e=max(range(m),key=lambda a:max(D(X[a],x) for x in X[::3])); wide=sorted(D(X[(e+k)%m],X[(e-k)%m]) for k in range(1,m//2)); wide=wide[len(wide)*3//4]
    on=collections.Counter()
    for _,v in L:
        for q,w in zip(J[v],W[v]): on[names[q]]+=w
    top=on.most_common(1)[0][0]; mid=[round(sum(x[k] for x in X)/m*100) for k in range(3)]
    ok=wide<0.3*long and wide<0.05 and top not in('head','jaw') and long>0.02
    print('   ring of %d, %.1f cm long, %.1f wide, on %s at %s%s'%(m,long*100,wide*100,top,mid,': sewn' if ok else ''))
    if not ok: continue
    R=[v for _,v in L]
    while len(R)>2: # Always the shortest stitch next.
        q=len(R); k=min(range(q),key=lambda k:D(P[R[k-1]],P[R[(k+1)%q]]))
        new+=[R[k-1],R[k],R[(k+1)%q]]; R.pop(k)
print('%s: %d rings, %d triangles added, %d floating ones dropped'%(f,len(loops),len(new)//3,dropped))
if (new or dropped) and not dry:
    # Every stitch gets corners of its own that all take their paint from one place: across the
    # joins of the paint map it would be smeared.
    count=len(P); A=p['attributes']
    for name,ai in A.items():
        a=j['accessors'][ai]; v=j['bufferViews'][a['bufferView']]; z=struct.calcsize(T[a['componentType']])*N[a['type']]
        o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',z)
        old=[bytes(b[o+q*st:o+q*st+z]) for q in range(count)]
        old+=[old[new[q-q%3+1] if name.startswith('TEXCOORD') else new[q]] for q in range(len(new))]
        while len(b)%4: b.append(0)
        j['bufferViews'].append({'buffer':0,'byteOffset':len(b),'byteLength':z*len(old),'target':34962}); b+=b''.join(old)
        a.update(bufferView=len(j['bufferViews'])-1,count=len(old)); a.pop('byteOffset',None)
    I+=range(count,count+len(new))
    while len(b)%4: b.append(0)
    o=len(b); b+=struct.pack('<%dI'%len(I),*I)
    j['bufferViews'].append({'buffer':0,'byteOffset':o,'byteLength':len(I)*4,'target':34963})
    j['accessors'].append({'bufferView':len(j['bufferViews'])-1,'componentType':5125,'count':len(I),'type':'SCALAR'}); p['indices']=len(j['accessors'])-1
    j['buffers'][0]['byteLength']=len(b); h=json.dumps(j,separators=(',',':')).encode(); h+=b' '*(-len(h)%4)
    open(f,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(h)+len(b))+struct.pack('<I4s',len(h),b'JSON')+h+struct.pack('<I4s',len(b),b'BIN\0')+bytes(b))
