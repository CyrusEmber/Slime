"""Read existing captures without modifying or publishing a visual round."""
import json
import re
from pathlib import Path


def galleries(root, shot, safe):
    groups = {}
    base = root / 'screenshots'

    def series(group, subject, folder, revisions, views, clip=None):
        versions = []
        for label, prefix in revisions:
            path = base / folder / prefix
            frames = {}
            for title, file in views.items():
                frame = shot(base / (prefix+file) if not folder else path / file)
                if frame:
                    frames[title] = frame
            movie = shot(path / clip) if clip else None
            if frames or movie:
                versions.append(dict(label=label, views=frames, video=movie[0] if movie else None,
                                     refs={}, pairs={}, id=path.relative_to(root).as_posix()))
        if len(versions) >= 2:
            groups.setdefault(group, []).append(dict(id=subject, name=subject, versions=versions[::-1]))

    def png(**views):
        return {name: file+'.png' for name, file in views.items()}

    space = '史莱姆'
    series(space, '空间 · 移动与眨眼', 'islet', [('眨眼 15', 'space_blink15'), ('漫游 15b', 'space_roam15b')],
           png(跟随='follow', 待机='idle_120', 岸边='shore', 下潜='dive'), 'space-slime.mp4')
    angles = png(正面='front', 侧面='side', 背面='back')
    series(space, '岩石 · 造型', 'rock_slime/reference_pass_01', [('调整前', 'before'), ('调整后', 'after')], angles)
    series(space, '岩石 · 材质与表情', 'rock_slime/reference_pass_02',
           [('石材', '02_stone'), ('表情', '03_face'), ('第 4 版', '04_final'), ('第 5 版', '05_final')], angles)
    series(space, '岩石 · 白模', 'rock_slime/reference_pass_03',
           [('调整前', 'clay_before'), ('调整后', 'clay_after')], angles)
    for actor, name in [('player', '玩家'), ('home', '家园')]:
        series(space, '油膜 · '+name, 'islet',
               [('基线 31', 'oilgel_base31'), ('试验 32', 'oilgel_trial32'),
                ('试验 33', 'oilgel_trial33'), ('评审 34', 'oilgel_review34')],
               {title: f'phase3_{actor}_{state}.png' for title, state in
                zip(('油膜', '接触', '扩散', '油滴', '变形', '耗尽', '干净'),
                    ('film', 'contact', 'spread', 'drops', 'resize', 'spent', 'clean'))})
    series(space, '水形态 · 水线', 'islet', [('基线', 'form_base16'), ('调整后', 'form_final16')],
           png(水线='split', 水上='above', 水下='below', 深水='deep', 空中='air'))
    series(space, '凝胶 · 吞食', '', [('调整前', 'gel_before_'), ('调整后', 'gel_final_')],
           png(静止='rest', 翻滚='roll', 果肉='pulp'))
    pcg = 'PCG 与材质'
    series(pcg, '岩石 · LOD', 'islet', [('调整前', 'rock_lod_1217_before'), ('初版', 'rock_lod_1217_first'),
                                   ('同机位', 'rock_lod_1217_matched')], png(近景='near', 出生点='spawn', 石墙='wall'))
    series(pcg, '岩石 · 材质烘焙', 'islet', [('原始', 'rock_bake_trial_original'), ('烘焙', 'rock_bake_trial_baked')],
           png(特写='close', 近景='near', 出生点='spawn'))
    series(pcg, '岛屿 · 光学', 'islet', [('基线', 'optics_pcg_base'), ('调整后', 'optics_pcg_final')], png(海岸='hero'))
    series(pcg, '营火 · 火芯', 'islet', [(f'第 {i} 版', f'fire_core_{i:02}') for i in range(1, 5)],
           png(游戏内='play', 侧面='side', 点燃='burn_01', 燃烧='burn_10'), 'fire_core.mp4')
    series('玩法功能', '守卫 · 庭院', 'islet', [('基线', 'guard_base')]+[(f'V{i}', f'guard_v{i}') for i in range(1, 4)],
           png(守卫='phase3_guards', 庭院='phase3_yard'), 'guard-demo.mp4')

    # Only names within the islet directory can come from round metadata.
    islet = base / 'islet'
    for meta in sorted(islet.glob('*/meta.json')) if safe(islet, root) else ():
        if not safe(meta, root):
            continue
        try:
            record = json.loads(meta.read_text(encoding='utf-8'))
            name, baseline, shots = record['label'], record['baseline'], record['shots']
            if name != meta.parent.name or not isinstance(shots, list) or name == baseline:
                continue
            if not isinstance(baseline, str) or not re.fullmatch(r'[\w-]+', baseline):
                continue
            if shots == ['all']:
                index = meta.parent / 'shots.json'
                if not safe(index, root):
                    continue
                shots = json.loads(index.read_text(encoding='utf-8'))
            views = {v: v+'.png' for v in shots if isinstance(v, str) and re.fullmatch(r'[\w-]+', v)}
        except (OSError, ValueError, TypeError, KeyError):
            continue
        series('视觉轮次', name, 'islet', [('基线 · '+baseline, baseline), ('候选 · '+name, name)], views)

    # Explicit opt-in for new comparisons. Never crawl arbitrary output trees.
    custom = base / 'review'
    if safe(custom, root) and custom.is_dir():
        for subject in sorted(custom.iterdir()):
            if not safe(subject, root) or not subject.is_dir():
                continue
            versions, views = [], {}
            for path in subject.iterdir():
                if not re.fullmatch(r'v[0-9]+', path.name) or not safe(path, root) or not path.is_dir():
                    continue
                versions.append((path.name, path.name))
                for image in sorted(path.iterdir()):
                    if image.suffix.lower() in ('.png', '.jpg', '.webp'):
                        views[image.name] = image.name
            versions.sort(key=lambda item: int(item[0][1:]))
            series('自定义对比', subject.name, Path('review') / subject.name, versions, views, 'motion.mp4')

    return [dict(id='review-'+name, name=name, gallery=True, parts=parts, counts=dict(total=0))
            for name, parts in groups.items()]
