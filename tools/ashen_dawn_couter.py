"""Paired Morning Wings couters in the V4 arm coordinate frame (mm)."""
from hashlib import sha256
import json
from math import pi
from pathlib import Path
import sys

import bpy
import numpy as np
from numpy import cos, exp, sin

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ashen_dawn_clay as clay
from ashen_dawn_form import ease, grid, mix
from ashen_dawn_upper import sleeve


def couters(suit):
    suit.begin('14   Couter', 'L')
    t, u = grid(73, 165)
    a = .16+4.53*u
    if suit.detail:
        # Round off both lips beside the open inner elbow.
        a = a+.31*((1-u)**4-u**4)*(2*t-1)**2
    rear = exp(-((a-pi)/.84)**2)
    outer = exp(-((a-1.54)/.74)**2)
    taper = sin(pi*u)**.98
    top = 493+10.2*sin(a)-10.4*cos(a)**2-7.3*taper+4*(1-taper)
    bottom = 520+12*taper+21*rear+7*outer
    if suit.detail:
        bottom -= 10.3*exp(-((a-1.94)/.65)**2)
        top += 3.2*rear+4.1*exp(-((a-1.13)/.78)**2)
    h = mix(top, bottom, t)
    # Tuck the outside under the wing of the bracer and the upper lip
    # under the last lame. The olecranon takes the deeper part of the cup.
    belly = sin(pi*t)**1.4
    rise = ease((h-482-10*sin(a))/22)
    wing = ease((a-2.08)/.72)+ease((.96-a)/.75)
    stand = 3.75+rise*(.96*belly+rear*(1.7+9.2*belly)*wing)
    stand -= (1.1+.38*outer)*ease((h-498)/13)*outer
    stand -= 1.42*exp(-((a-2.43)/.37)**2)*ease((t-.72)/.26)
    if suit.detail:
        # Fair the rear cap into the side wings without disturbing the cuff seat.
        profile = 4.22+1.8*belly+10.4*exp(-((a-3.21)/.86)**2)*sin(pi*t)**1.12
        stand = mix(stand, profile, ease((a-2.59)/.565)*ease((h-483)/14))
        stand -= 1.1*ease((a-4.05)/.44)
        stand += 1.54*exp(-((a-2.45)/.38)**2)*ease((t-.69)/.23)
        stand -= 3.17*exp(-((a-1.80)/.57)**2)*(1-ease((a-1.95)/.40))*ease((t-.3)/.53)
    shell = suit.plate('Elbow cup', sleeve(a, h, stand), 1.92, wrap=False)
    suit.edge(shell, 'Couter crown', 0, 2.24)
    suit.edge(shell, 'Couter hem', 1, 2.28)
    v = np.linspace(.052, .951, 105)
    suit.sweep(shell, 'Elbow keel', .658-.046*(1-v)**2, v, 3.6+1.8*sin(pi*v), .98)
    if suit.detail:
        q = np.linspace(0, 1, 91)
        for side, span in ((-1, .285), (1, .189)):
            for j in range(2):
                u = .652+side*span*(.145+.855*q)-.011*j
                v = .82-.284*j-.318*q-.138*sin(q*pi)
                suit.sweep(shell, f'Couter vane {side} {j}', u, v,
                           1.88+1.52*sin(pi*q), .64, fade=.21)
        for end in (0, 1):
            v = np.linspace(.064, .932, 83)
            suit.line(shell, f'Inside lip {end}', np.full_like(v, end), v, 1.97, fade=.101)
    for j, point in enumerate((.096, .917)):
        suit.stud(shell, f'Couter pivot {j}', point, .5, 2.82, 1.32)
    suit.mirror()


BASES = {
    'assembly': ('v4', '58496e56e59ee5ff3fe260707b68c92a78ee87b19f41da5d70cb6d5a49ec0066'),
    'whole': ('v3', '2dcc9711da0f37febd43bdce9a59f4c2462cac3ac5cc003da8111f94df273cae'),
}


def build(part, stage):
    """Build an isolated couter or fit both saved couters to the approved suit."""
    if stage not in (1, 2) or part not in (*BASES, 'elbow_l', 'elbow_r'):
        raise ValueError((part, stage))
    home = clay.ROOT/'production/models/ashen_dawn'
    profile = home/'assembly' if part == 'assembly' else home/'parts'/part
    capture = json.loads((profile/'part.json').read_text(encoding='utf8'))['capture']
    if part in BASES:
        base = clay.pinned(part, *BASES[part])
        bpy.ops.wm.open_mainfile(filepath=str(base), load_ui=False, use_scripts=False)
        scene = bpy.context.scene
        for side in 'LR':
            source = 'elbow_'+side.lower()
            v = f'v{stage}'
            path = home/'parts'/source/'history'/v/'version.json'
            inputs = json.loads(path.read_text(encoding='utf8'))['inputs']
            digest = inputs['blend_sha256']
            label = '14   Couter.'+side
            project = clay.STORE/source/v/'model.blend'
            if not project.exists():
                current = home/'parts'/source/'latest'
                if json.loads((current/'revision.json').read_text())['version'] != v:
                    raise ValueError(f'Missing couter snapshot: {source}/{v}')
                project = current/'model.blend'
            if sha256(project.read_bytes()).hexdigest() != digest:
                raise ValueError(f'Changed couter: {source}/{v}')
            with bpy.data.libraries.load(str(project), link=False) as (_, dest):
                dest.collections = [label]
            group = dest.collections[0]
            scene.collection.children.link(group)
            group['source_version'] = f'ashen_dawn/{source}/{v}'
            group['source_sha256'] = digest
    else:
        scene = clay.studio(2, clay.REGIONS)
        couters(clay.Study(stage))
        other = 'R' if part.endswith('_l') else 'L'
        clay.drop(bpy.data.collections['14   Couter.'+other])
        scene['assembly_collection'] = '14   Couter.'+part[-1].upper()
    scene.name = f'{part} | couter {stage}'
    scene['couter_pass'] = stage
    scene['review'] = f'Morning Wings | couter {stage} | rest | pending'
    clay.frame(scene, part, capture)
    return scene
