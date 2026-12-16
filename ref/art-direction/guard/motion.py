from pathlib import Path
base=Path(__file__).with_name('build.py').read_text(encoding='utf-8-sig')
setup=base.split("for f in range(1,26):")[0]
exec(setup.replace("mesh=b.data.meshes.new", """bone('Spark',(.0,0,0),(0,0,5),'Hand.L')
mesh=b.data.meshes.new""").replace("(.0,0,0),(0,0,5)","(44,-6,84),(44,-6,89)"))
from mathutils import Quaternion
glow=b.data.materials.new('Honey light')
glow.use_nodes=True
bs=glow.node_tree.nodes.get('Principled BSDF')
bs.inputs['Emission Color'].default_value=(1,.34,.035,1)
bs.inputs['Emission Strength'].default_value=3
glow.diffuse_color=(1,.48,.05,1)
def prop(name,key,x,rot=0):
 global V,F,M,W
 data=b.data.meshes.new(name)
 origin=Vector((x,-.06,.84))
 data.from_pydata([origin+Matrix.Rotation(rot,3,'X')@v for v in V],[],F);data.update()
 for mat in list(mesh.materials)+[glow]:data.materials.append(mat)
 for poly,m in zip(data.polygons,M):poly.material_index=m
 ob=b.data.objects.new(name,data);S.collection.objects.link(ob)
 ob.parent=rig;ob.modifiers.new('Skin','ARMATURE').object=rig
 ob.vertex_groups.new(name=key).add(list(range(len(V))),1,'REPLACE')
 print(name,len(data.loop_triangles))
 V=[];F=[];M=[];W=[]
 return ob
V=[];F=[];M=[];W=[]
clubrows=[(-13,3),(-11,3.8),(-9,2.6),(9,2.6),(11,3),(24,5),(40,8),(43,8.2),(54,9.3),(57,9.4),(61,8),(63,6)]
ring('',[6,4,3,6,4,8,6,4,6,4,8],[(z,0,0,w,w) for z,w in clubrows],8)
club=prop('Acorn Club','Hand.R',-.44,1.17)
arc=[(0,0,2.4),(9,0,2.4),(12,-1,3.4),(23,0,3.1),(39,7,2.4),(49,16,1.8),(54,16,2.3),(59,13,.4)]
for side in [1,-1]:
 rows=[(side*z,0,y,w,w*1.25) for z,y,w in arc]
 colors=[3,6,8,4,8,6,6]
 ring('',colors[::side],rows[::side],7)
ring('',10,[(-55,0,16,.24,.24),(55,0,16,.24,.24)],4)
bow=prop('Crescent','Hand.L',.44)
ring('',10,[(z,3.2,4,w,w) for z,w in [(-16,.2),(-11,2),(-6,.7),(35,.8),(38,3.8),(48,.1)]],5)
spark=prop('Sunbeam','Spark',.44,pi/2)
X=lambda a:Quaternion((1,0,0),a)
Y=lambda a:Quaternion((0,1,0),a)
Z=lambda a:Quaternion((0,0,1),a)
def pose(k,q):
 p=rig.pose.bones[k];r=p.bone.matrix_local.to_quaternion()
 p.rotation_quaternion=r.inverted()@q@r
 p.keyframe_insert('rotation_quaternion',frame=f)
def loc(k,v):
 p=rig.pose.bones[k];p.location=p.bone.matrix_local.to_quaternion().inverted()@Vector(v)
 p.keyframe_insert('location',frame=f)
def curve(points):
 for (i,a),(j,c) in zip(points,points[1:]):
  if i<=f<=j:return a+(c-a)*(.5-.5*cos(pi*(f-i)/(j-i)))
actions={}
for name,end in [('Walk',25),('Run',17),('ClubAttack',25),('BowAttack',31)]:
 if rig.animation_data:rig.animation_data.action=None
 for f in range(1,end+1):
  a=2*pi*(f-1)/(end-1);run=name=='Run';moving=name in ('Run','Walk')
  bowing=name=='BowAttack'
  w=curve([(1,0),(11,1),(18,1),(end,0)]) if not run else 0
  sweep=curve([(1,0),(9,-.52),(15,.59),(end,0)]) if not run else 0
  twist=(.13 if run else .07)*cos(a) if moving else (-.75*w if bowing else sweep)
  pose(C,Z(twist));pose(N,Z(-twist*.85))
  dip=curve([(1,0),(10,0),(15,1),(17,1),(25,0)]) if name=='ClubAttack' else 0
  pose(P,X(.19 if run else .52*dip))
  loc(H,(.019*sin(a) if moving else 0,-.16*dip,(-.064+.097*cos(a)**2 if run else -.005-.039*cos(a)**2) if moving else -.035*w))
  shot=curve([(1,0),(15,0),(20,1),(31,1)]) if bowing else 0
  loc('Spark',(0,-shot*1.45,0))
  fx=rig.pose.bones['Spark'];fx.scale=(1 if bowing and 7<=f<=19 else .0001,)*3;fx.keyframe_insert('scale',frame=f)
  for s,t in [(1,'.L'),(-1,'.R')]:
   u=s*cos(a);lift=max(0,s*sin(a))
   thigh=.32*u-.075-.26*lift
   knee=.14+.56*lift
   upper=X(-.30*u+.07);lower=X(-.19-.11*u);hand=(X(.16) if s<0 else (upper@lower).inverted())
   if run:
    thigh=.59*u-.165-.49*lift;knee=.32+1.02*lift
    upper=X(-.66*u+.17);lower=X(-.78-.25*u);hand=X(.48) if s<0 else (X(.19)@upper@lower).inverted()
   if not moving:
    thigh=-.09+s*.19*w+.19*dip;knee=.18
    upper=X(0);lower=X(-.16);hand=X(.16)
    if bowing:
     upper=Z(-.24*w)@X(-1.40*w) if s==1 else Z(.48*w)@X(-.82*w)
     lower=X(-.16) if s==1 else Z(1.43*w)@X(-.16-.62*w)
     hand=(upper@lower).inverted()
     if s<0:
      def align(key,d):
       h,t2,_=bones[key+t]
       return (t2-h).rotation_difference(Vector(d))
      upper=X(0).slerp(align('UpperArm',(.025,-.26,-.14)),w)
      absfore=X(-.16).slerp(align('Forearm',(.208,-.09,.06)),w)
      lower=upper.inverted()@absfore
      hand=absfore.inverted()@X(0).slerp(align('Hand',(.16,-.04,.05)),w)
    elif s<0:
     upper=Y(.24*w)@X(curve([(1,0),(9,-1.74),(15,-.62),(25,0)]))
     lower=X(curve([(1,-.16),(9,-.68),(15,-.08),(25,-.16)]))
     hand=X(curve([(1,.16),(9,1.2),(15,1.1),(25,.16)]))
    else:upper=Y(-.44*w)@X(-.35*w)
   pose('Thigh'+t,X(thigh));pose('Shin'+t,X(knee));pose('Foot'+t,X(-thigh-knee+(.59 if run else .18)*lift))
   pose('UpperArm'+t,upper);pose('Forearm'+t,lower);pose('Hand'+t,hand)
  if run:
   S.frame_set(f)
   ground=min(v.co.z for v in obj.evaluated_get(b.context.evaluated_depsgraph_get()).data.vertices)
   loc(H,(.019*sin(a),0,-.064+.097*cos(a)**2-ground+.034*max(0,cos(a)**2-.75)*4))
 act=rig.animation_data.action;act.name=name;act.use_fake_user=True;actions[name]=act
 def samples(frame):
  S.frame_set(frame)
  return [v.co.copy() for v in obj.evaluated_get(b.context.evaluated_depsgraph_get()).data.vertices]
 start=samples(1);mid=samples(end//2);last=samples(end)
 assert max((v-z).length for v,z in zip(start,last))<.0001
 assert max((v-z).length for v,z in zip(start,mid))>.18
 print('verified',name,act.frame_range[:])
rig.animation_data.action=actions['Run'];S.frame_end=16;S.frame_set(1)
exec('for area in '+base.split('for area in ')[1].split('b.ops.wm.save')[0])
for title,items in [('Club',[club]),('Bow',[bow,spark])]:
 b.ops.object.select_all(action='DESELECT')
 for ob in [rig,obj]+items:ob.select_set(True)
 rig.animation_data.action=None
 for key in ['Walk','Run',title+'Attack']:
  track=rig.animation_data.nla_tracks.new();track.name=key
  track.strips.new(key,1,actions[key]);track.mute=True
 b.ops.export_scene.gltf(filepath=D+title+'.glb',use_selection=True,export_frame_range=False,export_anim_slide_to_zero=True,export_animation_mode='NLA_TRACKS',export_force_sampling=True)
 for tr in list(rig.animation_data.nla_tracks):rig.animation_data.nla_tracks.remove(tr)
 rig.animation_data.action=actions['Run']
b.ops.object.select_all(action='DESELECT');rig.select_set(True)
bow.hide_set(True);spark.hide_set(True);bow.hide_render=True;spark.hide_render=True
b.ops.wm.save_as_mainfile(filepath=D+'GuardMotion.blend')
for i,(name,f,angle,items) in enumerate([('Run',2,-1.13,[club]),('ClubAttack',10,-.44,[club]),('BowAttack',14,1.69,[bow,spark])]):
 bow.hide_set(False);spark.hide_set(False)
 rig.animation_data.action=actions[name];S.frame_set(f)
 for item in [obj]+items:
  geo=b.data.meshes.new_from_object(item.evaluated_get(b.context.evaluated_depsgraph_get()))
  o=b.data.objects.new('inspect',geo);S.collection.objects.link(o);o.location.x=[-1.48,-.12,1.18][i];o.rotation_euler.z=angle
for item in [obj,club,bow,spark]:item.hide_render=True
exec('S.world='+base.split('S.world=')[1].replace('3.55','5.1').replace('1080','1200').replace('620','600').replace('preview.png','moves.png').replace('0,-7,1.5','0,-7,1.65').replace('0,0,.94','0,0,1.13'))
