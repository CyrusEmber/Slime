"""Reversible Forward+ overlay for the pinned renderer."""
from pathlib import Path
import re


def apply_gel(root, sources, reverse):
    rd = root / 'servers/rendering/renderer_rd'
    fc = rd / 'forward_clustered/render_forward_clustered.cpp'
    text = sources[fc].decode() if fc in sources else fc.read_text(encoding='utf8')
    include = '#include "core/os/os.h" // Gel copy mode\n'
    text = text.replace(include, '')
    text = re.sub(r'\t// SLIME_SOLAR_BEGIN\n.*?\t// SLIME_SOLAR_END\n', '', text, flags=re.S)
    text = re.sub(r'\t// SLIME_BACKBUFFER_BEGIN\n.*?\t// SLIME_BACKBUFFER_END\n', '', text, flags=re.S)
    if 'SLIME_BACKBUFFER_' in text:
        raise ValueError("Check Forward+ screen resolve block")
    for channel, condition in (
        ("color", "scene_state.used_screen_texture || using_separate_specular || ce_pre_transparent_resolved_color"),
        ("depth", "scene_state.used_depth_texture || scene_state.used_normal_texture || using_separate_specular || "
                  "ce_needs_normal_roughness || ce_pre_transparent_resolved_depth"),
        ("color", "scene_state.used_screen_texture || global_surface_data.screen_texture_used"),
        ("depth", "scene_state.used_depth_texture || global_surface_data.depth_texture_used"),
    ):
        old = f"if ({condition}) {{"
        new = f"if (!slime_{channel} && ({condition})) {{"
        if text.count(old) + text.count(new) != 1:
            raise ValueError(f"Check MSAA backbuffer condition: {condition}")
        text = text.replace(new, old) if reverse else text.replace(old, new)
    resolve = '\tif (use_msaa) {\n\t\tRENDER_TIMESTAMP("Resolve MSAA");'
    if text.count(resolve) != 1 or 'SLIME_SOLAR_' in text:
        raise ValueError('Check Forward+ sky resolve')
    text = re.sub(r'\t\t// SLIME_GEL_BEGIN\n.*?\t\t// SLIME_GEL_END\n', '', text, flags=re.S)
    anchor = '\t\t_render_list_with_draw_list(&render_list_params, alpha_framebuffer,'
    if text.count(anchor) != 1 or 'SLIME_GEL_' in text:
        raise ValueError('Check Forward+ transparent pass')
    if not reverse:
        header = '#include "render_forward_clustered.h"'
        if text.count(header) != 1:
            raise ValueError('Check Forward+ includes')
        text = text.replace(header, include + header)
        solar = Path(__file__).with_name('solar_pass.cpp.inc').read_text(encoding='utf8')
        back = Path(__file__).with_name('opaque_resolve.cpp.inc').read_text(encoding='utf8')
        text = text.replace(resolve, solar.rstrip() + '\n\t' + back.strip() + '\n' + resolve)
        block = Path(__file__).with_suffix('.cpp.inc').read_text(encoding='utf8')
        text = text.replace(anchor, block.rstrip() + '\n' + anchor)
    sources[fc] = text.encode()
    for suffix in ('h', 'cpp'):
        path = rd / ('effects/copy_effects.' + suffix)
        text = sources[path].decode() if path in sources else path.read_text(encoding='utf8')
        start = text.index('make_mipmap(RID ')
        end = text.index(';', start) if suffix == 'h' else text.index('\n}', start)
        part = text[start:end]
        original = 'const Size2i &p_size)'
        changed = 'const Size2i &p_size, const Point2i &p_offset' + (' = Point2i()' if suffix == 'h' else '') + ')'
        pairs = [(original, changed)]
        if suffix == 'cpp':
            for i, axis in enumerate('xy'):
                key = f'copy.push_constant.section[{i}] = '
                pairs.append((key + '0;', key + f'copy.push_constant.target[{i}] = p_offset.{axis};'))
        for old, new in pairs:
            if part.count(old) + part.count(new) != 1:
                raise ValueError('Check mipmap compute offsets')
            part = part.replace(new, old) if reverse else part.replace(old, new)
        sources[path] = (text[:start] + part + text[end:]).encode()
