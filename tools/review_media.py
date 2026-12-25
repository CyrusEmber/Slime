"""Read existing captures without modifying or publishing a visual round."""
import json
import re
from pathlib import Path


SHORELINE_VIEWS = {
    '沙滩水线 1': '022.png', '沙滩水线 2': '067.png',
    '浅滩礁石 1': '112.png', '浅滩礁石 2': '157.png',
    '湿沙边缘 1': '202.png', '湿沙边缘 2': '247.png',
}
SHAFT_VIEWS = {
    '仰望水面': '117.png', '逆光': '096.png', '侧光': '075.png', '深水': '141.png',
    '浅水': '054.png', '入水': '023.png', '出水': '167.png', '水上': '001.png',
}
WATER_SWEEP_VIEWS = {
    '浅滩': '012.png', '冲滩': '038.png', '近景': '054.png', '转向': '065.png',
    '中景': '076.png', '海岸': '086.png', '远景': '094.png', '远海': '103.png',
    '水下': '111.png', '光柱': '128.png', '仰视': '144.png', '水面背面': '154.png',
    '水线': '164.png', '出水': '174.png',
}
WATER_TRAVEL_VIEWS = {
    '王国': '012.png', '城门': '029.png', '离开': '042.png', '城内': '056.png',
    '移动': '068.png', '穿行': '081.png', '接近海岸': '093.png', '浅水': '109.png',
    '岸线': '128.png', '海边': '143.png', '转向远海': '158.png', '海面': '171.png',
}
BUOYANCY_VIEWS = {
    '浮木近景': '132.png', '离岸': '138.png', '漂移': '149.png', '回摆': '162.png',
    '水下折射': '178.png', '接近': '130.png', '远海': '105.png', '远景': '124.png',
    '遮挡': '025.png', '唤醒前': '087.png',
}
ENVIRONMENT_REVIEWS = {
    '20261222-230415-water-grid': ('水体 · 远景网格同步', {
        '远景平移': '088.png', '进入远景': '038.png', '海面': '058.png', '移动': '071.png',
        '远处岸线': '102.png', '远海': '121.png', '切换前': '139.png', '接近': '151.png',
        '近景': '178.png', '遮挡': '025.png',
    }),
    '20261222-213000-center-drift': ('水体 · 浮木单点浮力', BUOYANCY_VIEWS),
    '20261222-192440-water-buoyancy': ('水体 · 远处浮木与局部浮力', BUOYANCY_VIEWS),
    '20261222-180824-hidden-water': ('水体 · 遮挡刷新 15 Hz 与 5 Hz', WATER_TRAVEL_VIEWS),
    '20261222-172559-wet-edge': ('浅水 · 湿沙边缘平滑', {
        '斜岸': '012.png', '退水': '042.png', '礁石': '072.png', '湿痕': '102.png',
        '近景': '132.png', '涨水': '162.png',
    }),
    '20261222-173300-water-schedule': ('水体 · 王国到海岸', WATER_TRAVEL_VIEWS),
    '20261222-165134-shallow-coverage': ('浅水 · 有效区域调度', WATER_SWEEP_VIEWS),
    '20261222-160026-water-visibility': ('水体 · 浅滩分块与水下绘制', WATER_SWEEP_VIEWS),
    '20261222-153607-underwater-specialization': ('水下 · 深水专用着色', SHAFT_VIEWS),
    '20261222-151211-underwater-render': ('水下 · 渲染优化', SHAFT_VIEWS),
    '20261222-150130-water-sunbeams': ('水下 · 三束柔光', SHAFT_VIEWS),
    '20261222-143656-underwater-shafts': ('水下 · 阳光光柱', SHAFT_VIEWS),
    '20261221-wet-sand-aa': ('浅水 · 湿沙抗锯齿', SHORELINE_VIEWS),
    '20261221-183713-shallow-steps': ('浅水 · 平流与波峰', SHORELINE_VIEWS),
    '20261221-182527-water-shoreline': ('浅水 · 岸线近景', SHORELINE_VIEWS),
    '20261221-181023-water-shallow': ('浅水 · 远近景', {str(i): f'{i}.png' for i in range(10)}),
}


HERO1_PART_VIEWS = dict(全身='front.png', 头盔兜帽='face.png', 胸甲='chest.png', 臂甲='arm.png',
                        手甲='hands.png', 腰甲='belt.png', 腿甲='legs.png', 战靴='boots.png',
                        背面披风='back.png', 剑与护手='sword.png')

HERO1_REVIEWS = {
    'game_hero1_steel_ao': ('全身铠甲 · 钢材烘焙与分组 AO', '20261222-145820-hero1-finish-ao'),
    'game_hero1_shoulders': ('肩甲 · 握剑与挥剑跟随', '20261222-145819-hero1-shoulder-grip'),
    'game_hero1_lighting': ('全身铠甲 · 原画与实机打光', '20261222-143410-hero1-armor-light'),
    'game_hero1_material_polish': ('全身铠甲 · 材质与补光', '20261222-124056-hero1-material-polish'),
    'game_vespers_split': ('晚祷 V14 · 分体剑身减面与重构', '20261221-163915-hero1-vespers-v14-lod'),
    'game_hero1_reflections': ('全身铠甲 · 金属环境反射', '20261221-011936-hero1-reflections'),
    'game_hero1_ao': ('全身铠甲 · AO 环境遮蔽烘焙', '20261221-010702-hero1-armor-ao'),
    'game_hero1_palette': ('全身色调 · 暗金、酒红与长剑', '20261221-004812-hero1-palette'),
    'game_hero1_finish_art': ('胸甲 · 原画与材质对照', '20261221-001600-hero1-chest-art'),
    'game_hero1_finish': ('胸甲材质 · 暗金、磨损与锻打', '20261221-000900-hero1-chest-finish'),
    'game_hero1_cuirass': ('胸甲前片 · 高模细节烘焙', '20261220-234900-hero1-cuirass-bake'),
    'game_hero1_scores': ('铠甲 · 细划痕恢复', '20261220-234000-hero1-armor-scores'),
    'game_hero1_compact': ('全身铠甲 · 金边与磨损减面', '20261220-233510-hero1-armor-compact'),
    'game_hero1_armor': ('全身铠甲 · 自适应减面', '20261220-233100-hero1-armor-adaptive'),
    'game_vespers_fittings': ('长剑 2 万面 · 交叉缠带与护手金属环', '20261220-230000-hero1-vespers-fittings'),
    'game_vespers_adaptive': ('长剑 2 万面 · 护手尖翼与剑首凹槽', '20261220-225000-hero1-vespers-adaptive'),
    'game_vespers_lod': ('长剑 · 整剑减面与裂缝反光', '20261220-223110-hero1-vespers-glint'),
    'game_vespers_bake': ('长剑 · 源头低模与高模烘焙', '20261220-220830-hero1-vespers-guard'),
    'game_hero1_parts': ('全身装备 · 分部件减面', '20261220-213740-hero1-parts-brow'),
    'game_pauldron_detail': ('右肩甲 10% · 高光与金边', '20261220-212515-hero1-pauldron-inlay-detail'),
    'game_pauldron_inlay_lod': ('右肩甲减面 · 保留金线', '20261220-212031-hero1-pauldron-inlay-lod'),
    'game_pauldron_gold': ('右肩甲 · 金线还原', '20261220-203115-hero1-pauldron-gold-aa'),
    'game_pauldron_reduction': ('右肩甲减面 · 金边与高光', '20261220-201639-hero1-pauldron'),
    'game_cape_hood_relief': ('粗亚麻兜帽 · 后脑暗带', '20261220-200328-hero1-hood-relief'),
    'game_cape_continuous': ('粗亚麻兜帽 · 消除残留中线', '20261220-200112-hero1-hood-continuous'),
    'game_cape_hood_seam': ('粗亚麻兜帽 · 后脑与帽口', '20261220-195446-hero1-hood-seam'),
    'game_cape_linen': ('兜帽、肩披与披风 · 粗亚麻', '20261220-194159-hero1-linen'),
    'game_cape_paired': ('披风减面 · 10% 双层修正', '20261220-192549-hero1-cape-paired'),
    'game_cape_reduction': ('披风减面 · 五档对比', '20261220-191953-hero1-cape-reduction'),
    'game_gpu_final': ('骑士近景 · GPU 对比', '20261220-044220-hero1-gpu-final'),
    'game_gpu_cache': ('2.1 · 顶点与索引缓存', '20261220-041607-hero1-gpu-cache'),
    'game_gpu_cull': ('2.2 · 封闭零件背面剔除', '20261220-041608-hero1-gpu-cull'),
    'game_gpu_shadow': ('2.3 · 全精度投影网格', '20261220-041609-hero1-gpu-shadow'),
    'game_gpu_weather': ('2.4 · 盔甲天气着色', '20261220-041610-hero1-gpu-weather'),
    'game_hood_island': ('盔甲与兜帽 · 岛屿', '20261220-021400-hero1-metal-collar-island'),
    'game_hood': ('盔甲与兜帽 · 跑动', '20261220-021401-hero1-metal-collar-run'),
    'game_assembly_island': ('装配切换 · 岛屿', '20261220-012944-hero1-assembly-island'),
    'game_halo': ('光圈与面部暗影 · 初版', '20261219-225455-hero1-run-ember'),
    'game_island': ('岛屿站位', '20261219-225922-hero1-island-clearance'),
    'game_arrival': ('初次登岛', '20261219-225147-hero1-island-ember'),
}

PREVIOUS_HOODS = {
    'game_hood': {
        '暗影': '20261220-011707-hero1-shade-run',
        '帽口': '20261220-010623-hero1-hem-run',
        '羊毛': '20261220-001807-hero1-wool-run',
        '垂褶': '20261219-234827-hero1-hood-drape',
        '早期': '20261219-232924-hero1-hood-aureole',
    },
    'game_hood_island': {
        '装配后': '20261220-012945-hero1-assembly-hood',
        '装配前': '20261220-011708-hero1-shade-island',
        '帽口': '20261220-010624-hero1-hem-island',
        '羊毛': '20261220-001808-hero1-wool-island',
        '垂褶': '20261219-234828-hero1-hood-island',
        '早期': '20261219-232925-hero1-island-aureole',
    },
}

WOOL_TRIALS = [
    ('新垂褶 · 原材质', 'drape'),
    ('短绒 · Rim', 'rim'),
    ('短绒 · Charlie', 'caban'),
    ('人字纹 · Charlie', 'herringbone'),
    ('短绒 · 五层绒毛', 'shell'),
    ('短绒 · 独立毛丝', 'fibres'),
]


CHEST_REFLECTION_BOX = [1420, 470, 1490, 955]


def finish_art(root, shot, safe, watch, views):
    folder = root / 'ref/models/hero1/artwork'
    result = {}
    for title, file, label, crop, frame in [
        ('胸甲原画', 'Tripo-v5-final-HD/01-front.png', '纯铠甲 V5', [277, 245, 386, 368], [753, 0, 2340, 2160]),
        ('定稿胸甲', '定稿四视图-V3/01-front.png', '定稿 V3', [350, 293, 350, 236], [673, 245, 2494, 1830]),
        ('胸甲反光特写', '定稿四视图-V3/01-front.png', '定稿 V3 · 正视', [350, 293, 350, 236], CHEST_REFLECTION_BOX),
        ('全身定稿', '定稿四视图-V3/01-front.png', '定稿 V3', [42, 0, 940, 1490], [1220, 0, 1400, 2160]),
        ('披风背面', '定稿四视图-V3/04-back.png', '定稿 V3', [42, 0, 940, 1490], [1220, 0, 1400, 2160]),
    ]:
        if title not in views:
            continue
        path = folder / file
        if safe(path, root):
            if watch:
                watch(path)
            image = shot(path, crop)
            if image:
                result[title] = dict(art=image, crop=frame, label=label)
    return result


def armor_art(root, shot, safe, watch, key, views):
    # Display crops only. The original drawing has open arms, the island pose holds Vespers.
    folder = root / 'ref/models/hero1/artwork/定稿四视图-V3'
    front, back = '01-front.png', '04-back.png'
    body = [480, 0, 1440, 2160]
    full = [0, 0, 1024, 1536]
    if key in ('game_hero1_lighting', 'game_hero1_steel_ao', 'game_hero1_shoulders'):
        frames = {
            '全身': (front, [0, 0, 1024, 1472], [480, 80, 1440, 2070]),
            '左侧': ('02-left.png', full, body),
            '右侧': ('03-right.png', full, body),
            '背面披风': (back, full, body),
            '头盔兜帽': (front, [320, 14, 384, 384], [120, 0, 2160, 2160]),
            '胸甲': (front, [194, 120, 636, 570], [0, 0, 2400, 2160]),
            '腿甲': (front, [196, 608, 632, 900], [442, 0, 1516, 2160]),
        }
    else:
        frames = {
            '全身': (front, [42, 0, 940, 1410], body),
            '背面披风': (back, [32, 0, 960, 1440], body),
            '头盔兜帽': (front, [330, 34, 364, 364], [120, 0, 2160, 2160]),
            '胸甲': (front, [226, 166, 572, 514], [0, 0, 2400, 2160]),
            '臂甲': ('03-right.png', [345, 222, 400, 600], body),
            '手甲': (front, [166, 484, 226, 268], [500, 0, 1400, 1660]),
            '腰甲': (front, [280, 427, 464, 418], [0, 0, 2400, 2160]),
            '腿甲': (front, [195, 632, 634, 570], [0, 0, 2400, 2160]),
            '战靴': (front, [248, 1040, 528, 476], [0, 0, 2400, 2160]),
        }
    result = {}
    for title, (source, crop, frame) in frames.items():
        path = folder / source
        if title not in views or not safe(path, root):
            continue
        if watch:
            watch(path)
        art = shot(path, crop)
        if art:
            result[title] = dict(art=art, crop=frame, label='定稿 V3')
    return result


def hood_art(root, shot, safe, watch, island):
    folder = root / 'ref/models/hero1/artwork/定稿四视图-V3'
    # Display crops only. The reference links still open the full original.
    result = {}
    for view, name, y, size in [('正面', '01-front', 90, 532), ('侧面', '02-left', 60, 584),
                                ('背面', '04-back', 34, 594)]:
        path = folder / (name+'.png')
        if not safe(path, root):
            continue
        if watch:
            watch(path)
        art = shot(path, [343, 16, 338, 338])
        if art:
            if island:
                # Match the crown and chin of the head-on design at the island FOV.
                y, size = (50, 600) if view == '正面' else (0, 720)
            box = [640-size//2, y, size, size]
            result[view] = dict(art=art, crop=box)
    return result


def _versions(root, shot, safe, folder, revisions, views, clip, menu, watch):
    base = root / 'screenshots'
    versions = []
    for label, prefix in revisions:
        path = base / folder / prefix
        if watch and folder and safe(path, root):
            watch(path)
        frames = {}
        for title, file in views.items():
            frame = shot(base / (prefix+file) if not folder else path / file)
            if frame:
                frames[title] = frame
                if menu:
                    break
        movie = shot(path / clip) if clip and not (menu and frames) else None
        if frames or movie:
            versions.append(dict(label=label, views=frames, video=movie[0] if movie else None,
                                 refs={}, pairs={}, id=path.relative_to(root).as_posix()))
    return versions[::-1]


def hero1_reviews(root, shot, safe, *, subject_id=None, menu=False, watch=None):
    # Game captures share Hero1's directory, but never enter its model revision history.
    parts = []
    default_shots = dict(正面='front.png', 半身='bust.png', 全身='body.png', 斜视='oblique.png',
                         侧面='side.png', 背面='back.png', 主场景='play.png')
    for key, (name, folder) in HERO1_REVIEWS.items():
        if subject_id and subject_id != key:
            continue
        armor = key in ('game_hero1_armor', 'game_hero1_compact', 'game_hero1_scores')
        plates = key in ('game_hero1_ao', 'game_hero1_reflections')
        finish = plates or key in ('game_hero1_palette', 'game_hero1_finish_art', 'game_hero1_finish')
        if armor or finish or key in ('game_hero1_cuirass', 'game_vespers_fittings', 'game_vespers_adaptive', 'game_vespers_lod', 'game_hero1_parts',
                   'game_cape_reduction', 'game_cape_paired', 'game_pauldron_reduction',
                   'game_pauldron_inlay_lod', 'game_pauldron_detail'):
            # The board opens the last entry on A and the first on B.
            trials = [('原版 · 401,900 面', 'p100'), ('5% · 20,094 面', 'p5'),
                      ('10% · 40,190 面', 'p10'), ('50% · 200,948 面', 'p50'),
                      ('25% · 100,474 面', 'p25')]
            shots = dict(背面='back.png', 肩背褶皱='folds.png', 中段破口='hem.png', 下摆='tips.png')
            if key == 'game_cape_paired':
                trials = [('原版 · 401,900 面', 'p100'), ('旧 10% · 40,190 面', 'p110'),
                          ('25% · 100,474 面', 'p25'), ('新 10% · 40,188 面', 'p10')]
                shots['飘动快照'] = 'wind.png'
            clip = None
            if key in ('game_pauldron_reduction', 'game_pauldron_inlay_lod', 'game_pauldron_detail'):
                trials = [('原版 · 149,560 面', 'p100'), ('主片 5% · 20,660 面', 'p5'),
                          ('主片 10% · 27,444 面', 'p10'), ('主片 25% · 47,796 面', 'p25')]
                if key == 'game_pauldron_inlay_lod':
                    trials = [('原版 · 149,560 面', 'p100'), ('主片 25% · 47,798 面', 'p25'),
                              ('主片 10% · 27,444 面', 'p10')]
                if key == 'game_pauldron_detail':
                    trials = [('原版 · 149,560 面', 'p100'), ('上轮 10% · 27,444 面', 'prev'),
                              ('新 10% · 27,444 面', 'p10')]
                shots = dict(侧面高光='03-side.png', 正面='01-front.png', 斜前方='02-angle.png',
                             背面='04-back.png', 半身='05-play.png')
                clip = 'motion.mp4'
            if plates:
                trials = [('当前版 · 未烘焙', 'v1'), ('全身铠甲 · AO 烘焙', 'v3')]
                shots = dict(全身='body.png', 游戏距离='play.png', 持剑近景='worn.png',
                             肩甲='shoulder.png', 腰甲='waist.png', 腿甲='leg.png', 披风背面='back.png')
                if key == 'game_hero1_reflections':
                    trials = [('AO 烘焙版', 'v1'), ('AO ＋ 环境反射', 'v4')]
                    shots = dict(胸肩反光='steel.png', 斜侧反光='oblique.png', **shots)
                clip = 'motion.mp4'
            if key == 'game_hero1_palette':
                trials = [('原版', 'v1'), ('1–2 · 暗金与暖黑甲面', 's2'),
                          ('3–4 · 明暗分区与酒红亚麻', 's4b'), ('5–6 · 甲面反光与长剑', 'sunset')]
                shots = dict(全身='body.png', 游戏距离='play.png', 持剑近景='worn.png',
                             披风背面='back.png', 剑身与腿甲='blade.png')
                clip = 'motion.mp4'
            if key in ('game_hero1_finish', 'game_hero1_finish_art'):
                trials = [('A · 游戏原版', 'A'), ('B · 暗金分级', 'B'),
                          ('C · 暗金与局部磨损', 'C'), ('D · 磨损、锻打与拉丝', 'D')]
                shots = dict(全身='body.png', 游戏距离='play.png', 持剑近景='worn.png',
                             胸甲正面='front.png', 斜侧高光='glint.png', 金线与拉丝='grain.png', 下沿磨损='edge.png')
                clip = 'motion.mp4'
            if key == 'game_hero1_cuirass':
                trials = [('原版 · 124,315 面', 'original'), ('当前减面 · 32,337 面', 'current'),
                          ('低模烘焙 · 4,200 面', 'baked')]
                shots = dict(正面='front.png', 斜侧='side.png', 金线='gold.png', 划痕='wear.png',
                             下沿='rim.png', 持剑='worn.png')
                clip = 'motion.mp4'
            if armor or key == 'game_hero1_parts':
                trials = [('原版 · 3,327,398 面', 'p100'), ('目标 25% · 1,616,664 面', 'p25'),
                          ('目标 10% · 1,325,774 面', 'p10')]
                shots = HERO1_PART_VIEWS
                if armor:
                    trials = [('原版全身 · 3,327,398 面', 'p100'), ('上轮全身 · 1,325,774 面', 'prev'),
                              ('铠甲自适应 · 全身 1,376,170 面', 'p10')]
                    if key == 'game_hero1_compact':
                        trials = [('原版全身 · 3,327,398 面', 'p100'), ('上轮全身 · 1,376,170 面', 'prev'),
                                  ('铠甲减面 · 全身 1,000,157 面', 'p10')]
                    if key == 'game_hero1_scores':
                        trials = [('原版全身 · 3,327,398 面', 'p100'), ('上轮全身 · 1,000,157 面', 'prev'),
                                  ('恢复细划痕 · 全身 1,009,960 面', 'p10')]
                    shots = dict(胸甲='chest.png', 臂甲='arm.png', 手甲='hands.png', 腰甲='belt.png',
                                 腿甲='legs.png', 战靴='boots.png', 头盔='face.png', 全身='front.png')
                clip = 'motion.mp4'
            if key in ('game_vespers_lod', 'game_vespers_adaptive', 'game_vespers_fittings'):
                trials = [('原版 · 291,208 面', 'v1'), ('上轮 · 130,262 面', 'v2'),
                          ('1 万档 · 9,594 面', '10000'), ('2 万档 · 19,694 面', '20000')]
                if key == 'game_vespers_adaptive':
                    trials = [('原版 · 291,208 面', 'v1'), ('上轮 · 19,694 面', 'prev'),
                              ('自适应 · 19,756 面', '20000')]
                if key == 'game_vespers_fittings':
                    trials = [('原版 · 291,208 面', 'v1'), ('上轮 · 19,756 面', 'prev'),
                              ('整剑自适应 · 19,998 面', '20000')]
                shots = dict(剑身='steel.png', 全剑='whole.png', 剑尖='tip.png', 反面='reverse.png',
                             斜侧刃脊='ridge.png', 护手='guard.png', 完整护手='cross.png', 握柄剑首='hilt.png',
                             残阳点燃='heat.png', 持剑='worn.png')
                clip = 'motion.mp4'
            versions = _versions(root, shot, safe, Path('review') / folder, trials, shots, clip, menu, watch)
            if key == 'game_hero1_finish_art':
                previous = Path('review') / HERO1_REVIEWS['game_hero1_finish'][1]
                versions = _versions(root, shot, safe, previous, trials, shots, clip, menu, watch)
                extra = [('E · 烟灰钢与细金纹', 'E')]
                versions = _versions(root, shot, safe, Path('review') / folder, extra, shots, clip, menu, watch) + versions
                trials += extra
            if len(versions) == len(trials):
                if finish and not menu:
                    for version in versions:
                        views = version['views']
                        if not {'全身', '游戏距离'} <= views.keys():
                            continue
                        version['views'] = {
                            '全身近看': [views['全身'][0], [1220, 0, 1400, 2160]],
                            '游戏距离': views['游戏距离'],
                            '游戏距离放大': [views['游戏距离'][0], [1500, 710, 840, 750]],
                            **views,
                        }
                        if plates:
                            for name, source, box in [
                                ('胸甲反光特写', '胸肩反光', CHEST_REFLECTION_BOX),
                                ('肩峰反光特写', '斜侧反光', [1720, 295, 965, 890]),
                                ('肩甲下沿', '肩甲', [1080, 430, 1430, 1080]),
                                ('腰甲叠片', '腰甲', [1130, 40, 1380, 1300]),
                                ('膝甲接缝', '腿甲', [1320, 360, 1240, 1140]),
                                ('手甲与胸甲', '持剑近景', [1260, 880, 1270, 1060]),
                            ]:
                                if source in views:
                                    version['views'][name] = [views[source][0], box]
                        if plates or key == 'game_hero1_palette':
                            version['views'] = {'全身定稿': views['全身'], **version['views']}
                        if key == 'game_hero1_finish_art' and '胸甲正面' in views:
                            version['views'] = {
                                '胸甲原画': views['胸甲正面'], '定稿胸甲': views['胸甲正面'],
                                '全身定稿': views['全身'], **version['views'],
                            }
                if armor and not menu:
                    for version in versions:
                        views = version['views']
                        version['views'] = {
                            '左肩高光': [views['胸甲'][0], [1680, 410, 710, 690]],
                            '胫甲金线': [views['战靴'][0], [1600, 620, 780, 820]],
                            '腰甲折边': [views['腰甲'][0], [490, 920, 880, 670]],
                            **views,
                        }
                        if key == 'game_hero1_scores':
                            version['views'] = {
                                '靴边细痕': [views['战靴'][0], [1960, 1380, 290, 230]],
                                '腕侧斜痕': [views['手甲'][0], [650, 875, 290, 230]],
                                '侧甲划痕': [views['臂甲'][0], [1360, 1380, 290, 230]],
                                **version['views'],
                            }
                if key in ('game_vespers_lod', 'game_vespers_adaptive', 'game_vespers_fittings') and not menu:
                    for version in versions:
                        steel = version['views'].get('剑身')
                        if steel:
                            version['views']['裂缝特写'] = [steel[0], [1120, 660, 1060, 860]]
                        for title, source, crop in [('护手尖翼', '完整护手', [1450, 44, 870, 878]),
                                                    ('剑首凹槽', '握柄剑首', [2160, 680, 920, 800])]:
                            frame = version['views'].get(source)
                            if frame:
                                version['views'][title] = [frame[0], crop]
                        if key == 'game_vespers_adaptive':
                            views = version['views']
                            version['views'] = {k: views[k] for k in ('护手尖翼', '剑首凹槽', *views) if k in views}
                        if key == 'game_vespers_fittings':
                            views = version['views']
                            version['views'] = {
                                '交叉缠带': [views['握柄剑首'][0], [660, 750, 1490, 620]],
                                '中央金属环': [views['护手'][0], [2480, 520, 1150, 1150]],
                                **views,
                            }
                if key == 'game_pauldron_detail' and not menu:
                    for version in versions:
                        side = version['views'].get('侧面高光')
                        if side:
                            version['views'] = {'高光特写': [side[0], [1160, 850, 590, 560]],
                                                '金边转角': [side[0], [610, 1000, 470, 420]],
                                                **version['views']}
                part = dict(id=key, name=name, gallery=True)
                if not menu:
                    part['versions'] = versions
                    if plates or key in ('game_hero1_finish_art', 'game_hero1_palette'):
                        part['artwork'] = finish_art(root, shot, safe, watch, versions[0]['views'])
                parts.append(part)
            continue
        gpu = key.startswith('game_gpu_')
        shots = dict(胸甲='02-chest.png', 全身='01-front.png', 手甲='03-hand.png', 披风='04-back.png',
                     湿润='05-rain.png', 积雪='06-snow.png', 挥剑='07-swing.png', 收剑='08-return.png') if gpu else default_shots
        if key == 'game_hero1_material_polish':
            shots = HERO1_PART_VIEWS
        if key == 'game_hero1_shoulders':
            shots = dict(胸甲='chest.png', 蓄力='wind.png', 横斩='cut.png', 收势='end.png', 复位='return.png')
        if key in ('game_hero1_lighting', 'game_hero1_steel_ao'):
            shots = dict(全身='front.png', 胸甲='chest.png', 头盔兜帽='face.png', 腿甲='legs.png',
                         左侧='left.png', 右侧='right.png', 背面披风='back.png', 游戏距离='play.png')
        if key == 'game_gpu_final':
            shots.update(单测胸甲='solo-chest.png', 单测披风='solo-back.png')
        if key == 'game_vespers_bake':
            shots = dict(剑身='steel.png', 全剑='whole.png', 剑尖='tip.png', 反面='reverse.png',
                         斜侧刃脊='ridge.png', 护手='guard.png', 残阳点燃='heat.png', 持剑='worn.png')
        if key == 'game_vespers_split':
            shots = dict(完整剑身='037.png', 断剑='000.png', 起手='020.png', 横斩='049.png',
                         余火='061.png', 收势='086.png', 重构='114.png', 成形='125.png', 冷却='143.png')
        if key == 'game_pauldron_gold':
            shots = dict(正面='01-front.png', 斜前方='02-angle.png', 侧面='03-side.png', 背面='04-back.png', 半身='05-play.png')
        if key in ('game_cape_hood_seam', 'game_cape_continuous', 'game_cape_hood_relief'):
            shots = dict(后脑='01-back.png', 斜后方='02-angle.png', 帽口包边='03-hood.png', 正面针脚='04-front.png')
        if key == 'game_cape_linen':
            shots = dict(肩披衔接='02-mantle.png', 兜帽='01-hood.png', 披风='03-cape.png',
                         织纹微距='06-weave.png', 正面='05-front.png', 背面='04-back.png')
        versions = []
        for title, capture in [('', folder), *PREVIOUS_HOODS.get(key, {}).items()]:
            if menu and versions:
                break
            prefix = title + ' · ' if versions else ''
            pair = _versions(root, shot, safe, Path('review') / capture, [(prefix+v, v) for v in ('v1', 'v2')],
                             shots, 'motion.mp4', menu, watch)
            if len(pair) == 2:
                if key == 'game_vespers_split':
                    pair[0]['caption'], pair[1]['caption'] = '游戏版 · 19,804 面', 'V14 高模 · 1,111,010 面'
                if key == 'game_vespers_bake':
                    pair[0]['caption'], pair[1]['caption'] = '低模烘焙 · 130,262 面', '原版 · 291,208 面'
                if key == 'game_pauldron_gold':
                    pair[0]['caption'], pair[1]['caption'] = '还原金线', '原材质'
                if key == 'game_cape_hood_relief' and not menu:
                    pair[0]['caption'], pair[1]['caption'] = '平滑后脑', '上轮无中缝'
                    for version in pair:
                        back = version['views'].get('后脑')
                        if back:
                            version['views'] = {'暗带特写': [back[0], [860, 530, 680, 850]], **version['views']}
                if key == 'game_cape_continuous':
                    pair[0]['caption'], pair[1]['caption'] = '无中缝 · 保留包边', '上轮粗亚麻'
                if key == 'game_cape_hood_seam':
                    pair[0]['caption'], pair[1]['caption'] = '去除后脑中缝 · 淡针脚', '原粗亚麻'
                if key == 'game_cape_linen':
                    pair[0]['caption'], pair[1]['caption'] = '粗亚麻', '原材质'
                versions.extend(pair)
                if not menu and title == '羊毛':
                    versions.extend(_versions(root, shot, safe, Path('review') / capture,
                                              reversed(WOOL_TRIALS), default_shots, 'motion.mp4', menu, watch))
        if versions:
            part = dict(id=key, name=name, gallery=True)
            if not menu:
                if key == 'game_assembly_island':
                    # The board opens the first and last versions as the matched pair.
                    versions[1:1] = _versions(root, shot, safe, Path('review') / folder,
                                              [('持剑 · 环绕', 'vespers')], default_shots, 'motion.mp4', menu, watch)
                part['versions'] = versions
                if gpu:
                    perf = root/'screenshots/review'/folder/'gpu.json'
                    if safe(perf, root) and perf.is_file():
                        if watch:
                            watch(perf)
                        samples = json.loads(perf.read_text(encoding='utf-8'))
                        part['benchmark'] = {k: samples[k] for k in ('device', 'resolution', 'preset', 'frames', 'shadows')
                                             if k in samples}
                        for version in versions:
                            version['gpu'] = samples['results'][version['label']]
                            version['caption'] = samples.get('captions', {}).get(version['label'])
                if key in PREVIOUS_HOODS:
                    part['artwork'] = hood_art(root, shot, safe, watch, key == 'game_hood_island')
                if key in ('game_hero1_material_polish', 'game_hero1_lighting', 'game_hero1_shoulders', 'game_hero1_steel_ao'):
                    common = versions[0]['views'].keys() & versions[1]['views'].keys()
                    part['artwork'] = armor_art(root, shot, safe, watch, key, common)
                    versions[0]['caption'], versions[1]['caption'] = '调整后', '调整前'
                    if key == 'game_hero1_shoulders':
                        part['sync'] = '左栏随躯干，右栏随上臂部分转动 · 两次挥剑都关闭技能特效'
                    if key in ('game_hero1_lighting', 'game_hero1_steel_ao'):
                        part['sync'] = '实机持剑遮挡部分胸甲 · 游戏距离保留场景，其余机位单独显示角色与天空'
            parts.append(part)
    return parts


TEMPORARY = '临时看板'
TEMP_VERSION = re.compile(r'v([0-9]+)(?:-(.+))?')


def temporary_entries(root, safe, subject_id=None, watch=None):
    # Resolve IDs only by matching existing directories. Never join a request path.
    base = root / 'screenshots/temporary'

    def folders(parent, reverse=False):
        if not safe(parent, root):
            return
        if watch:
            watch(parent)
        if parent.is_dir():
            for child in sorted(parent.iterdir(), reverse=reverse):
                if not child.name.startswith('.') and safe(child, root) and child.is_dir():
                    yield child

    for category in folders(base):
        for entry in folders(category, reverse=True):
            key = entry.relative_to(base).as_posix()
            if subject_id is None or key == subject_id:
                yield key, entry


def galleries(root, shot, safe, *, group_id=None, subject_id=None, menu=False, watch=None):
    groups = {}
    base = root / 'screenshots'

    def series(group, subject, folder, revisions, views, clip=None, title=None):
        if (group_id and group_id != 'review-'+group) or (subject_id and subject_id != subject):
            return
        if menu and group in groups:
            return
        versions = _versions(root, shot, safe, folder, revisions, views, clip, menu, watch)
        if len(versions) >= 2:
            groups.setdefault(group, []).append(dict(id=subject, name=title or subject, versions=versions))

    def png(**views):
        return {name: file+'.png' for name, file in views.items()}

    for folder, (title, views) in ENVIRONMENT_REVIEWS.items():
        series('环境', title, Path('review') / folder, [('优化前', 'v1'), ('优化后', 'v2')], views, 'motion.mp4')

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
    rounds = safe(islet, root) and group_id in (None, 'review-视觉轮次')
    if watch and rounds:
        watch(islet)
    if menu and rounds and next(islet.glob('*/meta.json'), None):
        groups['视觉轮次'] = []
    for meta in sorted(islet.glob('*/meta.json')) if rounds and not menu else ():
        if subject_id and meta.parent.name != subject_id:
            continue
        if not safe(meta, root):
            continue
        if watch:
            watch(meta)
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
                if watch:
                    watch(index)
                shots = json.loads(index.read_text(encoding='utf-8'))
            views = {v: v+'.png' for v in shots if isinstance(v, str) and re.fullmatch(r'[\w-]+', v)}
        except (OSError, ValueError, TypeError, KeyError):
            continue
        series('视觉轮次', name, 'islet', [('基线 · '+baseline, baseline), ('候选 · '+name, name)], views)

    if group_id in (None, 'review-'+TEMPORARY):
        for key, subject in temporary_entries(root, safe, subject_id, watch):
            if watch:
                watch(subject)
            versions, views = [], {}
            for path in subject.iterdir():
                version = TEMP_VERSION.fullmatch(path.name)
                if not version or not safe(path, root) or not path.is_dir():
                    continue
                versions.append((int(version[1]), version[2] or path.name, path.name))
                for image in sorted(path.iterdir()):
                    if image.suffix.lower() in ('.png', '.jpg', '.webp'):
                        views[image.name] = image.name
            revisions = [(label, name) for _, label, name in sorted(versions)]
            title = re.sub(r'^\d{8}-\d{6}-', '', subject.name)
            series(TEMPORARY, key, subject.relative_to(base), revisions, views, 'motion.mp4',
                   title=f'{subject.parent.name} · {title}')
            if menu and TEMPORARY in groups:
                break

    return [dict(id='review-'+name, name=name, gallery=True, parts=[] if menu else parts, counts=dict(total=0))
            for name, parts in groups.items()]
