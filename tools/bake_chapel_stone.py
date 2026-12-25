"""Cycles bake. Pass a scratch PNG path after --, then run pack_chapel_stone.gd."""

import math
import sys

import bpy


def bake(path):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    scene.render.bake.margin = 0
    bpy.ops.mesh.primitive_plane_add()
    plane = bpy.context.object
    material = bpy.data.materials.new("Chapel limestone")
    material.use_nodes = True
    plane.data.materials.append(material)
    nodes = material.node_tree.nodes
    link = material.node_tree.links.new
    nodes.clear()

    def math_node(op, a, b=None):
        node = nodes.new("ShaderNodeMath")
        node.operation = op
        link(a, node.inputs[0])
        if isinstance(b, float):
            node.inputs[1].default_value = b
        elif b is not None:
            link(b, node.inputs[1])
        return node.outputs[0]

    # Two circles in 4D give equal scale and continuous slopes across both seams.
    xy = nodes.new("ShaderNodeSeparateXYZ")
    link(nodes.new("ShaderNodeTexCoord").outputs["UV"], xy.inputs[0])
    u, v = [math_node("MULTIPLY", xy.outputs[i], math.tau) for i in range(2)]
    xyz = nodes.new("ShaderNodeCombineXYZ")
    link(math_node("SINE", u), xyz.inputs[0])
    link(math_node("COSINE", u), xyz.inputs[1])
    link(math_node("SINE", v), xyz.inputs[2])
    w = math_node("COSINE", v)

    def noise(scale, detail):
        node = nodes.new("ShaderNodeTexNoise")
        node.noise_dimensions = "4D"
        link(xyz.outputs[0], node.inputs["Vector"])
        link(w, node.inputs["W"])
        node.inputs["Scale"].default_value = scale
        node.inputs["Detail"].default_value = detail
        node.inputs["Roughness"].default_value = 0.62
        return node.outputs["Fac"]

    strata = noise(1.45, 6)
    grit = noise(26, 2)
    pores = math_node("MAXIMUM", math_node("SUBTRACT", grit, 0.55), 0.0)
    pigment = math_node("SUBTRACT", math_node("ADD", strata, 0.05),
                        math_node("MULTIPLY", pores, 2.3))
    rough = math_node("ADD", math_node("MULTIPLY", grit, 0.6), 0.55)
    packed = nodes.new("ShaderNodeCombineXYZ")
    link(pigment, packed.inputs[0])
    link(rough, packed.inputs[1])
    emission = nodes.new("ShaderNodeEmission")
    link(packed.outputs[0], emission.inputs[0])
    link(emission.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])

    image = bpy.data.images.new("Pigment + roughness", 512, 512, alpha=False)
    image.colorspace_settings.name = "Non-Color"
    target = nodes.new("ShaderNodeTexImage")
    target.image = image
    nodes.active = target
    bpy.ops.object.bake(type="EMIT")
    image.filepath_raw = path
    image.file_format = "PNG"
    image.save()


bake(sys.argv[sys.argv.index("--") + 1])
