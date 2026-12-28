"""Blender 5.3: open motion02/flight.blend, run -P dragon_fx.py -- <new folder>."""
import sys
from math import tau
from pathlib import Path

import bpy
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from mesh_budget import check_triangles

scene = bpy.context.scene
out = Path(sys.argv[sys.argv.index("--")+1]).resolve()
out.mkdir(parents=True, exist_ok=False)
period = scene.frame_end
assert period == 144 and scene.objects.get("Dragon")


class Shader:
    def __init__(self, name):
        self.mat = bpy.data.materials.new(name)
        self.mat.cycles.emission_sampling = "NONE"
        self.tree = self.mat.node_tree
        self.tree.nodes.clear()
        self.row = {}

    def node(self, kind, inputs=None, **props):
        n = self.tree.nodes.new("ShaderNode"+kind)
        for k,v in props.items():
            setattr(n,k,v)
        depth = 0
        for k,v in (inputs or {}).items():
            if isinstance(v,bpy.types.NodeSocket):
                self.tree.links.new(v,n.inputs[k])
                depth = max(depth, int(v.node.location.x/260)+1)
            else:
                n.inputs[k].default_value = v
        n.location = (depth*260, -420*self.row.get(depth,0))
        self.row[depth] = self.row.get(depth,0)+1
        return n

    def op(self, op, *args):
        return self.node("Math",dict(enumerate(args)),operation=op).outputs[0]

    def ramp(self, value, stops):
        n = self.node("ValToRGB",{0:value})
        items = n.color_ramp.elements
        items.remove(items[1])
        for i,(x,color) in enumerate(stops):
            e = items.new(x) if i else items[0]
            e.position = x
            e.color = (*color,1)
        return n.outputs[0]

    def clock(self, cycles):
        t = self.node("Value").outputs[0]
        t.driver_add("default_value").driver.expression = f"(frame-1)*{tau*cycles/period}"
        return t

    def noise(self, coord, scale, detail=4):
        return self.node("TexNoise",{"Vector":coord,"Scale":scale,"Detail":detail,
                                     "Roughness":.61,"Distortion":.36}).outputs[0]

    def finish(self, source):
        self.node("OutputMaterial",{"Surface":source})
        return self.mat


def basalt(name, base, width=0, rim=False):
    g = Shader(name)
    if not width:
        return g.finish(g.node("BsdfPrincipled",{"Base Color":(*base,1),
            "Metallic":.19,"Roughness":.64}).outputs[0])
    pos = g.node("Attribute",attribute_name="rest_xyz").outputs["Vector"]
    warp = g.node("TexNoise",{"Vector":pos,"Scale":.45,"Detail":3}).outputs["Color"]
    coord = g.node("VectorMath",{0:pos,1:warp},operation="ADD").outputs[0]
    edge = g.node("TexVoronoi",{"Vector":coord,"Scale":.34},feature="DISTANCE_TO_EDGE").outputs[0]
    t = g.clock(2)
    # Travel from the shoulders towards both tips in undeformed coordinates.
    dist = g.node("VectorMath",{0:pos},operation="LENGTH").outputs["Value"]
    flow = g.op("SINE",g.op("SUBTRACT",g.op("MULTIPLY",dist,.82),t))
    heat = g.op("ADD",g.op("MULTIPLY",flow,.32),.93)
    cracks = g.op("DIVIDE",edge,g.op("MULTIPLY",heat,width*.67))
    if rim:
        distance = g.node("Attribute",attribute_name="rim_distance").outputs["Fac"]
        cracks = g.op("DIVIDE",distance,g.op("MULTIPLY",heat,.65))
    glow = g.ramp(cracks,[(0,(2.2,.55,.012)),(.24,(1.6,.14,.002)),(.6,(.66,.018,0)),(.92,(0,0,0))])
    mat = g.node("BsdfPrincipled",{"Base Color":(*base,1),"Metallic":.19,"Roughness":.64,
        "Emission Color":glow,"Emission Strength":g.op("MULTIPLY",heat,1.45)})
    return g.finish(mat.outputs[0])


def wake_material():
    g = Shader("Embers and rolling smoke")
    uv = g.node("TexCoord").outputs["UV"]
    x,age,_ = g.node("SeparateXYZ",{0:uv}).outputs
    t = g.clock(3)
    phase = g.op("SUBTRACT",t,g.op("MULTIPLY",age,tau))
    # Advect turbulence on a cylinder so frame 145 matches frame 1.
    pos = g.node("CombineXYZ",{0:g.op("MULTIPLY",x,11),
        1:g.op("COSINE",phase),2:g.op("SINE",phase)}).outputs[0]
    noise = g.noise(pos,1.65,5)
    broad = g.noise(pos,.56,3)
    time = g.op("SUBTRACT",g.clock(1),g.op("MULTIPLY",age,tau/3))
    pulse = g.op("MAXIMUM",0,g.op("SINE",g.op("SUBTRACT",g.op("MULTIPLY",time,3),1.35)))
    # Periodic gate suppresses the third downstroke during the glide.
    gate = g.op("MINIMUM",1,g.op("MAXIMUM",0,g.op("MULTIPLY",5,
        g.op("ADD",.52,g.op("COSINE",g.op("SUBTRACT",time,2.1))))))
    power = g.op("MULTIPLY",gate,pulse)
    turbulence = g.op("ADD",g.op("MULTIPLY",noise,.8),g.op("MULTIPLY",broad,.45))
    reach = g.op("ADD",.026,g.op("MULTIPLY",power,.46))
    rolling = g.noise(g.node("CombineXYZ",{0:g.op("MULTIPLY",x,14),
        1:g.op("MULTIPLY",age,4),2:g.op("SINE",phase)}).outputs[0],1.1,5)
    tongues = g.op("ADD",turbulence,g.op("MULTIPLY",rolling,1.45))
    fire = g.op("SUBTRACT",g.op("SUBTRACT",tongues,1.18),g.op("DIVIDE",age,reach))
    color = g.ramp(fire,[(0,(0,0,0)),(.035,(.65,.018,.001)),(.14,(2.4,.21,.003)),
                         (.3,(4,.76,.015)),(.52,(6,2,.11))])
    smoke = g.op("SUBTRACT",turbulence,g.op("MULTIPLY",age,.36))
    opacity = g.op("MULTIPLY",g.op("SUBTRACT",1,age),g.op("ADD",.5,power))
    density = g.op("MULTIPLY",opacity,g.op("MULTIPLY",6,g.op("SUBTRACT",smoke,.43)))
    fade = g.op("MINIMUM",1,g.op("MULTIPLY",14,g.op("SUBTRACT",1,g.op("ABSOLUTE",
        g.op("SUBTRACT",g.op("MULTIPLY",x,2),1)))))
    spark = g.op("GREATER_THAN",g.noise(pos,13,1),.79)
    spark = g.op("MULTIPLY",spark,g.op("SUBTRACT",1,age))
    alpha = g.op("MULTIPLY",fade,g.op("MINIMUM",1,g.op("MAXIMUM",spark,
        g.op("MAXIMUM",density,g.op("MULTIPLY",fire,12)))))
    alpha = g.op("MAXIMUM",0,alpha)
    soot = g.ramp(noise,[(.28,(.009,.012,.02)),(.58,(.048,.048,.056)),(.8,(.22,.15,.11))])
    lit = g.node("VectorMath",{0:soot,1:color},operation="ADD").outputs[0]
    ember = g.node("VectorMath",{0:(9,1.6,.05),"Scale":spark},operation="SCALE").outputs[0]
    lit = g.node("VectorMath",{0:lit,1:ember},operation="ADD").outputs[0]
    flame = g.node("Emission",{0:lit}).outputs[0]
    clear = g.node("BsdfTransparent").outputs[0]
    return g.finish(g.node("MixShader",{0:alpha,1:clear,2:flame}).outputs[0])


def trails():
    # Read the outermost arc of each of the five finger panels on each side.
    panels = sorted([o for o in scene.objects if o.name.startswith("Sail")],key=lambda o:o.name)
    history = []
    for frame in range(1,period+1):
        scene.frame_set(frame)
        deps = bpy.context.evaluated_depsgraph_get()
        arcs = []
        for obj in panels:
            vs = obj.evaluated_get(deps).data.vertices
            arcs.append([tuple(v.co) for v in list(vs)[-9:]])
        history.append(arcs)
    history = np.asarray(history)
    mat = wake_material()
    # Keep all 41 attachment points. Space rings farther apart as the wake fades.
    ages = np.array([0,1,2,3,4,6,8,10,12,15,18,21,24,28,32,36,40,44,48])
    rows,cols = len(ages),41
    age = ages[:,None,None]
    for side in range(2):
        strip = history[:,side*6:side*6+5]
        edge = np.concatenate([strip[:,:,:8].reshape(period,40,3),strip[:,-1,-1:]],axis=1)
        uv = [(i/(cols-1),j/48) for j in ages for i in range(cols)]
        faces = [(k,k+1,k+cols+1,k+cols) for k in range((rows-1)*cols) if (k+1)%cols]
        mesh = bpy.data.meshes.new("Wake")
        mesh.from_pydata(np.zeros((rows*cols,3)).tolist(),[],faces)
        layer = mesh.uv_layers.new()
        for loop in mesh.loops:
            layer.data[loop.index].uv = uv[loop.vertex_index]
        obj = bpy.data.objects.new("Plume",mesh)
        scene.collection.objects.link(obj)
        mesh.materials.append(mat)
        obj.visible_shadow = False
        for f in range(period):
            pos = edge[(f-ages)%period].copy()
            phase = tau*(f-age)/period
            pos[:,:,1:] += np.concatenate([age*1.55,age*.29],axis=2)
            pos[:,:,0] += (age*.14*np.sin(phase*5+side))[:,:,0]
            pos[:,:,2] += (age*.085*np.sin(phase*7+np.arange(cols)[None,:,None]*.5))[:,:,0]
            key = obj.shape_key_add(name=f"Wake {f+1}",from_mix=False)
            key.data.foreach_set("co",pos.astype("f").ravel())
            key.interpolation = "KEY_LINEAR"
        keys = mesh.shape_keys
        keys.use_relative = False
        # Duplicate the first shape for interpolation across the loop boundary.
        obj.shape_key_add(name="Loop",from_mix=False).interpolation = "KEY_LINEAR"
        keys.driver_add("eval_time").driver.expression = "(frame-1)%144*10"
    scene.frame_set(1)


def batch_dragon():
    # Only the generated FX copy is batched. Keep the editable animation source intact.
    groups = {}
    for obj in scene.objects:
        if obj.type == "MESH" and not obj.data.shape_keys:
            assert len(obj.modifiers) == 1 and obj.modifiers[0].object == scene.objects["Dragon"]
            groups.setdefault(obj.data.materials[0].name, []).append(obj)
    for name, parts in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for part in parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        parts[0].name = name
    bpy.ops.object.select_all(action="DESELECT")
    deps = bpy.context.evaluated_depsgraph_get()
    counts = {"dragon":0,"wake":0}
    for obj in scene.objects:
        if obj.type == "MESH":
            group = "wake" if obj.data.shape_keys else "dragon"
            counts[group] += len(obj.evaluated_get(deps).data.loop_triangles)
    check_triangles(counts, {"dragon":(6760,6760),"wake":(7680,2880)})


materials = {
    "Slate":basalt("Basalt",(.021,.031,.051)),
    "Scute":basalt("Obsidian",(.04,.054,.08)),
    "Ivory":basalt("Horn",(.095,.075,.06)),
    "Membrane":basalt("Crimson",(.16,.012,.006)),
}
leading = basalt("Wing leading edge",(.04,.054,.08),.15)
trailing = basalt("Scalloped rim",(.16,.012,.006),.035,rim=True)
for obj in list(scene.objects):
    if obj.type != "MESH":
        continue
    mesh = obj.data
    # Each wing has five fingers and six panels. The last panel joins the torso.
    kind, _, suffix = obj.name.partition(".")
    index = int(suffix or 0)
    arm = kind == "Wing arm" or (kind == "Finger" and index % 5 == 0)
    sail = kind == "Sail" and index % 6 < 5
    name = mesh.materials[0].name
    if arm or sail:
        attr = mesh.attributes.new("rest_xyz","FLOAT_VECTOR","POINT")
        for v in mesh.vertices:
            attr.data[v.index].vector = v.co
        mesh.materials[0] = trailing if sail else leading
        if sail:
            # Interpolate metres from the final row along each of the nine spokes.
            assert len(mesh.vertices) == 73
            distance = mesh.attributes.new("rim_distance","FLOAT","POINT")
            for v in mesh.vertices:
                end = mesh.vertices[64+(v.index-1)%9]
                distance.data[v.index].value = (v.co-end.co).length
    elif name in materials:
        mesh.materials[0] = materials[name]
    elif name == "Eye":
        shader = mesh.materials[0].node_tree.nodes.get("Principled BSDF")
        shader.inputs["Emission Color"].default_value = (1,.32,.008,1)
        shader.inputs["Emission Strength"].default_value = 18
trails()
batch_dragon()
g = Shader("Sky")
g.tree = scene.world.node_tree
g.tree.nodes.clear()
sky = g.node("TexCoord").outputs["Window"]
cloud = g.noise(sky,3,6)
color = g.ramp(cloud,[(.22,(.025,.052,.098)),(.5,(.14,.23,.37)),(.75,(.58,.62,.73))])
g.node("OutputWorld",{"Surface":g.node("Background",{0:color}).outputs[0]})
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.use_denoising = True
scene.cycles.denoising_use_gpu = True
scene.cycles.denoiser = "OPENIMAGEDENOISE"
scene.cycles.denoising_prefilter = "FAST"
scene.cycles.denoising_quality = "BALANCED"
scene.render.resolution_x,scene.render.resolution_y = 1280,720
scene.cycles.max_bounces = 1
scene.cycles.transparent_max_bounces = 24
scene.cycles.diffuse_bounces = 0
scene.cycles.glossy_bounces = 0
scene.cycles.use_adaptive_sampling = False
scene.render.use_persistent_data = True
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = -.8
comp = scene.compositing_node_group = bpy.data.node_groups.new("Incandescence","CompositorNodeTree")
comp.interface.new_socket(name="Image",in_out="OUTPUT",socket_type="NodeSocketColor")
glow = comp.nodes.new("CompositorNodeGlare")
glow.inputs["Type"].default_value = "Fog Glow"
glow.inputs["Quality"].default_value = "High"
comp.links.new(comp.nodes.new("CompositorNodeRLayers").outputs[0],glow.inputs[0])
comp.links.new(glow.outputs[0],comp.nodes.new("NodeGroupOutput").inputs[0])
scene.render.filepath = "//flight.mp4"
bpy.ops.wm.save_as_mainfile(filepath=str(out/"flight.blend"),relative_remap=False)
