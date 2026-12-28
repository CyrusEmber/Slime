# 程序化模型制作指南

以 PCG 沙滩的棕榈、岩石和草为例。**Blender 制作可复用的部件，Godot 按配方生成有限数量的变体，地图选择变体并摆放。** 日常调参使用[全岛配方](../../../data/props/props.tres)和[沙滩配方](../../../data/props/beach_props.tres)。前者提供通用棕榈、草、石块和贝壳，后者提供迎风棕榈、开花草丛和三种岩石。

主岛橡树、松树与林下植被的造型目标、开源生成器对比和样树评审见[主岛植被美术设计（样树试验）](vegetation.md)。

首次制作从[先试一次](#先试一次)开始。修改现有模型时，可直接查[重建部件](#重建-blender-部件)、[变体与合批](#保持变体可复现可合批)、[近景和远景](#近景和远景)或[验证和交付](#验证和交付)。

## 余烬研究所

[Blender 制作脚本](../../../assets/models/make_ember_lab.py)生成可单独编辑的石作、铁件、木作、仪器和遗物。标准圣徽从项目已有的 A 版轮廓提取，缺口保持在观看者左下方。物件的对象原点是装配基准，Blender 里的陈列位置只用于挑选构件。改形时编辑网格或修改器，保留对象名、材质名和 `MaterialMetres` UV。改动对象旋转或缩放后，导出前应用这些变换。

[烘焙工具](../../../tools/bake_ember_lab.gd)将求值后的 Blender 网格打包成[构件库](../../../assets/models/ember_lab.res)。每个物件一个网格，顶点色保存线性色，UV2.x 对应[室内材质](../../../assets/shaders/environment/ember_lab.gdshader)的表面类型。下列命令用新的草稿文件名重建。已有草稿拒绝覆盖。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    $blender = 'E:/SteamLibrary/steamapps/common/Blender/blender.exe'
    $draft = 'production/models/ember_lab/parts/kit/latest/lab-' + (Get-Date -Format yyyyMMdd-HHmmss) + '.blend'
    $stream = Join-Path $scratch 'lab.bin'
    & $blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_ember_lab.py -- $draft $stream
    if ($LASTEXITCODE) { throw 'Blender export failed' }
    $godot = & ./tools/godot-path.ps1 -Console
    & $godot --headless --path . --script res://tools/bake_ember_lab.gd -- $stream res://assets/models/ember_lab.res
    if ($LASTEXITCODE) { throw 'Laboratory bake failed' }
}
```

从手改的草稿重烘焙时，把上面的 `$draft` 设为该文件，并将 Blender 命令换为 `& $blender -b --factory-startup --disable-autoexec $draft --python-exit-code 1 -P assets/models/make_ember_lab.py -- $stream`。只传一个输出参数会读取当前文件的求值网格。

[石室配方](../../../scripts/pcg/mainland/nest.gd)从地块种子选变体，按构件名合批。室内使用出生洞局部坐标，+Y 向上，−Z 朝出口。门下的净空取决于横带底缘与实际沟床的距离。改楼梯时同时核对连续坡面，保留洞口外的朝向。运行 `./verify.ps1 mainland mainland_play`，检查生成复现、出洞共鸣、携带浆果的水形态穿门往返。试玩验收另看[开场设计](opening.md)。

## 聚落建筑制造与验收

同一套 Blender 构件用于主城、河谷、栈桥村落和围墙镇。正式入口为 [PCG 预览](../../../scenes/pcg_test.tscn) 和 [游玩](../../../scenes/play_test.tscn)。从地块用途和种子出发生成外壳与陈设，不在场景里摆房子。新建房型按以下顺序处理。

| 生产环节 | 修改位置与约束 |
| --- | --- |
| 确认用途、占地和朝向 | 在[主城地表](../../../scripts/gen/kingdom_surface.gd)、[村落与围墙镇](../../../scripts/gen/outpost_architecture.gd)、[河谷村庄](../../../scripts/pcg/valley_village.gd)、[矿场和港口](../../../scripts/pcg/valley_landmark.gd)或[教堂](../../../scripts/pcg/ember/church.gd)确定局部坐标和贴地高度。保留风车、卷扬机、炉膛、钟楼及工作位。 |
| 规划房间与家具 | [聚落装配](../../../scripts/pcg/settlement_buildings.gd)按用途、地块坐标和区域种子分出独立随机流。可用房间走 `build`，门楼、塔窗等局部构件走 `shell`。[房间配方](../../../scripts/pcg/settlement_room.gd)先预留进门转身、工作、门廊、楼梯、翼楼横廊和排水口，再放主家具及台面小件。窄屋沿后墙横放，石仓留装卸口。 |
| 选择结构和窗型 | [建筑配方](../../../scripts/pcg/settlement_house.gd)按立面分段。木场用交错圆木和木山花，陶坊用陶瓦、菱格和屋顶小室，港仓保留阶梯山墙和铁格，磨坊与谷仓用分段圆墙。礼拜堂、教堂与塔楼使用玫瑰窗或尖拱窄窗。共墙、紧贴挡土墙及被屋面遮住的墙段留实墙，必要时在山墙加高窗。 |
| 装配和碰撞 | 站点共用一套材质和家具池。两入口使用相同网格、变体和变换。游玩用 `solid_chunks()` 取得实际墙、窗、门框和家具的三角面。楼梯保留连续坡面，木地板和瓦片依托基层。巡逻占地单独维护，守卫追到门口时给出口留路。 |

### 主城住宅与共用构件

全尺寸主城的旅店巷五户和西门庭院八户使用同一套构件。制作入口是 [Blender 构件脚本](../../../assets/models/make_houses.py)，运行时读取 [构件数据](../../../assets/models/house_parts.json)。[房屋生成器](../../../scripts/pcg/ember/house.gd)负责分墙、开洞、装配和屋面排布，[网格生成器](../../../scripts/pcg/ember/house_mesh.gd)负责米制 UV、合批、远景索引和接触面。修改源配方后重新导出，保留先前的 Blender 草稿。

1. **定地块与净空。** 原点在地面中心，局部 +Z 朝街，单位为米。先核对街道、城墙、邻屋、窗台、雨棚和挑檐的空间，再定宽度、进深和檐高。主城原有 13 户保留 1.64 米净门宽、1.38 米室内通道和阁楼楼梯开口。其他地块按用途分配门宽，栈桥窄屋为 1.40 米，装卸口为 1.99 米。住户用途决定招牌和室内家具，地块决定转角、店面、阳台或阁楼。固定种子必须复现尺寸、窗洞和家具变换。
2. **制作构件。** 在 Blender 中按封闭实体生成木梁、板材、坡顶、瓦片、檐沟、排水管、烟囱、踏步、栏杆、门扇、窗组、百叶、花箱和招牌。用独立对象命名组合件，保留材质槽和面属性 `near_detail`。导出转换 XYZ 至 XZ−Y，并反转三角形绕序。修改文件结构时同时升级脚本和读取器的版本。
3. **验窗洞与接触。** 标准矩形洞宽 0.72 米、高 0.96 米，墙厚 0.20 米，玫瑰窗以 1 米见方的外框为基准。按净空伸缩窗组，重新计算米制 UV。墙体沿边界断开，窗框和玻璃各有接触面。玻璃用厚 0.012 米的封闭实体，背面剔除，Alpha 为 0.105。每侧只透过一次，禁用遮住远景的不透明预通道。按家具和隔断的投影避让窗位，必要时抬高窗台。至少保留一扇低窗，窗内可观察空间 0.58 米，窗外净距 1 米。每扇窗从内外射线测首个命中面，允许 2 毫米误差。再用实际渲染检测远侧红蓝色块。
4. **验材质与性能。** 按木材、石材和玻璃分组，每栋仅提交用到的表面，以整栋为剔除单位。远景去掉瓦片、五金和饰面等细节，保留屋面基层、门窗和玻璃。记录每栋近远景三角数及合批数，检查过渡时的屋脊、玻璃透视和窗框。按下节检查源件和最终网格，保存原有 13 户和每种新增构造的 10 cm 棋盘图。
5. **验正式入口。** 核对两入口逐区的网格、材质与家具变换。分别空载和载物进门、转身、返程，覆盖阁楼、门廊、西门、排水沟、翼楼和台阶。谷仓下保留沟槽，厨房台面高 0.79 米，侧面给 Water 留出 0.62 米高的开口。解锁时走门，日间验锁和低口。跟随相机使用真实控制器，逐帧检查遮挡、出画、裁切、位移和转角。相同种子和机位的 4K 前后截图、视频与路线日志分别保存，静态展示镜头不能代替行走测试。
6. **检查村镇门廊。** 栈桥住宅的七块斜板共用 0.60 米出挑。檐口梁底决定遮雨高度，斜撑贴门框。沿各屋局部 +Z 在门外 0.53 米和 0.82 米处向上发射物理射线，前者应命中雨棚且不挤占门洞，后者应畅通。两种布局都要检查巡逻点、相邻点间的路径和门口追击。巡逻停靠点避开门前区域，狭巷保留穿行能力。围墙镇两侧门楼的低窗必须贯穿外墙和砌体背板，石质窗套封闭两层墙之间的空隙。距玻璃 1 米向室内复查首个命中面，再检查窗边石墙。庭院住宅按门廊宽度向外多留一个转身直径，选取休息点时计入住户的碰撞半径。

从仓库根目录执行。指定新的草稿目录，导出器会拒绝覆盖已有的 `.blend`。图形检查使用项目的[后台截取流程](../../ai/windows.md)，请在能运行 `tools/capture.py` 的 Python 环境中执行。

```powershell
$tag = Get-Date -Format yyyyMMdd-HHmmss
$draft = "production/.local/architecture/houses/$tag/house-kit.blend"
$blender = 'blender'
if (-not (Get-Command $blender -ErrorAction SilentlyContinue)) {
    $blender = "${env:ProgramFiles(x86)}/Steam/steamapps/common/Blender/blender.exe"
}
& $blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P assets/models/make_houses.py -- $draft
if ($LASTEXITCODE) { throw "住宅构件导出失败" }
& $blender -b --factory-startup --disable-autoexec $draft --python-exit-code 1 -P assets/models/make_houses.py -- --check
if ($LASTEXITCODE) { throw "草稿与住宅构件数据不一致" }
$env:GODOT = & ./tools/godot-path.ps1 -Console
$env:SLIME_AUTOMATION = "1"
& $env:GODOT --headless --path . --script res://tests/test_house_parts.gd
if ($LASTEXITCODE) { throw "住宅网格验收失败" }
& $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_house_parts.gd -- --seeds
if ($LASTEXITCODE) { throw "换种子后邻屋或家具挡窗" }
foreach ($test in 'furniture','collision_bounds','abbey','chapel','mill_croft','outpost','guard_contact','weather_surfaces','tunnel_camera') {
    & $env:GODOT --headless --path . --fixed-fps 60 --script "res://tests/test_$test.gd"
    if ($LASTEXITCODE) { throw "构件或通行检查失败 $test" }
}
foreach ($case in '--plans','--inn','--inn --unloaded','--capital','--capital --unloaded','--routes','--unloaded') {
    $options = $case.Split(' ')
    & $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_kingdom_ember_block.gd -- @options
    if ($LASTEXITCODE) { throw "住宅路线失败 $case" }
}
foreach ($load in 'cargo','empty') {
    $flags = @()
    if ($load -eq 'empty') { $flags += '--unloaded' }
    & $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_settlement_routes.gd -- @flags
    if ($LASTEXITCODE) { throw "聚落门洞往返失败 $load" }
    & $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_settlement_world.gd -- --walk @flags
    if ($LASTEXITCODE) { throw "正式场景往返失败 $load" }
    & $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_settlement_world.gd -- --walk --site=walled @flags
    if ($LASTEXITCODE) { throw "围墙镇往返失败 $load" }
    & $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_settlement_world.gd -- --walk --site=water --angles @flags
    if ($LASTEXITCODE) { throw "厨房与排水沟变形往返失败 $load" }
}
& $env:GODOT --headless --path . --fixed-fps 60 --script res://tests/test_settlement_world.gd -- --walk --morning
if ($LASTEXITCODE) { throw "营业时段实装往返失败" }
$waterViews = (New-Item -ItemType Directory "screenshots/review/$tag-house-kit/water").FullName
python -B tools/capture.py --resolution 3840x2160 --fixed-fps 60 --disable-render-loop --script res://tests/test_settlement_world.gd -- --walk --site=water --angles "--water-views=$waterViews"
if ($LASTEXITCODE) { throw "4K 视锥下的 Water 往返失败" }
python -B tools/capture.py --resolution 3840x2160 --fixed-fps 60 --script res://tests/test_house_glass.gd -- --render
if ($LASTEXITCODE) { throw "玻璃双向透视失败" }
foreach ($layout in 'play','walled') {
    $flags = @()
    if ($layout -eq 'walled') { $flags += '--site=walled' }
    $views = (New-Item -ItemType Directory "screenshots/review/$tag-house-kit/$layout").FullName
    python -B tools/capture.py --resolution 3840x2160 --fixed-fps 60 --disable-render-loop --script res://tests/test_settlement_world.gd -- "--outlooks=$views" @flags
    if ($LASTEXITCODE) { throw "实装窗景采集失败 $layout" }
}
$out = (New-Item -ItemType Directory "screenshots/review/$tag-house-kit/uv-grid").FullName
python -B tools/capture.py --resolution 3840x2160 --fixed-fps 60 --script res://tests/test_house_parts.gd -- --grid $out
if ($LASTEXITCODE) { throw "住宅棋盘图生成失败" }
```

导出后用新的 Blender 进程打开刚保存的草稿。`--check` 只读回查对象名、封闭性、硬边切缝、按面材质、`near_detail`、UV0 和三角形绕序。逐构件与导出数据比对，出现 `HOUSE_DRAFT_OK` 且退出码为零才可继续。修改既有构件时保留旧稿，在新目录生成下一版。

无渲染模式下的 `PASS_HOUSE_GLASS_MATERIALS` 校验已装配材质、探针两面的法线和远景索引。制造验收还要跑上方 `--render`，要求 14 次红蓝换色都能透过窗格并得到 `PASS_HOUSE_GLASS=true`。缺少渲染设备会报错。

每条 `HOUSE` 记录给出地块名、房型、近远景三角数、材质表面数和窗数。某个材质没有简化索引时按原网格计算远景成本。门楼另存 `_reveal.png` 背面视角，核对窗台和两墙之间的窗套。

[构件检查](../../../tests/test_house_parts.gd)覆盖备选的围墙镇、独立教堂和礼拜堂，窗数包含这些模板。`--seeds` 固定地形，轮换四组区域种子，用实际邻屋、连廊、立柱和家具复查窗前净空。[地块路线](../../../tests/test_settlement_routes.gd)走新增房型和两种村镇配置。[整图路线](../../../tests/test_settlement_world.gd)核对两入口并实走本次预设的全部房间、旅店巷、西门、台阶、修道院地下坡道和磨坊沟槽。原有 13 户、北侧门廊和 Water 返程另跑[主城路线](../../../tests/test_kingdom_ember_block.gd)。分别报告模板覆盖量、实际装配量和路线数。失败时从地块名、构件名和局部坐标回查源配方。

整图测试按区核对网格、玻璃参数、木石材质、家具变体和实例变换。海岛编辑器保留剖面预览，游玩时主城整体升高 4.25 米以容纳地下室。各区单独校验世界变换，屋内局部变换必须一致。`--site=walled` 仅在本次测试的内存中将八户村落替换为十三户围墙镇。默认预设与替代布局分别记录，不能相加。天气测试先用七份无效材质校验拒绝行为，随后要求 `PASS_porch_shelter=true` 和其余断言全部通过。

`--walk` 在 23 时走完整路线，`--morning` 改为 9 时，厨房上锁时改走 Water 缝隙。用 `--walk --site=water` 单独跑厨房和庭院排水沟，从进入到返程、松开爬行后恢复，全程沿用游玩相机。切换载荷只发生在折返点。每帧在原有中心、半径和镜头连续性检查之外，用 [settlement_framing.gd](../../../tests/settlement_framing.gd) 将 Jolt 实际表面顶点投影到视锥，检查近远裁面和四边。两条 Water 路线还要向上下左右四个轮廓点各发一条射线，取中心到边界的 99.5%，避开地面接触点。`clipped` 和 `edge_hidden` 必须同时为零。低矮洞口按水体底部留出镜头探测球的净空，窄槽根据相对侧墙找出通道方向，退出时让镜头随形体恢复。移动方向仍按玩家输入计算。

加 `--angles` 后，每处在正向之外再从 10 个初始偏航角进入。包括 2° 擦边、90° 侧视、斜后方和 180° 回望，每种载荷共 22 段。保留原有单帧位移小于 0.30 米、转角小于 5° 的要求。透明顶教学隧道仍须在箱子挡住起点时收镜，在隧道中保持 3 米以上视距。检查两轮日志中的 `SKIN` 行，再用 4K 分辨率复测载物路线。

`--water-views=<绝对目录>` 从当前跟随相机直接采图，要求目录已存在并启用渲染。厨房选第 22、48、119、228、420 帧，覆盖草叶、搁板和转身。排水沟选第 25、219、308、389、611 帧，覆盖收镜、穿行、反向和恢复。帧号从该段第一次观测算起。正面两段共 10 张，带 `--angles` 时共 110 张。脚本核对实际保存数，缺帧或使用无渲染模式都会报错退出。

例如 `-60_kitchen_water-119.png` 是从 −60° 开始的厨房路线第 119 帧。正向文件名省略角度。按路线名与帧号复查机位和角色轮廓。按需渲染时，阴影、环境动画和粒子的状态可能与连续录像不同。转向速度和遮挡以连续观测日志及录像为准。

厨房的 `PANTRY_GAP` 同时控制室内取物区、墙体开口、搁板和室外草丛避让范围。通过开口往外检查装饰网格的包围盒。草叶不带碰撞，单用物理射线会漏检。庭院排水沟的两端都要留出展开和折返的空间，菜摊木桶按最外层铁箍选边。回看 4K 画面时，重点看贴地草叶、两侧石墙、过梁，以及松开爬行后形体恢复的瞬间。

`--outlooks` 从通过物理净空检查的低窗中选取视距最长的一扇，最远比较 20 米。从玻璃内侧 0.58 米处向外采集，每间一张。默认布局覆盖 46 间，备选布局单独采集围墙镇 13 间。逐张核对窗框、窗套、外墙和邻屋。窄巷窗可能正对邻屋，贴窗的实墙、立柱或家具仍应回到配方处理。视野采集使用独立检查镜头，跟随相机由 `--walk` 验证。

## 家具制作与验收

[主城预设](../../../data/world/mainland.tres)在全尺寸王国区域启用 `courtyard`。[庭院生成器](../../../scripts/pcg/ember/commoners_block.gd)用区域细节种子生成八户住宅，东侧街道通过西门连接旅店巷。预览和游玩共用这套布局。旧草稿未设置该字段时保留原城墙和占地。

全尺寸主城的旅店巷另有五户，独立于西门庭院开关。[主城地表生成器](../../../scripts/gen/kingdom_surface.gd)按地块生成宽度、进深、檐高和朝向。两片住宅共用墙板、门洞、木构、屋顶和家具库。给新户型定尺寸时，扣除两端墙厚，先预留 1.38 米宽的通道，再按可用墙长选家具。后屋要核对城塔和斜城墙占地，前两户之间保留通向高屋的巷道。

[配方表](../../../data/props/furniture.tres)定义类别、尺寸、种子、变体数和材质。[造型生成器](../../../scripts/environment/furniture_parts.gd)负责板材、倒角、车木、拼接和支撑面。[家具接口](../../../scripts/environment/furniture.gd)提供摆放、合批和静态碰撞。[房间规划](../../../scripts/pcg/ember/commoners_plan.gd)按用途、墙面位置、楼层和剩余空间组合家具。保持分工，避免在房间脚本中重建网格或复制尺寸表。

1. **定尺寸和方向。** 以米为单位，原点在底面中心，局部 −X 朝使用者，+Y 向上，Z 沿墙。配方的 `size` 是成品外包尺寸，包含拉手、盖板和床柱。改变造型时在部件层调整尺寸，实例只旋转和平移。不要把成品非均匀缩放后继续使用原 UV 密度。
2. **制作构件。** 直板由 Godot 按截面挤出。车木腿和陶碗由 [Blender 脚本](../../../assets/models/make_furniture.py)旋转剖面生成。修改剖面后在仓库根目录运行下列命令，草稿路径另选新文件。脚本会重建 `assets/models/furniture_parts.json`。导出时将 Blender 的 XYZ 转成 Godot 的 XZ−Y，生成网格时反转三角形绕序。保留径向接缝和端盖分岛。

```powershell
blender -b --factory-startup --python-exit-code 1 -P assets/models/make_furniture.py -- "<新草稿绝对路径>.blend"
if ($LASTEXITCODE) { throw "家具部件生成失败" }
./verify.ps1 furniture procedural_props
```

3. **验 UV 布线。** 按下节检查 Blender 源件和最终实例使用的每个网格变体。记录用途、接缝位置、方向、允许重叠区域、最大误差、网格图和异常。共享材质默认仍用投影，家具单独打开 `joinery_uv`，顶点色 Alpha 控制木纹强度。
4. **验贴合。** 外包盒只用于候选筛选和净空预留。静态家具按最终网格三角面建立双面碰撞，沿用选定变体和同一刚体变换。不能用整件外包盒封住桌底、床底或炉口。用实际物理射线同时测应命中和应穿过的位置，覆盖转向、薄件和凹腔。改模型后重新检查，不把村镇小件的过滤规则套到家具上。
5. **验组合与通行。** 桌面附件在支撑矩形内落底，椅子朝桌端，工作台放木槌，柜台放账簿。先排主要家具，再放可选件。逐件检查房间边界、楼梯、通道、相邻物和使用方向。用 `tests/test_kingdom_ember_block.gd` 的 `--routes`、`--unloaded` 和 `--visibility` 分别检查负重、空载和相机。保留同种子、同机位成对截图和视频。角色走通、相机可读和玩家验收分别记录。

6. **验主城接入。** 对 `tests/test_kingdom_ember_block.gd` 分别传入 `--capital` 和 `--capital --unloaded`。检查区域预留、预览合批、游玩碰撞面和屋顶遮雨范围。从旅店巷穿西门到庭院，逐户进出，检查楼梯与返程，记录跟随相机的遮挡、出画和裁切次数。

7. **验旅店巷。** 同一脚本运行 `--plans` 检查换种子和复现，再分别运行 `--inn`、`--inn --unloaded`。核对五户房间内是否有其他建筑的碰撞面，低位射线应穿过门洞并命中左右石基。沿旅店巷双向走，逐户进门、转身、离开，检查实际家具碰撞和跟随相机。

## 程序化模型的 UV 检查

先查材质实际读哪个通道。检查生成和变形后的最终三角面，不能只检查源模板。新增部件、改截面、重排索引、变形、切档和合批后都要复查。按通道用途选择判据。

| 用途 | 布线和复查要点 |
|---|---|
| 住宅构件 | Blender 的 `MaterialMetres` 对每个平面按最长边定 U，法线叉乘 U 得到 V。硬边切缝，按面分岛。刚性窗组、五金等保留源 UV，变长梁板和瓦片在变形后重新按米投影。允许重复材质跨 0–1 和面间重叠，烘焙需另做唯一图集。木材开启 `joinery_uv`。逐三角形检查最终索引、法线、切线、UV 面积、方向及边长，沿用家具的误差上限。 |
| 家具重复材质 | UV0 每单位 1 米。长板 U 沿长轴，V 绕截面，端盖独立投影。车木和陶碗按剖面段展开锥台，在 +X 切缝，车木 U 沿轴向。各硬边和部件可复用同一纹理区域，允许跨 0–1。不能直接用作唯一烘焙图集。 |
| 树皮与棕榈 | 跨角度接缝时走短弧。复查弯曲、分叉和根部的纹理方向，以及各档切换时的接缝。 |
| 岩石烘焙图集 | 检查图集边界、留白、镜像和切线。共边两侧保留各自 UV，检查法线连续性和低 mip 串色。UV2 的崩边权重单独核实。 |
| 叶片与花梗 | 核对叶脉方向、烧蚀范围和负 U 标记。承载着色器标记的退化坐标不按米制贴图判定。 |

建筑与家具共用[网格检查](../../../tests/test_furniture.gd)。用最终渲染网格按索引逐三角检查坐标、正反面、退化面及跨材质重复面。比较 UV 与三维的三条边长和面积比。相对误差上限为 0.5%，Blender 导出阶段边长误差上限为 0.1%。再由 Godot `SurfaceTool.generate_tangents()` 逐表面重算，检查每个顶点的切线长度、方向和副切线符号。按本库的展开方向，V 轴为法线叉乘 U，Godot 切线的 W 分量应为 −1。仅检查棋盘图和正交性会漏掉符号错误。另查家具尺寸、接触面、重建、变体差异和共享批次。失败时定位到地块、材质表面或家具变体，再修生成器。

用后台捕获程序出 10 cm 棋盘图，红线标 U 等值线，蓝线标 V 等值线。沿长边、锐角、曲面过渡、端盖和内壁找拉长、反转、突然变密和接缝跳变。结合实际材质近景复核，逐面等距仍可能出现跨岛断纹。使用新的输出目录。

```powershell
$env:GODOT = & ./tools/godot-path.ps1 -Console
$out = (New-Item -ItemType Directory "screenshots/review/$(Get-Date -Format yyyyMMdd-HHmmss)-furniture/grid").FullName
python -B tools/capture.py --script res://tests/test_furniture.gd -- --grid $out
if ($LASTEXITCODE) { throw "家具 UV 检查失败" }
```

## Demo 高模

**当前先制作、验收并交付可编辑的源高模。生存 Demo 全距离使用高模，暂停减面、新增 LOD 和性能优化。** 已有分档资源保留给独立预览和 PCG 检视。下面的分档预算和切换步骤适用于后续明确恢复分档的任务。高模仍需检查造型、材质、几何、挂点和实际面数，超出预算如实记录。

- [采集物源文件](../../../production/models/harvest/model.blend)保留叶脉、菌盖、菌柄、附件和地面细节。成熟状态含全部附件的三角形数为浆果灌木 197,824、小麦 88,676、奇亚籽 197,916、野生菌菇 62,132，合计 546,548。采摘状态仍由玩法控制。
- [海岸源文件](../../../production/models/beach/model.blend)的岩石原件每块 196,608 个三角形，按配方生成岩层、裂面和苔藓。棕榈、草、小花和贝壳使用完整模板。碰撞代理和可见性剔除独立保留。
- 按[高模导出步骤](../../modules/procedural-props.md#survival-demo-source-meshes)生成专用资源。双击 `run-slime.bat`，按 F5 复查开局、采集距离和远景，核对实际网格与源文件的三角形数。单一高模资源的数组下标也是 0，验收时必须区分它与旧版减面 LOD0。

## 先试一次

按[视觉轮次](../../playbook.md#visual-rounds)保存基线。修改配方后重新取景，用 `beach_props` 看树根和层岩，`palm_detail` 看树冠，`shore_side` 看岩石侧面。

试着把 `terrace.shape.edge_chips` 从 `0.94` 改为 `0`，再试 `0.5`。石沿的缺口和明暗会一起减弱，岩层数量和主裂缝保留。把数值改回去，再单独改变 `wind_palm.shape.fibres`。树皮纹理和松散纤维的数量会变化，树冠保持原样。比较时固定配方种子、地图种子、天气和机位。

| 想改什么 | 从哪里改 | 何时需要 Blender |
|---|---|---|
| 改树弯曲程度、岩层数、草叶疏密 | [全岛](../../../data/props/props.tres)或[沙滩](../../../data/props/beach_props.tres)配方的 `shape` | 现有参数可以直接重载 |
| 改散布种子、棕榈锚点 | [environment.json](../../../data/environment/environment.tres) 的 `beach_seed`、`palm_xz` | 只改布局时无需重建模板 |
| 增加一种变形，例如沿高度扭转树干 | [beach_parts.gd](../../../scripts/environment/beach_parts.gd) 或 [shore_rock.gd](../../../scripts/environment/shore_rock.gd) | 能从已有顶点计算就沿用现有模板 |
| 改叶鞘结构、草叶截面、岩石切面或烘焙细节 | [make_beach.py](../../../assets/models/make_beach.py) 和 [shore_sculpt.py](../../../assets/models/shore_sculpt.py) | 改完生成脚本后重建并重新导入 |

## 从参考图拆出参数

对照[沙滩资产图](../../../ref/environment/island-beach/02-beach-props.png)和[美术方向](../art-direction.md)，先看远处能辨认的轮廓，再看近处的转折和接地。会改变剪影的部分用几何表现。只改变表面明暗的细节可以烘到贴图。沿用项目色相组，通过明度和饱和度做变化。

| 资产 | 控制轮廓 | 控制近景细节 |
|---|---|---|
| 棕榈 `wind_palm` | `height`、`radius` 定尺寸。`lean` 是树顶横向偏移，`bow` 是中段相对直线的偏移。树冠看 `fronds`、`span`、`droop` | `bark_relief` 控制翘起的叶鞘。`fibres` 控制顺纹和分叉细丝。`root_span` 控制根系伸展 |
| 岩石 `rock` | `beds`、`rise` 叠层，`gap` 切开断面，`roundness`、`waist` 改变风化轮廓 | `joint_depth` 压出仍然相连的裂缝。`edge_chips` 控制崩边。`moss` 控制局部苔藓 |
| 草丛 `sedge` | 配方顶层的 `blades` 控制每丛叶数。叶片高度、宽度、拱出距离和下垂程度放在 `shape` 里 | 叶片有折面和叶脉。只有变体 0 使用 `blooms` 和 `bloom_size` 生成花朵 |

**三种石头共用一个生成器。** `terrace`、`fault`、`boulder` 是地图使用的配方名，三者都用 `shape.type = "rock"`。例如保留 `terrace` 的三层结构，加入 `gap = 0.08`，每层就会分为两块。再加 `roundness = 0.5` 可以磨圆两侧。调小 `gap` 到零就能重新合拢。参数范围和默认值见[模块参数表](../../modules/procedural-props.md#beach-recipes)。

## 重建 Blender 部件

先保存需要保留的手工修改。生成脚本会覆盖下面列出的输出，单独编辑 `.blend` 不会回写生成脚本。通过 Blender MCP 可在当前 Blender 中运行 `make_beach.py` 的 `build()`，它会新建一个部件场景。需要从干净环境复现时，在仓库根目录运行以下 PowerShell 命令。若 `blender` 不在 PATH 中，换成实际可执行文件路径。

```powershell
blender --background --factory-startup --python-exit-code 1 --python assets/models/make_beach.py
if ($LASTEXITCODE) { throw "Blender build failed" }
$env:GODOT = & ./tools/godot-path.ps1 -Console
& $env:GODOT --headless --path . --import
```

| 输出 | 核对内容 |
|---|---|
| [beach_parts.blend](../../../production/models/beach/model.blend) | 检查岩石高模和部件几何。展示用的位置、缩放不参与游戏摆放 |
| [beach_parts.json](../../../assets/models/beach_parts.json) | 运行时读取 `rock`、`bark`、`fibres`、`root`、`frond`、`blade`、`daisy`、`shell` 八个模板。导出用局部坐标，将 Blender 的 `(x, y, z)` 转成 Godot 的 `(x, z, -y)` 并反转三角形绕序 |
| [shore_relief.png](../../../assets/textures/shore_relief.png) | 岩石的六个面分别展开。在 Godot 中图集上半是完整岩面，下半是崩边岩面。相邻面的共边需要相同的切削深度 |
| [palm_grain.png](../../../assets/textures/palm_grain.png) | 可重复的纵向纤维。用弯曲前的坐标计算纹理，检查树干背面的接缝和树根走向 |

两张贴图都存线性数据。红、绿通道保存切线空间法线的两个分量，蓝通道保存凹陷明暗或纤维亮度。导入时保留蓝通道和 mipmap。修改网格分辨率、顶点顺序或通道含义时，同步检查 Godot 解码、远距离网格和对应着色器。导入贴图后重新启动 PCG 预览。

## 保持变体可复现、可合批

1. [PropRecipes](../../../scripts/environment/prop_recipes.gd) 根据配方名、配方 `seed` 和变体序号确定造型。每次重建只生成 `variant_count` 份，摆放种子对变体数取模选取一份。改配方名也会改变结果。
2. [IslandProps](../../../scripts/environment/island_props.gd) 合并两张配方表，按沙滩、草甸、海岸、石墙、礁石和海底分区提交。[BeachPatch](../../../scripts/environment/beach_patch.gd) 读取地形坡度和水位，摆放棕榈、石块和草丛，再生成沙面接触遮罩。岩石尺寸变化会影响周围避让的草。保留两张表内已有的配方名，新增配方还需让散布规则选中它。
3. [MeshBatch](../../../scripts/environment/mesh_batch.gd) 按同一网格对象和材质 ID 分组。朝向、位置、整体缩放可由实例变换承担。需要不同结构时增加少量共享变体。树干、根和纤维共用一个表面，树冠单独一批。实例颜色和自定义数据需要着色器配合，使用前检查已有通道用途。

批次数和绘制调用分开看。以默认沙滩局部为例，一棵棕榈使用两个部件，三种岩石各用两个变体，草用三个变体，全部出现时合计 **11 组**。增加岩层或纤维会增加三角形数量，即使批次数不变。先在游戏机位检查轮廓，再决定是否值得增加几何。

## 近景和远景

**恢复分档制作后，先定使用场景和面数目标，导出后逐档实测。** 记录最近观察距离、常用跟随镜头下的屏幕尺寸、同屏数量和可见状态。保留可编辑的 Blender 源高模。LOD0 指游戏实际使用的最近档，高模只有在直接用于近景时才计作 LOD0。只交付源模型时也要报面数，明确哪些档位尚未制作或接入。

### LOD0 保真验收

**最近交互距离下，LOD0 与源高模应基本看不出区别。** 面数是成本约束，不能代替画面验收。先锁定要保留的可见特征，再删减被遮挡或肉眼难以分辨的分段。不要为了达到某个减面比例牺牲可见质量。

1. 保留未经修改的源高模。固定种子、姿态、采摘状态、机位、光照、材质和渲染设置，至少拍正面和一个能看出厚度的侧面。按目标分辨率和正常比例并排或交替查看，记录测试距离或占屏尺寸。没有正式机位时注明是独立预览。
2. 分两步检查材质和几何。先对照 Blender 原材质高模与引擎高模，确认颜色、粗糙度、凹凸、纹理尺度与方向都保留下来。再用引擎交付材质同机位比较高模和 LOD0。保留关键部位的原尺寸局部图，检查叶脉是否被叶面遮住、菌盖斑纹和菌柄纤维是否清晰。即使两档一致，只要两者一起丢失了可见细节，近景也不通过。独立视口通过后仍需核对游戏实际加载的资源和档位。
3. 先看能否一眼分辨，再放大定位差异。核对外轮廓、疏密、接地、阴影、高光和表面细节。尤其留意叶缘和叶脉、浆果纵棱、麦芒、花瓣、菌褶、菌丝与地面碎屑。
4. 轮廓重合率只反映外形。比较前景颜色差异时采用两图前景的并集，避免背景稀释误差。指标合格仍需目视检查。若差异明显，恢复关键几何或烘焙贴图后重测，并双向检查 LOD0 ↔ LOD1。若与硬预算冲突，记录画面、面数和性能取舍，待确认后再改限制。缺少基线或对照的项目标为未验收。

### LOD 分级

按屏幕占用选择档数和切换点。下表给出可重复摆放的植被示例。小物件可以合并档位。PCG 检视岛的[岩石](../../../scripts/environment/shore_rock.gd)、棕榈、草丛和小花共用三档流程。每块岩石主体依次为 2,352、1,200、588 个三角形，苔藓叶簇另计。完整配方还需合计各岩层或断块。贝壳保留单档。

| 档位 | 检查机位 | 保留什么、先减什么 |
|---|---|---|
| LOD0 近景 | 最近交互距离 | 与高模基本无法区分。保留采摘点和果实状态，烘焙后复核细纹与高光 |
| LOD1 中景 | 常用跟随镜头 | 先减叶片纵向分段、茎秆径向分段和菌盖环数，保留叶簇密度和主枝 |
| LOD2 远景 | 仍需辨认种类的位置 | 合并穗粒、花瓣和细枝，保留果实色块、花穗朝向和菌盖层次 |
| LOD3 极远景 | 远眺或俯视 | 用简化轮廓保留株形和主要色块。单独评估剔除，避免整簇突然消失 |

下面是四种采集物的**单株或单簇预算**，按成熟状态计入所有可见实例和随模型提交的地面装饰。[生成器](../../../assets/models/make_harvest_lods.py)与 [Godot 专项测试](../../../tests/test_harvest_lod.gd)会逐档检查这些上限。其他资产按同屏密度和整帧余量单独估算。

| 资产 | LOD0 | LOD1 | LOD2 | LOD3 |
|---|---:|---:|---:|---:|
| 浆果灌木 | 80,000 | 16,000 | 3,200 | 300 |
| 小麦 | 45,000 | 13,000 | 2,600 | 120 |
| 奇亚籽 | 72,000 | 15,000 | 2,200 | 250 |
| 野生菌菇 | 34,000 | 8,000 | 1,600 | 120 |

**独立预览实测。** [四档模型](../../../production/models/harvest/harvest_lods.blend)和[源高模](../../../production/models/harvest/model.blend)分开保存。四种各一份时，Godot Forward+ 可见通道依次提交 219,260、46,386、8,675、728 个三角形。中景沿用近景的生长布局，保留叶簇、果棱、麦芒和花序。远景同步保留主要分枝，减少切入下一档时的跳变。重建后查看 `screenshots/harvest/lod/counts.json` 中的主体、附件和地面明细。按[预览步骤](../../modules/procedural-props.md#harvest-lod-preview)将中间文件烘焙为每种植株一份 `.res`，用 `-- fidelity` 核对高模和 LOD0，并检查两种视角下的 24 组相邻切档。另见[运行时复核](../iterations/2026-12-13-prop-lod.md#运行时复核)。

同一种子、变体和状态下，各档共用局部原点、尺寸、朝向和挂点。切档只改变渲染细节，不重新抽取变体或改变碰撞、产量和采摘状态。拓扑允许时可在 Godot 的 `ArrayMesh` 表面提供多组 LOD 索引。分离网格需要核对运行时选择逻辑。逐档强制显示检查造型，再让镜头从近到远、从远到近跨过边界，记录实际选档、切换位置、轮廓跳变和附件漂移。仅有命名为 LOD 的集合无法证明自动切换生效。

### 面数检查

1. **Blender 源文件和导出件。** 重新打开交付文件，按资产、变体、状态和档位隔离待测对象。读取应用修改器后的网格，调用 `mesh.calc_loop_triangles()`，统计 `len(mesh.loop_triangles)`。排除展示台、灯光、其他档位和隐藏备份。主体、可摘附件、地面装饰分列，合计按可见实例累加。例如七颗果实共享一份网格，摆放成本仍计七次。
2. **Godot 渲染网格。** 读取每个三角形表面当前档的索引数除以 3，无索引时用顶点数除以 3。显式分档的独立网格同时记录实际顶点数和索引引用的顶点数。移除未引用顶点时按原索引重排，保留 UV 接缝、法线、切线和顶点色。逐表面求和，再按各档实际提交的实例数相乘并汇总。检查索引范围、坐标有限性、零面积和同一网格内的重复三角形。查重时对三个顶点的位置排序，忽略绕序和 UV 接缝。无效几何应使检查失败，别用碰撞网格替代渲染网格。
3. **预算与画面。** 比较相同状态下的各档实测值和目标。若超出预算或远档面数反增，定位最贵的部件并记录取舍。固定种子、机位和光照复查近景、跟随和远景。另测整帧图元、绘制调用和帧时间，按[当前指标](../../../data/metric_targets.json)判定。阴影、倒影等额外通道会影响整帧成本。

[几何测试](../../../tests/test_beach_props.gd)覆盖三档网格、切换缓冲和实例恢复。[可见性探针](../../../tools/probe_prop_visibility.gd)暂停自动选档，单独估算 LOD0 成本。实测时还要核对每批所选网格的索引数和保留实例数。PCG 检视岛整帧超过 200 万图元预警，超过 300 万不通过，同时遵守 12 ms、120 次绘制上限。对照[原生 LOD 计数差异](../iterations/2026-12-12-pcg-lod.md)和[本轮切档与整岛实测](../iterations/2026-12-13-prop-lod.md)。

## 验证和交付

- 每个资产按 `变体与状态 | 源高模或档位 | 主体 + 附件 + 地面 = 实测三角形 | 目标 | 几何检查 | 游戏选档证据` 记录。区分未制作、未接入、未测和实测结果。分别报告源文件检查、项目回归和游戏内验收，附同机位对照图或回放。
- 运行 `./verify.ps1 -Quick` 和 `./verify.ps1 beach_props procedural_props island_playground material_wetness weather islet`。新增参数时，补上合法范围、固定种子重建、单参数变化和其他部件不受影响的测试。
- 按[视觉轮次](../../playbook.md#visual-rounds)在修改前保存基线，修改后用新标签比较。每轮最多改两组参数。对照 `hero`、`beach`、`beach_props`、`shore_side`、`palm_detail`，记录同机位的批次、绘制调用、图元数和帧时间。性能和画面分别按[视觉契约](../../contract.md)验收。
- 导入失败时先看报错里的配方名和字段。遇到 `bark.indices`、`frond.leaf`、`rock.uv` 等字段错误，回查生成脚本和导出的数据，确认所有输出来自同一次生成。不要直接修生成场景。

**当前范围**覆盖整张 PCG 地图。沙面接触遮罩、全局湿度与岩石水线已经接入。生存岛的草丛和棕榈还能单独浸湿、起火和烧焦，树干碰撞保持不变。具体规则和后续设想见 [PCG 与环境交互](pcg.md)。
