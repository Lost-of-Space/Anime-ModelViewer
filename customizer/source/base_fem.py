"""Run from ModelViewer after extracting only Base.vrm into .godot/fem."""
import json,struct,pathlib,math
raw=pathlib.Path('.godot/fem/Base Fem 1/VRM Base/Base.vrm').read_bytes()
size=struct.unpack_from('<I',raw,12)[0]
g=json.loads(raw[20:20+size])
data=bytearray(raw[28+size:])

def read(i):
    a=g['accessors'][i]
    view=g['bufferViews'][a['bufferView']]
    start=view.get('byteOffset',0)+a.get('byteOffset',0)
    fmt='<'+{'SCALAR':'','VEC3':'3','VEC4':'4'}[a['type']]+{5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']]
    return list(struct.iter_unpack(fmt,data[start:start+a['count']*struct.calcsize(fmt)]))

def append(rows):
    n=len(rows[0])
    length=len(rows)*4*n
    view=len(g['bufferViews'])
    g['bufferViews'].append(dict(buffer=0,byteOffset=len(data),byteLength=length))
    for v in rows: data.extend(struct.pack('<%df'%n,*v))
    g['accessors'].append(dict(bufferView=view,componentType=5126,count=len(rows),type='VEC%d'%n,
                               min=list(map(min,zip(*rows))),max=list(map(max,zip(*rows)))))
    return len(g['accessors'])-1

def ramp(v,a,b):
    u=min(1,max(0,(v-a)/(b-a)))
    return u*u*(3-2*u)

def shapes(x,h,z,weights):
    a=abs(x)
    side=1 if x>0 else -1
    def band(lo,mid,top,end):
        return ramp(h,lo,mid)*(1-ramp(h,top,end))
    def influence(token):
        return sum(v for bone,v in weights.items() if token in bone)
    arm=influence('Arm')
    core=(1-ramp(a,.122,.18))*(1-ramp(arm,.05,.55))
    # Offset around limb axes, leaving the knee, ankle and wrist intact.
    axis=.060+.024*ramp(h,.15,.98)
    thigh=band(.58,.73,.805,.954)*ramp(influence('UpperLeg'),0,.8)
    calf=band(.115,.305,.386,.55)*ramp(influence('LowerLeg'),0,.85)
    waist=core*band(1.012,1.155,1.181,1.30)
    hips=band(.795,.93,.996,1.15)
    torso=core*band(1.168,1.297,1.37,1.472)
    bicep=ramp(a,.136,.212)*(1-ramp(a,.263,.36))*ramp(arm,.12,.81)
    # Follow the rig's local support, with a soft transition on the underside.
    support=ramp(influence('Bust'),.065,.91)
    bust=core*band(1.273,1.337,1.357,1.448)*ramp(-z,.044,.132)*(.8+.2*support)
    seat=band(.817,.922,.958,1.087)*ramp(z,.001,.079)
    return {
        'bust_depth':(.12*(x-side*.059)*bust*ramp(a,0,.033),.10*(h-1.345)*bust,-.026*bust),
        'bust_width':(.125*(x-side*.059)*bust*ramp(a,0,.028),0,0),
        'bust_curve':(0,0,-.007*bust*max(-1,min(1,(h-1.345)/.036))),
        'bust_level':(0,.011*bust,0),
        'bust_spacing':(.010*side*ramp(a,0,.052)*bust,0,0),
        'seat_depth':(0,0,.023*seat),
        'seat_width':(.12*x*seat,0,0),
        'seat_curve':(0,0,.012*seat*max(-1,min(1,(h-.948)/.062))),
        'seat_level':(0,.021*seat,0),
        'legs':(0,.062*(ramp(h,.08,1.01)-ramp(h,1.06,1.36)),0),
        'arms':(.054*side*max(0,min(1,(a-.111)/.492))*ramp(h,1.22,1.335),0,0),
        'shoulders':(.021*side*ramp(a,.02,.125)*band(1.26,1.39,1.46,1.523),0,0),
        'waist':(.22*x*waist,0,.165*(z+.048)*waist),
        'hips':(.135*x*hips,0,.1*z*hips),
        'torso':(.11*x*torso,0,.12*(z+.02)*torso),
        'thighs':(.16*(x-side*axis)*thigh*ramp(a,0,.043),0,.14*(z+.006)*thigh),
        'calves':(.18*(x-side*axis)*calf*ramp(a,0,.04),0,.16*(z-.025)*calf),
        'biceps':(0,.21*(h-1.44)*bicep,.21*(z-.02)*bicep)
    }

for node in g['nodes']:
    name=node.get('name','')
    if name.startswith('J_Bip_'):
        name=name.replace('J_Bip_L_','Left').replace('J_Bip_R_','Right').replace('J_Bip_C_','')
        node['name']=name.replace('ToeBase','Toes')
face,body=g['meshes']
face['extras']=face['primitives'][0]['extras']
pts=read(body['primitives'][0]['attributes']['POSITION'])
uv=append([(abs(x),h) for x,h,z in pts])
attr=body['primitives'][0]['attributes']
bones=[g['nodes'][i]['name'] for i in g['skins'][0]['joints']]
weights=[{bones[j]:v for j,v in zip(js,ws) if v>0} for js,ws in zip(read(attr['JOINTS_0']),read(attr['WEIGHTS_0']))]
all_shapes=[shapes(*v,w) for v,w in zip(pts,weights)]
names=list(all_shapes[0])
body['extras']={'targetNames':[name+suffix for name in names for suffix in ('Plus','Minus')]}
# Weld duplicate UV vertices for smoothing. Do not cross gaps in the mesh.
ids=[i for i, in read(body['primitives'][0]['indices'])]
tris=list(zip(*[iter(ids)]*3))
links={p:set() for p in pts}
for a,b,c in tris:
    for i,j in ((a,b),(b,c),(c,a)):
        links[pts[i]].add(pts[j])
        links[pts[j]].add(pts[i])

def smooth(rows,steps):
    table=dict(zip(pts,rows))
    active=[p for p in table if links[p] and any(table[p])]
    for _ in range(steps):
        prev=table.copy()
        for p in active:
            neighbors=links[p]
            avg=[sum(axis)/len(neighbors) for axis in zip(*(prev[n] for n in neighbors))]
            table[p]=tuple(.5*(v+w) for v,w in zip(prev[p],avg))
    return [table[p] for p in pts]

def cross(a,b,c):
    x,y,z=b[0]-a[0],b[1]-a[1],b[2]-a[2]
    u,v,w=c[0]-a[0],c[1]-a[1],c[2]-a[2]
    return (y*w-z*v,z*u-x*w,x*v-y*u)

def normals(coords):
    acc={p:[0.,0.,0.] for p in pts}
    faces=[]
    for a,b,c in tris:
        n=cross(coords[a],coords[b],coords[c])
        faces.append(n)
        for i in (a,b,c):
            dest=acc[pts[i]]
            dest[0]+=n[0]
            dest[1]+=n[1]
            dest[2]+=n[2]
    return [tuple(k/(math.hypot(*acc[p]) or 1) for k in acc[p]) for p in pts],faces

base_normals,base_faces=normals(pts)
targets=[]
deltas={}
for name in names:
    rows=[s[name] for s in all_shapes]
    if name not in ('arms','legs','shoulders'):
        rows=smooth(rows,3 if name.startswith(('bust','seat')) else 2)
    deltas[name]=rows
    for sign in (1,-1):
        coords=[tuple(p[k]+sign*d[k] for k in range(3)) for p,d in zip(pts,rows)]
        new,faces=normals(coords)
        delta=[tuple(v[k]-n[k] for k in range(3)) for v,n in zip(new,base_normals)]
        targets.append({'POSITION':append([tuple(sign*v for v in row) for row in rows]),'NORMAL':append(delta)})
# Check both combined slider endpoints against the original face orientation.
for sign in [1,-1]:
    coords=[tuple(p[k]+sign*sum(d[i][k] for d in deltas.values()) for k in range(3)) for i,p in enumerate(pts)]
    _,faces=normals(coords)
    inverted=[i for i,(a,b) in enumerate(zip(base_faces,faces)) if sum(x*y for x,y in zip(a,b))<0]
    print('endpoint',sign,'inverted faces',len(inverted),[pts[tris[i][0]] for i in inverted[:2]])
# A sufficient lower bound over the entire [-1,1] slider box:
# project each triangle on its original normal and expand the cross
# product into linear, mixed, and squared terms.
def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))
def bound(tri,normal):
    i,j,k=tri
    square=sum(x*x for x in normal)
    if square<1e-20: return 1.
    def area(u,v):
        return sum(x*y for x,y in zip(normal,cross((0,0,0),u,v)))/square
    a,b=sub(pts[j],pts[i]),sub(pts[k],pts[i])
    lo=1.
    terms=[]
    for d in deltas.values():
        if d[j]==d[i]==d[k]: continue
        c,e=sub(d[j],d[i]),sub(d[k],d[i])
        lo-=abs(area(a,e)+area(c,b))
        lo+=min(0,area(c,e))
        for u,v in terms:
            lo-=abs(area(u,e)+area(c,v))
        terms.append((c,e))
    if lo>.03: return lo
    # Mixed terms can cancel. Bound only positive squares separately;
    # the remaining function is concave in each single slider.
    import itertools
    slack=sum(max(0,area(c,e)) for c,e in terms)
    worst=1.
    for signs in itertools.product((-1,1),repeat=len(terms)):
        u,v=list(a),list(b)
        for sign,(c,e) in zip(signs,terms):
            for axis in range(3):
                u[axis]+=sign*c[axis]
                v[axis]+=sign*e[axis]
        worst=min(worst,area(u,v)-slack)
    return worst

risk=[(bound(t,n),pts[t[0]]) for t,n in zip(tris,base_faces)]
print('bound',min(risk),'uncertain',sum(r[0]<0 for r in risk))
if min(risk)[0]<=0:
    raise ValueError('Unsafe morph range, refusing to overwrite the working model')
for part in body['primitives']:
    part['attributes']['TEXCOORD_1']=uv
    part['targets']=targets
for m in g['materials']:
    m.pop('normalTexture',None)
    m.pop('emissiveTexture',None)
    if m['alphaMode']=='BLEND':
        m['alphaMode']='MASK'
        m['alphaCutoff']=.35
g['buffers'][0]['byteLength']=len(data)
g['asset']['extras']={'source':g['extensions']['VRM']['meta']}
g['extensionsUsed'].remove('VRM')
del g['extensions']
js=json.dumps(g,separators=(',',':')).encode()
js+=b' '*(-len(js)%4)
dest=pathlib.Path('customizer/source/local/BaseFem.glb')
dest.parent.mkdir(exist_ok=True)
dest.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(data),len(js),b'JSON')+js+struct.pack('<I4s',len(data),b'BIN\0')+data)
print(dest,len(pts),names)
