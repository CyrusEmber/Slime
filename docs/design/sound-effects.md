# 音效设计 · 史莱姆的身体与接触表面

**第一轮听感目标**　闭上眼睛，听出同一只原始史莱姆从岩石上起跳，落进草里。换成木板落地，玩家仍然认得这只史莱姆，也能立刻听出它落到了哪里。

**当前进度**　原始史莱姆的身体声由 Sound 生成，十种表面保留独立拟音。上一版短弹音的音调很突出，听起来偏街机。新版以软球受压声为主，留下轻微的弹性尾音，等待试听。

### 原始史莱姆跳跃音效库 · 拟真弹性版

[拟真弹性版游戏录音](../../output/primitive-jump-20261224-183519/matte.wav)。固定听者和蓄力时间，每隔 1.9 秒换一种表面。依次为草地、岩石、木板、沙地、泥土、金属、水、软组织、凝胶、冰。水、凝胶和冰用测试碰撞体标注，实际地图需有对应接触面。

[播放组件](../../scripts/audio/primitive_jump_audio.gd)读取[材质库](../../assets/audio/primitive)。每种表面各有一组离地声和落地声，每组三个单声道变体，随机轮换并避免紧邻重复。蓄力与下落速度连续调节音量、音高和距离。轻重共用变体池。未标记的硬质地面回退到岩石。

起跳取发力点，落地重新取支撑点。地面声留在原处，最大距离随力度变化，离地为 10–18 米，落地为 10–26 米。浅水按水深混合水花和底面声。半秒内同一表面上较弱的自然回弹只保留轻微身体声，再次主动起跳会重置判断。原有 F3 起跳与落地增益影响下一次播放。

[身体剪辑](../../production/audio/primitive-jump/edit_elastic.py)从[实心软球生成素材](../../production/audio/primitive-jump/matte.json)选取六次接触，延迟 9 毫秒叠入[短弹音](../../production/audio/primitive-jump/elastic.json)。短弹音的峰值相对主层在起跳时为 28%，落地时为 16%。回弹由物理接触触发。软组织和凝胶表面层的增益降至原来的 42%，水花独立保留。身体和表面分开轮换，共 22 个资源、66 段声音。

[录音清单](../../production/audio/primitive-jump/field-recordings.json)记录 2026-12-24 取得的 CC0 素材、作者、来源和摘要，无强制署名要求。原始 MP3 以清单键名保存到本地。用安装了 NumPy 和 imageio-ffmpeg 的 Python 运行[剪辑脚本](../../production/audio/primitive-jump/edit_field.py)，再由 [Godot 打包](../../tools/pack_field_jumps.gd)。

```powershell
./tools/with-temp.ps1 { param($scratch)
    python -B production/audio/primitive-jump/edit_elastic.py production/.local/primitive-elastic/music-10s-727fcdb50d79.wav production/.local/primitive-elastic/music-14s-0687a07345a0.wav $scratch
    if ($LASTEXITCODE) { throw "Body edit failed" }
    python -B tools/capture.py --headless --script res://tools/pack_field_jumps.gd -- $scratch body
    if ($LASTEXITCODE) { throw "Body pack failed" }
}
./tools/with-temp.ps1 { param($scratch)
    python -B production/audio/primitive-jump/edit_field.py production/.local/primitive-field-20261224 $scratch
    if ($LASTEXITCODE) { throw "Audio edit failed" }
    python -B tools/capture.py --headless --script res://tools/pack_field_jumps.gd -- $scratch surfaces
    if ($LASTEXITCODE) { throw "Audio pack failed" }
}
```

第一版使用 Sound 生成的 48 秒拟音母带。[制作记录](../../production/audio/primitive-jump/foley.json)和[旧切片脚本](../../tools/build_jump_surfaces.gd)保留供比较，旧脚本只输出到本地目录。

回归入口为 `./verify.ps1 primitive_jump_audio audio`。盲听优先比较草地与沙地，再检查木板起跳落进草地时的方向与重量感。

## 一次跳跃应该听到什么

原始史莱姆有水分、有重量，稍微黏地。压下去时声音闷，离地时短促清脆，落下时先听到柔软的拍击，随后才听到内部液体晃动。避免每次起跳都像卡通弹簧，也避免让黏液声盖住地面细节。

| 动作 | 身体发出的声音 | 表面发出的声音 | 触发依据 |
|---|---|---|---|
| 在岩石上压缩 | 凝胶挤压，内部液体移动 | 很轻的贴地摩擦 | 有支撑且开始压缩，蓄力增加时渐强 |
| 脱离岩石 | 黏膜剥离，弹性释放 | 短而干的硬面接触声 | 实际发力起跳，使用最后一次有效支撑点 |
| 腾空 | 高速时可有微弱气流 | 停止地面摩擦 | 离开支撑后不再触发地面声 |
| 落到草地 | 身体摊开，低沉拍击 | 草叶压弯，下面的土发出闷响 | 新接触点和接触前沿法线的速度 |
| 身体回弹 | 一次很短的内部余震 | 草叶回弹后安静 | 跟随形变恢复，余震不重复触发整次落地 |

起跳和落地分别取材质。取消蓄力时收掉挤压声，空中按键进入输入缓存时保持安静，直到真正发力。连续小幅形变不能被听成一连串跳跃。

## 声音如何组合

一次接触由**身体声**和**表面响应**构成。身体声让人认出史莱姆的形态，表面响应让人判断碰到了什么。重击可以再补短促低频，轻触要留出安静空间。

- 固定地面换形态。凝胶拍在木板上有湿润的铺展声，石头砸在同一块板上会有硬碰声，两者共享木板共鸣。
- 固定形态换目标。撞到守卫身体时听护甲，反弹木棒时听木头。以实际接触部位为准。
- 固定双方换力度。较重的冲击增加低频和材质响应，延长可听距离。掠过表面时突出擦动，减少正撞声。
- 同一动作命中多个目标。水鞭只发出一次主体水花，每个目标保留自己的受击声。连续弹跳、分裂和族群拥挤时，优先保留玩家和近处强接触，分别试听是否需要限制并发。

## 世界怎样提供材质

表面类型由世界提供。音效系统消费接触结果，决定播什么。镜头、伤害、物理和音乐继续各自处理自己的规则。以后摩擦、燃烧或吸附可以复用材质身份，各自定义参数。

**查询顺序**

1. 能识别具体部位时，取碰到的武器、护甲、树干或果实。简单物体使用碰撞体上的显式材质。
2. 地形按接触点查询生成数据。同一块地形碰撞体可能横跨草地、沙滩和裸岩，生成器应让渲染和接触查询共享地表分布。避免用屏幕颜色推断材质。
3. 在基础表面上考虑覆盖物。浅水盖住石头时保留底部硬响，再按水深混入水花。潮湿程度和积雪厚度可渐变，无需为每种组合复制整套素材。
4. 缺少材质时沿用现有硬质回退。支撑丢失时停止持续摩擦，不能把未知表面当成新一次硬地落地。

史莱姆跨在两种地面上时，第一版取主要支撑点。若实测边界处频繁切换，先稳定主要支撑面的选择，再评估多点加权。起跳记录出发地，落地重新查询目的地。

### 接触查询接口

[WorldSurface](../../scripts/environment/world_surface.gd) 接收物理查询结果。射线使用 `from_hit(hit)`，已持有碰撞体和世界坐标时使用 `sample(collider, point, shape, weapon)`。复合碰撞体要传物理形状索引，单一表面可省略。反弹武器时传入 `weapon = true`。软体与刚体形态均通过 `support_surface()` 查询当前支撑，无需补发射线。

返回值含 `material` 和以米计的 `water_depth`。离地、未命中或碰撞体已销毁返回空字典。未知实体返回 `hard`。新对象在碰撞体或具体碰撞形状上标注 `surface_material`，兼容原有 `impact_material` 和 `weapon_material`。地形提供 `surface_sampler`，输入为碰撞体局部坐标。

[地形采样](../../scripts/environment/terrain_surface.gd)使用海岛草丛范围与高度带、山谷高度网格的三角面、土路与铺装权重。结果表示主要材质，忽略着色器的细小噪声。水深按地形相对基准水位计算，保留水底材质。物体返回零水深。实时波浪、积雪和雨湿程度尚未接入。

当前标识包括草地 `grass`、泥土 `dirt`、沙地 `sand`、岩石和石铺路 `rock`、木材 `wood`、金属 `metal`、水体形态 `water`、软组织 `soft`、凝胶 `gel` 和冰壳 `ice`。尚未拆分材质的混合建筑碰撞体保留硬质回退。

### 第一批表面

| 表面 | 起跳或脱离 | 落地或正撞 | 持续移动 |
|---|---|---|---|
| 草地 | 叶片弹回 | 柔软沙沙声 | 草叶扫过体表 |
| 泥土 | 土粒松开 | 短而闷的扑声 | 粗糙摩擦 |
| 沙地 | 沙粒落下 | 松散颗粒散开 | 细沙流动 |
| 岩石 | 干脆脱离 | 短硬响，少余音 | 粗粝刮擦 |
| 木材 | 轻微板面振动 | 有空腔感的咚声 | 顺纹摩擦 |
| 金属 | 清脆短响 | 高频起音和金属余响 | 刮擦与细振动 |
| 水 | 水滴拉开 | 入水拍击和飞溅 | 推水与涟漪 |
| 软组织 | 柔软分离 | 受压闷响 | 轻微湿摩擦 |
| 凝胶 | 黏膜拉开 | 双方挤压、弹性回响 | 黏连与剥离 |

后续补充碎石、泥浆、冰面和积雪。先验证草地、岩石、木板三者能否仅凭声音区分。

## 音效库怎么建

| 来源 | 优先制作 | 挑选标准 |
|---|---|---|
| 现场拟音、许可清晰的录音库 | 草叶、泥土、木板、石面、水花 | 干净近录，少混响，无鞋跟、人声或背景音乐。可截取脚步里的材质细节 |
| Sound Generation | 凝胶压缩、离地剥离、身体铺展、内部液体余震 | 分动作生成短声，保留一致的身体大小和含水感。试听与多种表面叠加后的效果 |
| 程序合成 | 低频冲击、共鸣、衰减和力度变化 | 能单独调节，轻击时不抢主体，连续重击不削波 |

**第一轮生成提示示例**　单个掌心大小的半透明凝胶团从光滑表面快速剥离。先有很短的湿润拉伸，再有柔软而有弹性的释放声。近距离干声，一次动作，尾音干净。无环境、音乐、人声、金属弹簧或明显水花。

**素材组织**　按来源层、材质或形态、动作、力度、变体编号检索。例如 `body_gel_peel_light_01` 和 `surface_wood_land_heavy_02`。这是新素材的建议命名，现有音效标识保持兼容。先试轻重两档，每档三个不同录音或生成变体，分别轮换身体声与表面声，避免连续重复同一条。

**入库记录**　保留素材标识、原作者或生成工具、来源链接、取得日期、当时许可、署名要求、加工方法和采用范围。生成素材另记提示词与版本。优先筛选明确标注 CC0 的素材。商用授权和源文件再分发权限分开核对。原始录音、试听与混音留在本地，项目收录可分发的游戏音效和制作方法。

可从 [Freesound](https://freesound.org/) 按单条许可筛选，从 [CC0 音效包](https://untamedpixels.itch.io/gamesoundeffects) 试找草地与碎石，从 [Sonniss GDC 素材库](https://sonniss.com/gameaudiogdc/) 试找拟音和撞击。使用前核对 [Sonniss 下载许可](https://sonniss.com/gdc-bundle-license/)。这些是候选来源，尚未选定具体录音。

## 当前实现与边界

| 现有入口 | 已有能力 | 下一步 |
|---|---|---|
| [撞击播放](../../scripts/audio/impact_audio.gd) · [材质共鸣](../../scripts/audio/impact_resonance.gd) | 通过世界查询选择现有四种响应，草、土、沙暂共用软质声，岩石与冰壳共用硬质声 | 试听不同地面录音，分别替换占位声 |
| [软体控制](../../scripts/slime_controller.gd) · [起跳发力](../../scripts/xpbd_controller.gd) | 原始形态在实际起跳、落地时叠加表面声 | 比较草地和沙地的辨识度 |
| [场景声音](../../scripts/audio/course_audio.gd) · [混音设置](../../scripts/audio/sound_mix.gd) | 处理移动、蓄力、墙面接触与混音。F3 可试听和调节材质响应 | 统一接触位置、力度与变体选择，防止同一次接触重复播放 |

现有撞击使用三维声源，参考距离 5 米，最大距离随力度从 12 米变化到 36 米，远处削减高频。弹射用碰撞伤害还原相对强度，反弹用蓄力比例，撞墙用法向速度。以上为撞击原型参数。跳跃和持续移动的听距需要单独试听。

## 制作顺序与验收

表面查询回归见[物理接触测试](../../tests/test_world_surface.gd)和[实际场景测试](../../tests/test_world_surface_play.gd)。

1. **表面查询**　先在同一块地形上跨越草地和裸岩，再跳上木板，核对接触点、支撑面与材质。此阶段保持移动和战斗数值不变。
2. **素材对照**　固定身体声，替换三种表面。再固定木板，比较凝胶和石头。对照时匹配响度，避免仅凭音量猜材质。
3. **原始史莱姆跳跃**　同一跳跃分别检查压缩、离地和落地。连续跳十次听重复感，取消蓄力听误触发，跨材质跳跃听出发地和目的地。每轮只调一个听感因素。
4. **移动与战斗**　再扩展爬行、滚动、擦撞、反弹与群体接触。相同力度分别在 4、14、26、40 米录制，检查方向、衰减和最远距离。比较正撞与擦过，确认顿帧不截断余响。

自动化入口见 [撞击测试](../../tests/test_impact_audio.gd)、[身体音效测试](../../tests/test_body_audio.gd) 和 [事件音效测试](../../tests/test_event_audio.gd)。验证起跳时需区分空中输入缓存导致的真实起跳与提前播放。自动化检查触发和数值，材质辨识、重量感与重复疲劳由盲听和试玩确认。

## 参考做法

- 《LIMBO》把脚跟和脚尖拆开组合，并根据速度调整时序。对应到史莱姆，可拆成压下和剥离两个声音。[Playdead 访谈，第 3 页](https://www.audiokinetic.com/download/documents/customer_profiles/Audiokinetic_Customer_Profile_Playdead_July2010.pdf#page=3)
- Unreal 用物理材质识别接触表面，启发我们把表面信息交给世界提供。[Physical Materials Reference](https://dev.epicgames.com/documentation/unreal-engine/physical-materials-reference-for-unreal-engine)
- Wwise 用角色、动作和表面组合选择音效，武器接触也可采用同样的组合方式。项目沿用 Godot 播放链路。[The Wwise Project，第 69–72 页](https://www.audiokinetic.com/download/documents/WwiseProjectAdventure_en.pdf#page=69)
