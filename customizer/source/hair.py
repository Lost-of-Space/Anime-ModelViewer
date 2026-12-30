"""Build local hair meshes from the supplied OBJ exports, preserving UV seams."""
import struct, json, pathlib, zipfile, math
folder=pathlib.Path('VisualConcepts/Customizer/hair')
out=pathlib.Path('customizer/source/local')
out.mkdir(parents=True,exist_ok=True)

def convert(dest, sources, zipped):
    positions, normals, tex, indices = [], [], [], []
    for src in sources:
        verts,uv,ns,lookup=[],[],[],{}
        active=zipped
        for line in src.splitlines():
            tok=line.split()
            if not tok: continue
            op=tok[0]
            if op=='o': active=tok[1]=='Hair'
            if op in ('v','vn'):
                x,y,z=map(float,tok[1:4])
                (verts if op=='v' else ns).append((-x,z,y) if zipped else (-x,y,-z))
            if op=='vt': uv.append((float(tok[1]),1-float(tok[2])))
            if op!='f' or not active: continue
            face=[]
            for corner in tok[1:]:
                if corner not in lookup:
                    i,j,k=[int(a)-1 for a in corner.split('/')]
                    lookup[corner]=len(positions)
                    positions.append(verts[i])
                    tex.append(uv[j])
                    n=ns[k]
                    length=math.sqrt(sum(a*a for a in n)) or 1
                    normals.append(tuple(a/length for a in n))
                face.append(lookup[corner])
            for i in range(2,len(face)):
                indices.extend([face[0],face[i-1],face[i]])
    data=bytearray()
    views,access=[],[]
    for items,kind,fmt in [(positions,'VEC3','3f'),(normals,'VEC3','3f'),(tex,'VEC2','2f'),([(i,) for i in indices],'SCALAR','I')]:
        start=len(data)
        for v in items: data.extend(struct.pack('<'+fmt,*v))
        access.append(dict(bufferView=len(views),componentType=5125 if fmt=='I' else 5126,count=len(items),type=kind))
        views.append(dict(buffer=0,byteOffset=start,byteLength=len(data)-start))
    access[0].update(min=list(map(min,zip(*positions))),max=list(map(max,zip(*positions))))
    mesh=dict(primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2),indices=3)])
    g=dict(asset=dict(version='2.0'),buffers=[dict(byteLength=len(data))],bufferViews=views,accessors=access,
           meshes=[mesh],nodes=[dict(mesh=0)],scenes=[dict(nodes=[0])],scene=0)
    js=json.dumps(g).encode()
    js+=b' '*(-len(js)%4)
    (out/(dest+'.glb')).write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(data),len(js),b'JSON')+js+struct.pack('<I4s',len(data),b'BIN\0')+data)
    print(dest,len(positions),len(indices)//3)

for i in ['1','2']:
    convert('style'+i,[next((folder/i).glob('*.obj')).read_text()],False)
for suffix,name in [(' (1)','hair1'),('','hair3')]:
    with zipfile.ZipFile(folder/('Obj'+suffix+'.zip')) as z:
        convert(name,[z.read(k).decode() for k in sorted(z.namelist()) if k.endswith('.obj')],True)
    with zipfile.ZipFile(folder/('Texture2D'+suffix+'.zip')) as z:
        for tex in ['Albedo_white','AO']:
            (out/(name+tex+'.png')).write_bytes(z.read('Texture2D/set00_'+name+'_'+tex+'.png'))
