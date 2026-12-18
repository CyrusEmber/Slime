import bpy as b, math, os
from math import sin,cos,pi
from mathutils import Vector,Matrix
b.ops.wm.read_factory_settings(use_empty=True)
S=b.context.scene
D=os.path.abspath(os.path.join(os.path.dirname(__file__),'../../.local/guard/build'))+os.sep
os.makedirs(D,exist_ok=True)
S.render.fps=24
S.frame_end=24
S.preferences if False else None
b.context.preferences.filepaths.save_version=0
V=[];F=[];M=[];W=[]
def face(i,*v):
 F.append(v);M.append(i)
def ring(k,m,rows,n=10,rect=False,warp=None):
 start=len(V)
 for j,(z,x,y,w,d) in enumerate(rows):
  for i in range(n):
   a=i*2*pi/n
   u,v=sin(a),-cos(a)
   if rect:u,v=[(-1,-1),(1,-1),(1,1),(-1,1)][i]
   p=(x+w*u,y+d*v,z)
   if warp:p=warp(j,i,*p)
   V.append(Vector(p)*.01)
   W.append(k[j] if isinstance(k,list) else k)
   if j:
    h=start+j*n+i;l=start+j*n+(i+1)%n
    face(m[j-1] if isinstance(m,list) else m,h-n,l-n,l,h)
 face(m[0] if isinstance(m,list) else m,*reversed(range(start,start+n)))
 face(m[-1] if isinstance(m,list) else m,*range(len(V)-n,len(V)))
def box(k,m,x,y,z,w,d,h):
 ring(k,m,[(z+t*h,x,y,w,d) for t in (-1,1)],4,True)
def core(k,m,rows,n=12):
 ring(k,m,[(z,0,0,w,d) for z,w,d in rows],n)
H='Hips';C='Chest';N='Head';P='Spine'
bones={}
def bone(k,a,c,parent=None):bones[k]=(Vector(a)*.01,Vector(c)*.01,parent)
bone('Root',(0,0,0),(0,0,12))
bone(H,(0,0,93),(0,0,109),'Root')
bone(P,(0,0,109),(0,0,129),H)
bone(C,(0,0,129),(0,0,151),P)
bone('Neck',(0,0,151),(0,0,160),C)
bone(N,(0,0,160),(0,0,181),'Neck')
core([H,H,P,P,C,C,C],0,[(97,15,10),(106,17,12),(110,20,15),(115,19,14),(132,22,15),(144,23,13),(151,14,10)])
core(H,2,[(85,16,9),(98,16,10),(105,16,11)])
core(H,3,[(101,19,14),(102,19.6,14.6),(108,19.6,14.6),(109,19,14)])
for s in [-1,1]:
 box(H,6,s*4.6,-15,105,.65,1,4.6)
 box(H,6,0,-15,105+s*4,4,1,.65)
box(H,6,-3,-16,105,2,.6,.4)
ring(H,4,[(86,-19,-12,7,4),(101,-17,-11,7,4)],4,True)
ring(H,8,[(94,-18,-16,1,1),(96,-18,-16,7.4,1),(102,-17,-15,7.4,1)],4,True)
box(H,6,-18,-17.2,96,1,.5,1)
core('Neck',7,[(147,9,9),(164,9,9)])
core(N,7,[(155,7,8),(159,10,11),(172,12,12),(178,9,10)])
core(N,[9,5,9,5,5,5,5],[(163,18,18),(164,18.5,18.5),(169,14,14),(170,14,14),(171,13.5,13.5),(176,12,12),(181,8,8),(183,3,3)],16)
ring(N,9,[(164,0,-17,1,1.7),(171,0,-12,1,2.5),(180,0,-7,1,4),(183,0,-2,1,6),(185,0,-2,.7,4)],4,True)
ring(C,1,[(128,0,15,1,1),(140,0,15,14,6),(151,0,11,17,10),(155,0,11,12,7)])
for z,r in [(146,20),(151,18)]:
 ring(C,[1,0,1],[(z+l,0,0,r+t,r+t-1) for l,t in [(-4,-4),(0,0),(4,-1),(5,-6)]],12,False,lambda j,i,x,y,z:(x,y,z+.21*y))
# Arch inlay
for s in [-1,1]:
 ring(C,6,[(z,s*x,-15.1+.18*x,w,.65) for z,x,w in [(117,7,.8),(128,7,.8),(132,5.7,.9),(137,.5,.55)]],4,True)
 box(C,6,s*7,-14,117,2,1,.65)
 for x,z in [(s*2,126),(0,126+2*s)]:
  ring(C,6,[(z-1.7,x,-15.3,.6,.4),(z,x,-15.3,1.8,.55),(z+1.7,x,-15.3,.6,.4)],6)
for s,t in [(1,'.L'),(-1,'.R')]:
 A='UpperArm'+t;B='Forearm'+t;G='Hand'+t;T='Thigh'+t;L='Shin'+t;Q='Foot'+t
 bone('Clavicle'+t,(s*5,0,144),(s*22,0,143),C)
 bone(A,(s*22,0,143),(s*35,0,115),'Clavicle'+t)
 bone(B,(s*35,0,115),(s*43,-4,94),A)
 bone(G,(s*43,-4,94),(s*44,-6,76),B)
 bone(T,(s*12,0,92),(s*14,-2,50),H)
 bone(L,(s*14,-2,50),(s*16,0,11),T)
 bone(Q,(s*16,0,11),(s*16,-17,5),L)
 def part(k,m,r,n=8):
  ring(k,m,[(z,s*x,y,w,d) for z,x,y,w,d in r],n)
 part([G,G,G,G],3,[(73,42,-6,2,4),(77,45,-6,3.5,6),(86,45,-5,4.6,6),(95,43,-4,4,4)])
 part(G,3,[(80,39,-10,1.7,2),(87,42,-9,3,3)],6)
 part([B,B,B,(A,B),A,A,A,A,A],2,[(94,43,-4,4,4),(107,38,-1,7,8),(112,36,0,8,9),(115,35,0,7,7),(118,34,0,9,9),(123,32,0,8,8),(126,31,0,9,10),(141,23,0,10,11),(146,21,0,8,8)])
 part(B,[8,4,8],[(91,44,-4,6,6),(93,43,-4,6,6),(102,40,-2,8,9),(104,39,-2,8.6,9.6)])
 for z,x in [(133,28),(139,25)]:
  part(A,[9,5,5],[(z,x,0,10,13),(z+1,x,0,10.5,13.5),(z+7,x-2,0,9,12),(z+11,x-4,0,5,7)],10)
 part([L,L,L,(L,T),T,T,T,T],2,[(37,15,0,8,8),(43,15,0,9,9),(46,15,-1,8,9),(50,14,-2,9,10),(54,14,-2,10,10),(59,13,0,9,9),(75,12,0,9,10),(95,10,0,7,8)])
 part(L,[3,3,4,8],[(9,16,0,6,6),(20,16,0,6.6,6.6),(33,15,0,9,9),(33,15,0,11,11),(44,15,0,10,10)])
 part(Q,[7,4,3,3],[(0,16,-6,8,15),(3,16,-6,8.5,15.5),(8,16,-6,8,15),(11,16,-3,8,11),(16,16,0,7,7)],10)
 # split skirt panels
 def hem(j,i,x,y,z):
  if j==0:z+=[0,3,1,4,2,0,3,1,5,1,0,3][i]
  if s*x<6:y*=1.17
  if i in (0,6):x*=.52;y*=.91
  if i in (11,7) and s==1 or i in (1,5) and s==-1:x*=.16;y*=1.12
  return x,y,z
 ring([T,T,(H,T),H],0,[(64,s*13.5,0,13,17),(72,s*12.5,0,13,17),(92,s*10,0,12,14),(103,s*8,0,9,10)],12,False,hem)
mesh=b.data.meshes.new('Gatewatch')
mesh.from_pydata(V,[],F);mesh.update()
obj=b.data.objects.new('Gatewatch',mesh);S.collection.objects.link(obj)
for i,(name,h) in enumerate(zip('Madder Cowl Quilting Hide Chestnut Steel Brass Shadow Welt Pewter'.split(),'893830 63262a 3d3640 462e29 704332 515567 d99a58 201920 92573c 98918a'.split())):
 mat=b.data.materials.new(name);mat.diffuse_color=[(v/255)**2.2 for v in bytes.fromhex(h)]+[1]
 mat.metallic=.58 if i in (5,6,9) else 0
 mat.roughness=.39 if mat.metallic else .76
 mat.use_nodes=True
 bs=mat.node_tree.nodes.get('Principled BSDF')
 bs.inputs['Base Color'].default_value=mat.diffuse_color
 bs.inputs['Metallic'].default_value=mat.metallic
 bs.inputs['Roughness'].default_value=mat.roughness
 mesh.materials.append(mat)
for f,m in zip(mesh.polygons,M):f.material_index=m
arm=b.data.armatures.new('Patrol')
rig=b.data.objects.new('Patrol',arm);S.collection.objects.link(rig)
b.context.view_layer.objects.active=rig
rig.select_set(True)
b.ops.object.mode_set(mode='EDIT')
for k,(a,c,p) in bones.items():
 e=arm.edit_bones.new(k);e.head=a;e.tail=c
 if p:e.parent=arm.edit_bones[p];e.use_connect=(a-e.parent.tail).length<.0001
b.ops.object.mode_set(mode='OBJECT')
arm.display_type='STICK'
obj.parent=rig
obj.modifiers.new('Skin','ARMATURE').object=rig
groups={k:obj.vertex_groups.new(name=k) for k in bones}
for i,k in enumerate(W):
 keys=[k] if isinstance(k,str) else k
 for key in keys:groups[key].add([i],1/len(keys),'REPLACE')
assert all(abs(sum(g.weight for g in v.groups)-1)<1e-5 for v in mesh.vertices)
print('STATS',len(V),len(mesh.loop_triangles),len(bones))
def turn(key,x,axis='X'):
 p=rig.pose.bones[key];r=p.bone.matrix_local.to_3x3()
 p.rotation_quaternion=(r.inverted()@Matrix.Rotation(x,3,axis)@r).to_quaternion()
 p.keyframe_insert('rotation_quaternion',frame=f)
for f in range(1,26):
 a=(f-1)*pi/12
 for s,t in [(1,'.L'),(-1,'.R')]:
  u=s*cos(a);lift=max(0,s*sin(a))
  thigh=.32*u-.075-.26*lift
  knee=.14+.56*lift
  turn('Thigh'+t,thigh);turn('Shin'+t,knee);turn('Foot'+t,-thigh-knee+.18*lift)
  turn('UpperArm'+t,-.30*u+.07);turn('Forearm'+t,-.19-.11*u)
 turn(C,.07*cos(a),'Z')
 p=rig.pose.bones[H];p.location=(.022*sin(a),-.005-.039*cos(a)**2,0);p.keyframe_insert('location',frame=f)
rig.animation_data.action.name='Walk'
poses=[]
for f in range(1,26):
 S.frame_set(f)
 ev=obj.evaluated_get(b.context.evaluated_depsgraph_get())
 poses.append([v.co.copy() for v in ev.data.vertices])
assert max((a-c).length for a,c in zip(poses[0],poses[-1]))<.0001
assert max((a-c).length for a,c in zip(poses[0],poses[12]))>.35
print('ground', [round(min(v.z for v in pose),3) for pose in poses[:13]])
S.frame_set(1)
for area in b.context.screen.areas:
 if area.type=='VIEW_3D':
  space=area.spaces.active;space.shading.color_type='MATERIAL';space.region_3d.view_location=(0,0,.91);space.region_3d.view_distance=3.25;space.region_3d.view_rotation=Matrix.Rotation(1.46,3,'X').to_quaternion()
b.ops.wm.save_as_mainfile(filepath=D+'Gatewatch.blend')
b.ops.export_scene.gltf(filepath=D+'Gatewatch.glb',export_frame_range=False,export_force_sampling=True)
# comparison render
for i,(a,f) in enumerate([(0,0),(-1.36,1),(2.82,0)]):
 S.frame_set(f or 1)
 geo=mesh if not f else b.data.meshes.new_from_object(obj.evaluated_get(b.context.evaluated_depsgraph_get()))
 o=b.data.objects.new('inspect',geo);S.collection.objects.link(o);o.location.x=(i-1)*1.13;o.rotation_euler.z=a
obj.hide_render=True
S.world=b.data.worlds.new('Sky');S.world.color=(.22,.235,.28)
def aim(o):o.rotation_euler=(Vector((0,0,.94))-o.location).to_track_quat('-Z','Y').to_euler()
b.ops.object.camera_add(location=(0,-7,1.5));S.camera=b.context.object;aim(S.camera)
S.camera.data.type='ORTHO';S.camera.data.ortho_scale=3.55
for pos,power,color in [((-3,-4,5),650,(1,.82,.68)),((4,-2,3),380,(.65,.78,1)),((1,2,4),850,(1,.72,.51))]:
 b.ops.object.light_add(type='AREA',location=pos);o=b.context.object;aim(o);o.data.energy=power;o.data.color=color;o.data.size=3
S.render.engine='CYCLES';S.cycles.samples=5;S.cycles.use_denoising=True
S.render.resolution_x=1080;S.render.resolution_y=620;S.render.resolution_percentage=100
S.render.filepath=D+'preview.png'
b.ops.render.render(write_still=True)

