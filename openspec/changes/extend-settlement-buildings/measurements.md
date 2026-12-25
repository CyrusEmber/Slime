# 聚落建筑与透明窗验收记录

按[制造流程](../../../docs/design/world/procedural-models.md)复查。文中的截图、视频、日志和 [Blender 草稿](../../../production/.local/architecture/houses/20261225-024427/house-kit.blend) 保存在本机。仓库保留生成器、构件数据、配方和测试。以下为自动检查和画面复查记录，游玩手感待体验确认。

## 装配范围

Godot 4.7.2、Forward+、Jolt。比对 `pcg_test` 和 `play_test` 的网格、材质、变换及家具实例。主城剖面预览与游玩时地窟顶部相差 4.25 米，单独检查世界坐标。

| 游玩配置 | 房间入口 | 窗组 | 家具及台面物件 | 窗景 |
| --- | ---: | ---: | ---: | --- |
| 默认主城、河谷和栈桥村落 | 46 | 525 | 187 | [全部 46 间](../../../screenshots/review/20261225-055130-pcg-outlooks/play/) · [装配日志](../../../screenshots/review/20261225-055130-pcg-outlooks/play.txt) |
| 同一地图将村落切换成围墙镇 | 51 | 570 | 195 | [替换区 13 间](../../../screenshots/review/20261225-055130-pcg-outlooks/walled/) · [装配日志](../../../screenshots/review/20261225-055130-pcg-outlooks/walled.txt) |

默认配置含旅店巷 5 户和西门庭院 8 户。围墙镇在内存中替换 8 间栈桥房，两行不能相加。窗组也含塔楼、门楼、教堂等立面。作业棚保留装卸面与工作位。帐篷、废墟、工事射孔和未投放的测绘模型不计入住宅。

| 实装分区 | 入口 | 家具及台面物件 | 立面和窗景抽查 |
| --- | ---: | ---: | --- |
| 旅店巷 | 5 | 14 | [转角住宅](../../../screenshots/review/20261225-055130-pcg-outlooks/play/corner.png) |
| 西门庭院 | 8 | 36 | [临水拱窗](../../../screenshots/review/20261225-055130-pcg-outlooks/play/-1_1_0.png) |
| 主城公共及作业建筑 | 9 | 44 | [军械库](../../../screenshots/review/20261225-055130-pcg-outlooks/play/armoury_28.png)、[庄园](../../../screenshots/review/20261225-055130-pcg-outlooks/play/manor_25.png) |
| 磨坊聚落 | 5 | 11 | [厨房边窗](../../../screenshots/review/20261225-055130-pcg-outlooks/play/kitchen_2.png)、[圆形磨坊](../../../screenshots/review/20261225-055130-pcg-outlooks/play/mill_4.png) |
| 林场 | 3 | 19 | [原木长屋](../../../screenshots/review/20261225-055130-pcg-outlooks/play/longhouse_2.png) |
| 陶坊 | 4 | 28 | [陶饰窗楣](../../../screenshots/review/20261225-055130-pcg-outlooks/play/pottery_4.png) |
| 矿场 | 1 | 7 | [卷扬机房](../../../screenshots/review/20261225-055130-pcg-outlooks/play/winder_0.png) |
| 港口 | 3 | 16 | [码头库房](../../../screenshots/review/20261225-055130-pcg-outlooks/play/wharf_0.png)、[灯塔](../../../screenshots/review/20261225-055130-pcg-outlooks/play/beacon_3.png) |
| 栈桥村落 | 8 | 12 | [木屋](../../../screenshots/review/20261225-055130-pcg-outlooks/play/deck_1.png) |
| 围墙镇替换区 | 13 | 20 | [门楼](../../../screenshots/review/20261225-055130-pcg-outlooks/walled/deck_11.png) |

家具数按实装实例计算。同一套房型换种子后，桌面摆件会随支撑面和预留空间变化，独立模板的件数不作为实装总数。

窗景使用独立检查相机，在每间房符合净空的低窗里选取视线最长的一扇，从玻璃内侧 0.58 米拍摄。视线仍受真实邻墙、街巷和植被限制。可查看[海岸](../../../screenshots/review/20261225-055130-pcg-outlooks/play/-1_1_0.png)、[军械库街景](../../../screenshots/review/20261225-055130-pcg-outlooks/play/armoury_28.png)、[木场](../../../screenshots/review/20261225-055130-pcg-outlooks/play/longhouse_2.png)、[磨坊厨房](../../../screenshots/review/20261225-055130-pcg-outlooks/play/kitchen_2.png)、[陶坊](../../../screenshots/review/20261225-055130-pcg-outlooks/play/pottery_4.png)和[门楼石墙外侧](../../../screenshots/review/20261225-055130-pcg-outlooks/walled/deck_11.png)。移动时的跟随相机另行逐帧测量。

## 构件、布线和碰撞

- Blender 5.3.1 从[源脚本](../../../assets/models/make_houses.py)在独立目录重建 30 个构件。两次[导出数据](../../../assets/models/house_parts.json)逐字节一致，SHA-256 为 `92D79833EFD7CE62B6A58754D430A8F3AC35CCECB599E170CDB6883E902CD958`。
- [Blender 回读](../../../screenshots/review/20261225-020655-settlement-glazing/blender-audit.txt)确认 2,530 个顶点、1,885 个按面展开的 UV 岛、3,835 条硬边接缝、3,900 个三角面。独立[复核草稿与构件数据](../../../screenshots/review/20261225-020655-settlement-glazing/draft-check.txt)时，两份草稿都通过了检查，故意改动近景标记的副本被拒绝。
- [全模板审查](../../../screenshots/review/20261225-020655-settlement-glazing/house_parts.txt)共 113 组外壳及局部组件，300 个材质表面，679 扇窗。近景 660,612 三角面，远景 295,056 三角面。这里包含备用布局与独立模板，单帧绘制量另受视点和剔除影响。
- [建筑 51 张棋盘图](../../../screenshots/review/20261225-020655-settlement-glazing/uv-grid/)与[家具 25 张棋盘图](../../../screenshots/review/20261225-020655-settlement-glazing/prop-grid/)采用 10 cm 格。UV0 按一米一单位平铺，允许不同表面共用纹理空间。逐三角检查方向、边长、法线与切线，边长与面积的最大相对误差为建筑 0.00238%、[家具](../../../screenshots/review/20261225-020655-settlement-glazing/furniture.txt) 0.00149%，上限 0.5%。25 个家具变体共 14,604 三角面。此项不涉及光照贴图 UV2。
- 逐个材质表面用 Godot 重新生成切线参照。建筑的 W 分量原为 +1，300 个表面都与参照不符。改为 −1 后，[建筑](../../../screenshots/review/20261225-020655-settlement-glazing/kit-uv-last.txt)和[家具](../../../screenshots/review/20261225-020655-settlement-glazing/furniture-uv-last.txt)的方向和符号均一致，未检出跨材质重复三角面。
- 玻璃使用厚 12 mm 的实体和背面剔除，Alpha 0.105。门窗和家具接触面取自实际网格。两侧各距玻璃中心 0.30 米的射线需先击中对应玻璃面，误差限 2 mm。每间房至少一扇低窗在内侧 0.58 米、外侧 1 米没有阻挡。门楼加测外层城墙和窗边实体。[四个区域种子](../../../screenshots/review/20261225-020655-settlement-glazing/garden-seeds.txt) 76、173、2026、2485 共复查 2,507 个窗位。
- [项目测试入口 10/10](../../../screenshots/review/20261225-020655-settlement-glazing/full-delivery-suite.txt)覆盖玻璃材质、双向法线、LOD、家具、通行与相机。[4K 实时透视测试](../../../screenshots/review/20261225-020655-settlement-glazing/glass.txt)对十字、圆拱、原木、陶格、铁格、尖拱和玫瑰窗分别从两侧观测远处的红蓝换色。14 次最小通道差为 0.7412，均超过 0.70。

## 实走与跟随镜头

只统计正式游玩入口的跟随相机，夜间和围墙镇两轮、营业时段一轮以及下方 Water 多角度往返合计 **232 段、157,500 帧**。同一个房间可能以不同方向、时段和载荷重复进入。全程角色中心无遮挡、未出画，真实形体表面投影无裁切。单帧最大位移为 0.28001 米，最大转角为 4.8942°。

下表每组分别执行 0.35 kg 载物和空载两轮，60 Hz。正式场景夜间与围墙镇替代布局共 134 段、89,240 帧。默认入口每轮覆盖 46 间房、旅店巷两段、西门两段、台阶两段、修道院水晶往返与磨坊沟槽往返。另在围墙镇走完替换区的 13 间房。加上地块复测和原有路线共 276 段、198,224 帧，包含重复地点。所有观测中的遮挡、出画、裁切计数均为零。单帧上限沿用 0.30 米和 5°。

| 场景 | 路段数 | 载物帧数 | 空载帧数 | 最大位移（米） | 最大转角（度） |
| --- | ---: | ---: | ---: | ---: | ---: |
| 独立地块与两种栈桥布局 | 46 × 2 | [16,255](../../../screenshots/review/20261225-020655-settlement-glazing/door-cargo-final.txt) | [15,554](../../../screenshots/review/20261225-020655-settlement-glazing/door-empty-final.txt) | 0.28000 | 4.7625 |
| 默认游玩入口 | 54 × 2 | [43,070](../../../screenshots/review/20261225-020655-settlement-glazing/play-main-cargo.txt) | [39,901](../../../screenshots/review/20261225-020655-settlement-glazing/play-main-empty.txt) | 0.28001 | 4.8942 |
| 围墙镇替换后的栈桥区 | 13 × 2 | [3,160](../../../screenshots/review/20261225-020655-settlement-glazing/play-walled-cargo.txt) | [3,109](../../../screenshots/review/20261225-020655-settlement-glazing/play-walled-empty.txt) | 0.28000 | 3.3428 |
| 原旅店巷 | 7 × 2 | [4,445](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-inn.txt) | [4,186](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-inn-empty.txt) | 0.28000 | 3.6892 |
| 主城西门与八户庭院 | 10 × 2 | [18,889](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-court.txt) | [17,520](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-court-empty.txt) | 0.28000 | 3.4151 |
| 庭院八户独立回归 | 8 × 2 | [16,754](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-drain.txt) | [15,381](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-drain-empty.txt) | 0.28000 | 4.3717 |

[营业时段复测](../../../screenshots/review/20261225-020655-settlement-glazing/play-morning.txt)在 9 时走完 54 段、43,114 帧。此时厨房正门上锁，Water 从搁板下进出。沿途包含居民、商贩、巡逻和休息点。最大单帧位移 0.28001 米，最大转角 4.8942°。实装各组的逐帧顶点投影均未超出视锥。

[原庭院排水沟](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-drain.txt)另测 Water 双向通行与恢复，返程后形体中心高度恢复至 0.463 米。另核对[主城布局](../../../screenshots/review/20261225-020655-settlement-glazing/legacy-plans.txt)、[门口追击](../../../screenshots/review/20261225-020655-settlement-glazing/outpost.txt)、[日常活动](../../../screenshots/review/20261225-020655-settlement-glazing/settlement_life.txt)、[碰撞边界](../../../screenshots/review/20261225-020655-settlement-glazing/collision_bounds.txt)、[厨房工作位](../../../screenshots/review/20261225-020655-settlement-glazing/mill_croft.txt)和[檐下避雨](../../../screenshots/review/20261225-020655-settlement-glazing/weather_surfaces.txt)。

## Water 过门与返程

[修正前的实装观测](../../../screenshots/review/20261225-020655-settlement-glazing/water-before1.txt)中，厨房 488 帧有 40 帧裁掉了部分水体，排水沟 667 帧有 294 帧裁切。只看中心和固定半径时，两次都记为零。排水沟单帧最大位移 1.0892 米，最大转角 157.19°。

对上锁厨房的 0.62 米低开口和庭院 0.40 米宽排水沟，各跑正面、2°、25°、−60°、90°、105°、−120°、126°、135°、160°、180° 共 11 个初始朝向。每次连续爬入、折返、松开爬行并恢复形体。用 Jolt 真实顶点检查视锥和裁面，沿上下左右四个轮廓方向检验遮挡。射线取中心到轮廓的 99.5%，避开接地顶点。

| 载荷 | 往返段数 | 观测帧数 | 轮廓裁切 | 轮廓遮挡 | 最大位移（米） | 最大转角（度） |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 0.35 kg | 22 | [12,705](../../../screenshots/review/20261225-020655-settlement-glazing/play-water-cargo.txt) | 0 | 0 | 0.280003 | 3.3524 |
| 空载 | 22 | [12,441](../../../screenshots/review/20261225-020655-settlement-glazing/play-water-empty.txt) | 0 | 0 | 0.280004 | 3.3547 |

这 44 段、25,146 帧单列，包含重复地点。原有中心遮挡、出画和固定半径裁切也全部为零。最大轮廓坐标为半画幅的 96.35%，出现在从 135° 回看排水沟时。[透明顶隧道](../../../screenshots/review/20261225-020655-settlement-glazing/tunnel_camera.txt)起点受箱子限制，距离 1.549 米。进入透明顶区域后，最近视距 4.727 米。

[排水沟独立复测](../../../screenshots/review/20261225-020655-settlement-glazing/water-near-matrix.txt)在原点与主城偏移坐标分别采用 0.05 米和 0.30 米近裁面，各测载物与空载。8 次往返的轮廓遮挡和裁切均为零。

厨房门外的草叶没有碰撞体。[检查装饰网格](../../../screenshots/review/20261225-020655-settlement-glazing/garden-before-house_parts.txt)发现草丛侵入低处视线。让庭院种植和室内通道共用开口尺寸后，[预览与游玩](../../../screenshots/review/20261225-020655-settlement-glazing/house_parts.txt)和[四个种子](../../../screenshots/review/20261225-020655-settlement-glazing/garden-seeds.txt)均通过。市场木桶的铁箍原来会[侵入折返区](../../../screenshots/review/20261225-020655-settlement-glazing/drain-clearance-red.txt)。生成时检查摊位两侧，选择不占用通道的一端。

[4K 游玩复核](../../../screenshots/review/20261225-055401-kitchen-and-angles/v2.txt)复走 22 段载物路线。额外保留[80 张斜视与回望抽帧](../../../screenshots/review/20261225-055401-kitchen-and-angles/angles/)，每个附加角度分别截取厨房和排水沟各四帧。与下方成对视频和截图单独计数。

使用 `--water-views` 从游玩相机[复拍 110 张 4K 画面](../../../screenshots/review/20261225-060602-water-views/)。每段五张，含正面和上面 80 张的同机位复拍。核对[连续观测日志](../../../screenshots/review/20261225-060602-water-views/run.txt)和[无渲染模式拒绝记录](../../../screenshots/review/20261225-020655-settlement-glazing/reject-water-headless.txt)。

本次 4K 复拍共观测 22 段、12,705 帧，最大单帧转角 3.3529°，轮廓遮挡和裁切为零。作为补充，在 110 张截图中每隔 3 像素取样，估算蓝色水体主体的外框。距画边最近的是 [135° 排水沟第 25 帧](../../../screenshots/review/20261225-060602-water-views/135_courtyard_water-025.png)，距上沿约 90 像素。80 对同机位截图的外框位置最大相差约 12 像素，出现在[厨房第 420 帧](../../../screenshots/review/20261225-060602-water-views/90_kitchen_water-420.png)。抽帧留白只描述这些画面，全程裁切仍以逐帧形体投影为准。

| 回放位置 | 正向 | 侧视 | 回望 |
| --- | --- | --- |
| 厨房低口 | [0°](../../../screenshots/review/20261225-060602-water-views/kitchen_water-119.png) | [90°](../../../screenshots/review/20261225-060602-water-views/90_kitchen_water-119.png) | [135°](../../../screenshots/review/20261225-060602-water-views/135_kitchen_water-119.png) |
| 排水沟折返 | [0°](../../../screenshots/review/20261225-060602-water-views/courtyard_water-389.png) | [90°](../../../screenshots/review/20261225-060602-water-views/90_courtyard_water-389.png) | [135°](../../../screenshots/review/20261225-060602-water-views/135_courtyard_water-389.png) |

## 临时看板 · 住宅建筑

每行是该项调整当时的前后版本，使用同一组机位或操作输入。角色遇阻或恢复通行后，同一时刻的位置会不同。看板可检索 18 组、318 对同名 3840 × 2160 截图和 36 个 H.264 视频。两版时长差小于 0.1 秒，已核对开头、中段和末段解码及跳转。

切线检查组前半段使用正式材质，8 对截图逐字节一致。后半段用检查材质显示切线符号。橙色表示 W 为 +1，青色表示 W 为 −1，白线间距为 10 cm。这些颜色只用于检查。

| 检查内容 | 条目 | 截图对 | 同帧截图 | 视频 |
| --- | --- | ---: | --- | --- |
| 主城、河谷和村镇的外墙与通窗 | [20261225-031652-settlement-glazing](../../../screenshots/temporary/住宅建筑/20261225-031652-settlement-glazing/) | 22 | [前](../../../screenshots/temporary/住宅建筑/20261225-031652-settlement-glazing/v1/view-233.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-031652-settlement-glazing/v2/view-233.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-031652-settlement-glazing/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-031652-settlement-glazing/v2/motion.mp4) |
| 各用途房间的陈设与留空 | [20261225-031434-settlement-rooms](../../../screenshots/temporary/住宅建筑/20261225-031434-settlement-rooms/) | 20 | [前](../../../screenshots/temporary/住宅建筑/20261225-031434-settlement-rooms/v1/view-137.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-031434-settlement-rooms/v2/view-137.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-031434-settlement-rooms/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-031434-settlement-rooms/v2/motion.mp4) |
| 窗格、花箱、木作和屋顶 | [20261225-031824-building-detail](../../../screenshots/temporary/住宅建筑/20261225-031824-building-detail/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-031824-building-detail/v1/view-137.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-031824-building-detail/v2/view-137.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-031824-building-detail/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-031824-building-detail/v2/motion.mp4) |
| 磨坊沟槽和谷仓底部开口 | [20261225-032024-mill-drain](../../../screenshots/temporary/住宅建筑/20261225-032024-mill-drain/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-032024-mill-drain/v1/view-288.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-032024-mill-drain/v2/view-288.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-032024-mill-drain/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-032024-mill-drain/v2/motion.mp4) |
| 北侧廊柱和贯通窗 | [20261225-032159-north-arcade](../../../screenshots/temporary/住宅建筑/20261225-032159-north-arcade/) | 12 | [前](../../../screenshots/temporary/住宅建筑/20261225-032159-north-arcade/v1/view-077.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-032159-north-arcade/v2/view-077.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-032159-north-arcade/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-032159-north-arcade/v2/motion.mp4) |
| 军械库出门时的镜头回收 | [20261225-023050-armoury-return](../../../screenshots/temporary/住宅建筑/20261225-023050-armoury-return/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-023050-armoury-return/v1/view-052.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-023050-armoury-return/v2/view-052.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-023050-armoury-return/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-023050-armoury-return/v2/motion.mp4) |
| 栈桥窄屋追击时的离门路线 | [20261225-030119-deck-return](../../../screenshots/temporary/住宅建筑/20261225-030119-deck-return/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-030119-deck-return/v1/view-160.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-030119-deck-return/v2/view-160.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-030119-deck-return/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-030119-deck-return/v2/motion.mp4) |
| 橱柜与隔断对低窗的影响 | [20261225-030650-window-clearance](../../../screenshots/temporary/住宅建筑/20261225-030650-window-clearance/) | 19 | [前](../../../screenshots/temporary/住宅建筑/20261225-030650-window-clearance/v1/view-125.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-030650-window-clearance/v2/view-125.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-030650-window-clearance/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-030650-window-clearance/v2/motion.mp4) |
| 南侧阁楼楼梯转角 | [20261225-034027-loft-camera](../../../screenshots/temporary/住宅建筑/20261225-034027-loft-camera/) | 18 | [前](../../../screenshots/temporary/住宅建筑/20261225-034027-loft-camera/v1/view-0956.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-034027-loft-camera/v2/view-0956.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-034027-loft-camera/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-034027-loft-camera/v2/motion.mp4) |
| 修道院平台与返程坡道 | [20261225-032817-abbey-return](../../../screenshots/temporary/住宅建筑/20261225-032817-abbey-return/) | 20 | [前](../../../screenshots/temporary/住宅建筑/20261225-032817-abbey-return/v1/view-1045.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-032817-abbey-return/v2/view-1045.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-032817-abbey-return/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-032817-abbey-return/v2/motion.mp4) |
| 修道院低顶下的跟随转向 | [20261225-033416-abbey-camera](../../../screenshots/temporary/住宅建筑/20261225-033416-abbey-camera/) | 20 | [前](../../../screenshots/temporary/住宅建筑/20261225-033416-abbey-camera/v1/view-0694.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-033416-abbey-camera/v2/view-0694.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-033416-abbey-camera/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-033416-abbey-camera/v2/motion.mp4) |
| 村镇门口的巡逻停靠点 | [20261225-034455-village-patrol](../../../screenshots/temporary/住宅建筑/20261225-034455-village-patrol/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-034455-village-patrol/v1/view-542.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-034455-village-patrol/v2/view-542.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-034455-village-patrol/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-034455-village-patrol/v2/motion.mp4) |
| 雨棚、滴水梁与门洞 | [20261225-035528-deck-porch](../../../screenshots/temporary/住宅建筑/20261225-035528-deck-porch/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-035528-deck-porch/v1/view-200.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-035528-deck-porch/v2/view-200.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-035528-deck-porch/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-035528-deck-porch/v2/motion.mp4) |
| 面包摊休息位与夜间进门 | [20261225-041315-baker-access](../../../screenshots/temporary/住宅建筑/20261225-041315-baker-access/) | 15 | [前](../../../screenshots/temporary/住宅建筑/20261225-041315-baker-access/v1/view-336.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-041315-baker-access/v2/view-336.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-041315-baker-access/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-041315-baker-access/v2/motion.mp4) |
| 围墙镇双层门楼窗洞 | [20261225-041659-gatehouse-sightline](../../../screenshots/temporary/住宅建筑/20261225-041659-gatehouse-sightline/) | 20 | [前](../../../screenshots/temporary/住宅建筑/20261225-041659-gatehouse-sightline/v1/view-036.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-041659-gatehouse-sightline/v2/view-036.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-041659-gatehouse-sightline/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-041659-gatehouse-sightline/v2/motion.mp4) |
| 木作与石材的切线符号 | [20261225-044007-joinery-tangents](../../../screenshots/temporary/住宅建筑/20261225-044007-joinery-tangents/) | 16 | [前](../../../screenshots/temporary/住宅建筑/20261225-044007-joinery-tangents/v1/view-125.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-044007-joinery-tangents/v2/view-125.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-044007-joinery-tangents/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-044007-joinery-tangents/v2/motion.mp4) |
| 庭院排水沟折返与视角稳定 | [20261225-054926-water-drain](../../../screenshots/temporary/住宅建筑/20261225-054926-water-drain/) | 25 | [前](../../../screenshots/temporary/住宅建筑/20261225-054926-water-drain/v1/view-389.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-054926-water-drain/v2/view-389.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-054926-water-drain/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-054926-water-drain/v2/motion.mp4) |
| 厨房搁板、草丛与低处取景 | [20261225-055401-kitchen-and-angles](../../../screenshots/temporary/住宅建筑/20261225-055401-kitchen-and-angles/) | 21 | [前](../../../screenshots/temporary/住宅建筑/20261225-055401-kitchen-and-angles/v1/view-119.png) · [后](../../../screenshots/temporary/住宅建筑/20261225-055401-kitchen-and-angles/v2/view-119.png) | [前](../../../screenshots/temporary/住宅建筑/20261225-055401-kitchen-and-angles/v1/motion.mp4) · [后](../../../screenshots/temporary/住宅建筑/20261225-055401-kitchen-and-angles/v2/motion.mp4) |
