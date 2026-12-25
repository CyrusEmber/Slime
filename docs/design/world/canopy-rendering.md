# 《旷野之息》《王国之泪》的树冠表现与 Godot 实现

调研对象是[林缘橡树与 MTree 单株试验](vegetation.md#mtree-原版骨架对照)。本文记录公开证据、源码核查和项目测量。没有更换材质或树木配方。

**建议先固定枝干和叶片分布，拆开检查透光与法线。** 显示距离、投影和叶片受光是三个独立问题。橡树近景优先让相邻的几束叶子读成一个有明暗的枝团，再判断轮廓是否需要更多小叶。

## 1. 两款游戏能确认到哪一步

| 证据 | 能支持的判断 | 在本项目中的用途 |
|---|---|---|
| [任天堂《旷野之息》阿卡莱图集](https://www.nintendo.com/tw/switch/zelda_botw/discovery/akkala.html) | 同一地区既有红黄林地的远观，也有林下道路。按区域和树群阅读画面，可以观察林冠如何围合道路、哪里留出天空。 | 做林缘和树下两组对照。保留主岛现有色相，用明度与饱和度分出树群。 |
| [任天堂《王国之泪》开发者访谈](https://www.nintendo.com/hk/interview/totk/03.html) | 团队讨论了垂直移动、仰望空岛时的尺度和天空画面的疏密。 | 把俯视、平视和树下逆光都纳入评审。仅在正交平视下有效的卡片方案风险较高。 |
| [任天堂 CEDEC 2024 讲座](https://cedec.cesa.or.jp/2024/session/detail/s661ccb22afa0f/)及[现场详报的配置物部分](https://gamemakers.jp/article/2024_09_04_78145/) | 前作用二维四叉树按物件大小和显示距离管理树、崖等配置物。续作翻新加载系统，仍以二维加载算法为基础，处理垂直穿行。讲座中的三维分块、顶点变形 LOD 指洞窟地形。 | 继续分开管理可见性、碰撞和网格档位。无法由场景加载机制反推叶片 LOD、投影网格或着色方式。 |
| [Alexander Zawadski 的棕榈观察与 UE 实验](https://alexanderzawadski.artstation.com/blog/44EaO/breath-of-the-wild-palm-tree-deep-dive) | 作者观察到棕榈的根部和树干使用不同纹理组织，冠部树皮与叶片运动有别。文章后半是作者的 UE 实现。 | 支持把树皮、根和风动分开处理的尝试。该观察只涉及棕榈。 |

**未证实的部分**　未找到任天堂公开的两作阔叶树着色器及可核对的一比一开源复现。无法确认两作是否用了相同的叶卡拓扑、三段光照、整冠椭球法线、独立阴影代理、特定背光率或八面体替身。也没有证据能把空岛与地面树的观感差异归因于换了一套着色器。以下方法均是独立实现。

## 2. 核过源码的候选

### A. riverfjs/stylized-tree：先定义叶团，再分配叶片

[项目与九种树对照图](https://github.com/riverfjs/stylized-tree#the-nine-plants)使用 Blender MTree 和 Godot。其冬青栎与我们的白橡参考为不同物种，适合借鉴造型流程。

- [冬青栎造型](https://github.com/riverfjs/stylized-tree/blob/main/species/holm_oak/shape.py#L18-L61)用扁平、叠起的体块定义冠层。剪掉伸出体块的部分细枝，再检查枝端覆盖。这让树冠轮廓有独立于分枝随机性的约束。
- [叶卡放置](https://github.com/riverfjs/stylized-tree/blob/main/godot/plant.gd#L54-L84)按表面面积选三角形，取生成面的法线。该处取三角形首顶点的法线。[可见叶卡](https://github.com/riverfjs/stylized-tree/blob/main/godot/shaders/leaf_cards.gdshader#L390-L444)在视空间展开，保留独立受光法线，使用分段漫反射和方向光阴影阈值。叶片朝向与光照朝向可以分开设计。
- [阴影副本](https://github.com/riverfjs/stylized-tree/blob/main/godot/plant.gd#L157-L172)共享同一 MultiMesh，主物件不投影，另一实例只投影。[阴影着色器](https://github.com/riverfjs/stylized-tree/blob/main/godot/shaders/leaf_shadow.gdshader#L14-L45)按光源视图构造投影片，使用有上限的偏移缓解自阴影，并采 mip 0 裁剪。共享数据仍需要阴影绘制，复制后没有自动省下 GPU 时间。
- 项目目标是 640×360 正交像素画。我们采用透视镜头、弯曲枝卡、天气和镜面反射。建议保留近景真实朝向，先借叶团约束和独立法线。整片朝相机、二值硬阴影、各光源逐通道取最大值、阴影固定采最高分辨率均不宜直接套用。
- [授权](https://github.com/riverfjs/stylized-tree#license)为 MIT 为主，改写的 Dylearn 着色器保留独立声明，照片和个别素材另有条款。本次仅阅读。

### B. Cosmo Tree Gen：真正的整冠法线对照

[生成代码](https://github.com/FrogCosmonaut/cosmo_tree_gen/blob/33d6dc819ae79d5fff21d8b98407857cc2fc4d99/addons/cosmo_tree_gen/core/foliage_gen.gd#L146-L178)和[叶片着色器](https://github.com/FrogCosmonaut/cosmo_tree_gen/blob/33d6dc819ae79d5fff21d8b98407857cc2fc4d99/addons/cosmo_tree_gen/shaders/leaves.gdshader#L29-L41)均可查，插件代码采用 MIT。

1. 从叶卡顶点求中心 c 和半轴 r。椭球外法线与 (p−c)/r² 同向，靠近中心时逐渐改用向上方向。
2. 按整张卡中心判断原始法线是否朝内，必要时将法线翻向外侧。再逐顶点混合冠层方向，归一化。[默认参数](https://github.com/FrogCosmonaut/cosmo_tree_gen/blob/main/docs/parameters.md)中混合权重为 0.8，内部 AO 系数为 0.35。两者均为 Cosmo 的参数。
3. AO 由中心到外缘径向插值，经顶点色传入。双面片元又单独处理背面法线。先统一卡片方向与渲染时处理背面是两个步骤。
4. 按纹理导数估计 mip，限制最粗一级，以减轻枝叶消失。它用的是独立纹理，迁移到共享图集时需要考虑图块边界。

先前的临时材质测试只用固定中心混合法线，没有按卡统一方向，也未对照背面策略。它无法替代完整的 Cosmo 对照。我们已有邻居遮蔽，直接再乘径向 AO 容易让树心过黑。

### C. 其余值得拆开的实现

| 代码 | 可借鉴点 | 使用限制 |
|---|---|---|
| [Scaryrocker8/godot-stylized-forest](https://github.com/Scaryrocker8/godot-stylized-forest/blob/e2b6b26b9efb65615071ca3b7b4e4cd573af74b7/resources/shaders/leaves.gdshader#L88-L193) | 作者明确以 Zelda 为灵感。按顶点色分配弯曲、阵风、叶尖抖动和明暗色，叶片纹理可仅提供亮度。 | MIT。叶片着色器本身用 Burley 漫反射。不能因项目说明写了 toon 就推断树叶也按三段受光。顶点色与本项目用途冲突。 |
| [FaRu85/Godot-Foliage](https://github.com/FaRu85/Godot-Foliage/blob/e5af6d7e5db503a4109c3b8da9da2d9c31d3be3e/Shader/foliage.gdshader#L100-L137) | 上下色调、视角边缘色、距离驱动的两通道遮罩。 | MIT。边缘色容易让逆光发白，现有裁剪与深度路径优先保留。 |
| [Stylized Fluffy Tree Leaves](https://godotshaders.com/shader/stylized-fluffy-tree-leaves/) | 快速验证朝镜头展开是否改善远景边缘。 | 页面代码 CC0，图片与示例资产除外。使用 unshaded，无法直接承接主岛动态光照。 |
| [Microsoft DirectXTex](https://github.com/microsoft/DirectXTex/wiki/ScaleMipMapsAlphaForCoverage) | 在离线制图时按目标裁剪阈值调节各级 alpha，维持通过率。 | MIT。按图块和边距处理，共享图集不能只求一个全局系数。宜先量化，再考虑移植算法。 |

## 3. 本项目有三个可验证的差异

### 透光比正面颜色多乘了一次底色和云影

[叶片材质](../../../assets/shaders/environment/beach_foliage.gdshader#L98-L128)中，天空可见度同时参与底色、AO 和透光。随后[云影](../../../assets/shaders/environment/beach_foliage.gdshader#L164-L166)同时缩放 ALBEDO 与 BACKLIGHT。当前 Godot 4.7.2 Forward+ 的 scene_forward_lights_inc.glsl 第 244–248 行先将背光加入漫反射，scene_forward_clustered.glsl 第 3179–3183 行将漫反射乘以 ALBEDO 和 AO。

在正常干燥、无火、无雪的情况下，记 B 为叶片基础 RGB，C 为云影透过率，T 为叶片透光强度，K 为当前暖色系数。忽略共用的光源、BRDF、阴影与干燥系数后，背光项含有 **B² × C² × T × K**，正面漫反射含 **B × C**。这会强化通道差异，并让云影下的透光衰减更快。重复乘色是代码事实，是否损害观感需要同亮度对照。直接去掉一个 B 会整体变亮。

此前固定机位试验中，关闭背光使树下选区的平均图像亮度从 115.9 降到 100.6，海岸选区从 132.8 降到 126.3。选区包含背景，风动也未锁相，属于旧样树的图像读数，不能解释为光能或 MTree 树的测量。

### 局部法线方向与整棵树的明暗可能冲突

[单株样树与 MTree](../../../tools/mtree_oak.gd#L42-L50)共用[枝簇遮蔽](../../../scripts/environment/field_oak_study.gd#L95-L115)和[挂点法线](../../../scripts/environment/oak_parts.gd#L385-L396)。叶卡从各自小枝的挂点向外偏转，局部权重 0.44。[普通林木](../../../scripts/environment/woodland_crown.gd#L95-L116)另有实现，不能把单株试验外推到整片森林。

在 Godot 中重建主岛配方的 field_oak_study 变体 0，按三角形计算平均顶点法线与冠层包围盒椭球外法线的点积。下表是点积小于零的比例，未做背面处理、纹理裁剪或可见性加权。

| 部位 | 方向相反的三角形 / 总数 | 占该类几何面积 |
|---|---:|---:|
| 宽枝卡 | 1,658 / 3,816 | 45.0% |
| 分叉卡 | 408 / 888 | 46.1% |
| 单叶 | 1,261 / 2,114 | 59.7% |

这只说明两种方向定义差异很大。多团块树冠的枝条向内回折完全合理，单叶也需要自己的朝向，不能把负点积当成坏面。建议同时比较局部枝团、整冠两个参考系。

Godot 的 cull_disabled 路径在片元代码之前已按背面翻转基础法线。项目当前只改变背面贴图扰动的符号，Cosmo 还会重新翻转基础法线。测试两者时应将叶卡几何、阴影、背面和法线贴图分开控制，并重新正交化切线。天气与积雪也读取法线，不能只验晴天。

### 当前图集缩小时可能先填满叶缝

用 Godot 4.7.2 无窗口模式读取已导入的 oak_sprays.png mip 数据。按当前 UV 规则将上部两个宽枝卡和下部两个分叉卡分开，逐像素统计 alpha ≥ 0.4 的比例。尺寸为**整张图集**。

| mip | 图集尺寸 | 宽枝 A | 宽枝 B | 分叉 A | 分叉 B |
|---|---|---:|---:|---:|---:|
| 0 | 1536×1152 | 44.3% | 42.7% | 40.9% | 42.0% |
| 3 | 192×144 | 46.0% | 44.2% | 42.4% | 43.8% |
| 4 | 96×72 | 48.0% | 45.8% | 44.1% | 45.8% |
| 5 | 48×36 | 48.8% | 48.6% | 45.1% | 48.6% |
| 6 | 24×18 | 55.6% | 51.4% | 52.8% | 48.6% |

第 6 级的分叉图块仅 12×6，单个像素就占约 1.39 个百分点。这是纹理覆盖统计。实景中还有 -0.5 采样偏移、各向异性过滤、卡片重叠和投影角度。不能把第 6 级等同于 24 像素高的树。最远档用实心代理，问题只涉及仍采样枝卡的档位。

## 4. 最小验证顺序

基准用[林缘评审](../../../tools/review_field_oak.gd)的项目单株和 MTree 抬高分叉版，各自只与自身比较。树位、几何、图集、曝光、天气和时间固定，锁定风相。分别观察海岸、侧面、树下、俯视、逆光，再沿同一路径移动。不要把不同骨架同时当作材质对照。

| 顺序 | 只改变一件事 | 如何判断 |
|---|---|---|
| 1 透光 | 保持现状作 A，B 只让云影作用一次，C 在 B 基础上取消 BACKLIGHT 中的基础色，以一处固定逆光选区校准常量增益，其他机位不再调参。 | 看阴面黄绿斑、枝叶暗部、移动云影和黄昏轮廓。固定平均亮度后仍能改善层次才保留。 |
| 2 法线 | 同一批挂点分别使用现状、完整整冠椭球和每组主枝一个局部椭球。先让三者共用背面策略，再单测背面。单叶保留几何朝向。 | 增加法线和灰色漫反射视图。观察绕树时亮暗是否随相机翻面、枝团之间是否保留阴影和天窗。优先把法线写到网格，避免每像素搜索。 |
| 3 枝团 | 用连续主枝上的挂点定义大小不同的扁椭球。固定卡数和总面积，与现有均匀分散的 98 个挂点对比。保留近处枝叶连接。 | 缩成 128、64、32 像素看剪影，回树下查悬空、卡片侧穿和突出裸枝。如果树形仍像扇束，优先改这里。 |
| 4 远景 | 保持[投影档位](../../../scripts/pcg/forest_hlod.gd) 180、85、42、18 像素及 9% 滞后，逐项比较现有 mip、按图块校正覆盖率、最粗 mip 限制。 | 在同一树位强制显示相邻两档，逐档核对掩码面积、天空孔隙、亮度和慢移闪烁。另测[混合代理](../../../scripts/pcg/crown_volume.gd)到实心代理的变化。 |
| 5 阴影与风 | 只有发现投影偏移或阴影成本问题时，再比较当前投影与独立简化投影。最后试树级阵风、枝团次级运动、叶尖微动。 | 核对影子与叶簇同向、树干连接点不漂移、水面反射稳定。独立阴影副本应计入额外提交与显存。 |

性能记录沿用桥头看主岛与林缘近景，1920×1080、种子 2485、同一渲染后端。每个机位在同一进程交替采样 A/B，预热后记录不透明、深度预处理、阴影和视口 GPU 的中位数与 P95，另记绘制调用、图元数和移动选档 CPU P95。环绕录屏用于看过渡，不能代替性能数据。本轮未做新渲染或性能宣称。

