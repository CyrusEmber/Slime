# 岛屿光影与后处理评审

[设计](design.md) · [行为规格](specs/island-lighting/spec.md) · [任务](tasks.md) · [原始调研](../../../screenshots/review/20261220-031600-lighting-ground-normal-study/research.md)

## 轻量评审后的修复

项目板「自定义对比」的三组截图和短片已在无头浏览器复核，均可同步播放、暂停和拖动。先看最终海滩的左下内岸和右侧沙地，再看营地窑口和树影。水线穿越可切换到 `below-mirror.png` 检查镜像原图。

| 对照 | 项目板条目 | 同机位截图 | 同步视频 |
|---|---|---|---|
| 最终海滩 | [20261220-045015-shadow-balance](../../../screenshots/review/20261220-045015-shadow-balance/) | [前](../../../screenshots/review/20261220-045015-shadow-balance/v1/beach.png) · [后](../../../screenshots/review/20261220-045015-shadow-balance/v2/beach.png) | [前](../../../screenshots/review/20261220-045015-shadow-balance/v1/motion.mp4) · [后](../../../screenshots/review/20261220-045015-shadow-balance/v2/motion.mp4) |
| 水线穿越 | [20261220-044621-mirror-plane](../../../screenshots/review/20261220-044621-mirror-plane/) | [前](../../../screenshots/review/20261220-044621-mirror-plane/v1/below.png) · [后](../../../screenshots/review/20261220-044621-mirror-plane/v2/below.png) | [前](../../../screenshots/review/20261220-044621-mirror-plane/v1/motion.mp4) · [后](../../../screenshots/review/20261220-044621-mirror-plane/v2/motion.mp4) |
| 首轮试调 | [20261220-044620-sand-shadow-color](../../../screenshots/review/20261220-044620-sand-shadow-color/) | [前](../../../screenshots/review/20261220-044620-sand-shadow-color/v1/beach.png) · [后](../../../screenshots/review/20261220-044620-sand-shadow-color/v2/beach.png) | [前](../../../screenshots/review/20261220-044620-sand-shadow-color/v1/motion.mp4) · [后](../../../screenshots/review/20261220-044620-sand-shadow-color/v2/motion.mp4) |

- 海滩和营地取自本轮开始时的工作区。两次调色共用该基线，海滩环绕 90 帧，营地截取第 100 帧。PCG 种子 2485，天气种子 5821，晴天采样在第 4 秒。每对视频均为 1280×720、30 帧/秒，镜头记录一致。环绕片定位至 1.95 秒，水线片定位至 2.6 秒。物理、波浪与性能浮层存在实时波动。
- 沙地切面权重由 1 降到 0.18。海滩左下方 x 90–249、y 475–558 的相邻行亮度差绝对值 P99 从 14.67 降到 5.34（8 位灰阶），地形与岩石切面不变。主镜头日照与石影的亮度差保持 0.154。
- 全屏暗部染色峰值原为 70%。[首轮](../../../screenshots/islet/lean_light_1220_0446_sand/metrics.json)降到 32% 后，草地暗部偏绿，色相为 151.2°。另取 48%、55%、58%、60%、62%、65% 比较，最终取 58%。草地回到 194.3°，主镜头为 204.7°，海滩为 212.2°。营地树荫草地的平均绿蓝通道差由 0.77 增至 2.71，保留了更多草色。
- 可选反射沿用默认关闭。镜像独立对照的两侧均使用首轮调色，临时开启反射并将水下反射权重设为 1 以观察裁切。120 帧穿越水线，水上与水下使用实测水位。另两张 `raised`、`lowered` 在暂停水体更新时向镜像相机传入 +0.21 m 和 −0.21 m，单独检查裁切平面。水下镜像的上部现可见海床。湿石与焦痕仍用基准水位。
- [本轮基线](../../../screenshots/islet/lean_light_1220_0446_base/metrics.json)和[最终六机位](../../../screenshots/islet/lean_light_1220_0446_final/metrics.json)保留原门槛。最终所有机位亮度及高光裁切通过，五个有样本的暗部色相通过。礁石水深跨度 0.211、泡沫对比代理值 0.127。整体判定仍为 **FAIL**，礁石饱和度 0.260 低于 0.30，部分机位的边缘密度、颜色数和颜色占比未通过。

本轮运行检查使用项目引擎 Vulkan。GPU 用例通过，沙地亮度差 P99 为 0.0243，雨岸亮度跨度为 0.183，镜像两侧的裁切参数、镜像原图取样和停更检查均通过。定向检查初次 8/9，天气脚本遇到编译错误，单独复测及整组重跑 9/9 均通过。快速检查通过，两个生成场景一致，Python 97 项中跳过 4 项。OpenSpec 严格校验通过。本轮没有重跑全套游戏用例，前一轮家园用例状态未重新确认。

## 前一轮结论

修复了地表反向受光、游戏水体误用盔甲灯、岛屿可选镜像层不符和游玩视口采样不一致。晴天主镜头的岩石在沙面留下冷色软影，雨天近岸能辨别石面，窑火仍照亮邻近地面。固定镜头的亮度、高光裁切、有样本的暗部色相与两项水体测量通过。整体视觉判定仍为 **FAIL**，保留原阈值和待评审状态。

## 同机位证据

在项目板的「自定义对比」中选择下表条目。建议先看总览，在海滩看大石左侧的投影，在营地看门洞树影、史莱姆底缘和窑脚，再看雨天右侧石组。链接指向本机保存的评审文件。

| 轮次 | 项目板条目 | 代表截图 | 同步视频 |
|---|---|---|---|
| 总览 | [20261220-035900-lighting-overall](../../../screenshots/review/20261220-035900-lighting-overall/) | [前](../../../screenshots/review/20261220-035900-lighting-overall/v1/01-play.png) · [后](../../../screenshots/review/20261220-035900-lighting-overall/v2/01-play.png) | [前](../../../screenshots/review/20261220-035900-lighting-overall/v1/motion.mp4) · [后](../../../screenshots/review/20261220-035900-lighting-overall/v2/motion.mp4) |
| 1 | [20261220-032900-ground-lighting](../../../screenshots/review/20261220-032900-ground-lighting/) | [前](../../../screenshots/review/20261220-032900-ground-lighting/v1/02-hero.png) · [后](../../../screenshots/review/20261220-032900-ground-lighting/v2/02-hero.png) | [前](../../../screenshots/review/20261220-032900-ground-lighting/v1/motion.mp4) · [后](../../../screenshots/review/20261220-032900-ground-lighting/v2/motion.mp4) |
| 2 | [20261220-032901-island-contact-aa](../../../screenshots/review/20261220-032901-island-contact-aa/) | [前](../../../screenshots/review/20261220-032901-island-contact-aa/v1/01-play.png) · [后](../../../screenshots/review/20261220-032901-island-contact-aa/v2/01-play.png) | [前](../../../screenshots/review/20261220-032901-island-contact-aa/v1/motion.mp4) · [后](../../../screenshots/review/20261220-032901-island-contact-aa/v2/motion.mp4) |
| 3 | [20261220-032902-mist-grade](../../../screenshots/review/20261220-032902-mist-grade/) | [前](../../../screenshots/review/20261220-032902-mist-grade/v1/06-rain.png) · [后](../../../screenshots/review/20261220-032902-mist-grade/v2/06-rain.png) | [前](../../../screenshots/review/20261220-032902-mist-grade/v1/motion.mp4) · [后](../../../screenshots/review/20261220-032902-mist-grade/v2/motion.mp4) |
| 4 | [20261220-034000-sky-fill](../../../screenshots/review/20261220-034000-sky-fill/) | [前](../../../screenshots/review/20261220-034000-sky-fill/v1/02-hero.png) · [后](../../../screenshots/review/20261220-034000-sky-fill/v2/02-hero.png) | [前](../../../screenshots/review/20261220-034000-sky-fill/v1/motion.mp4) · [后](../../../screenshots/review/20261220-034000-sky-fill/v2/motion.mp4) |
| 5 | [20261220-034500-water-sun-shadows](../../../screenshots/review/20261220-034500-water-sun-shadows/) | [前](../../../screenshots/review/20261220-034500-water-sun-shadows/v1/07-shore.png) · [后](../../../screenshots/review/20261220-034500-water-sun-shadows/v2/07-shore.png) | [前](../../../screenshots/review/20261220-034500-water-sun-shadows/v1/motion.mp4) · [后](../../../screenshots/review/20261220-034500-water-sun-shadows/v2/motion.mp4) |
| 6 | [20261220-035000-sky-midtone](../../../screenshots/review/20261220-035000-sky-midtone/) | [前](../../../screenshots/review/20261220-035000-sky-midtone/v1/09-clouds.png) · [后](../../../screenshots/review/20261220-035000-sky-midtone/v2/09-clouds.png) | [前](../../../screenshots/review/20261220-035000-sky-midtone/v1/motion.mp4) · [后](../../../screenshots/review/20261220-035000-sky-midtone/v2/motion.mp4) |
| 7 | [20261220-035300-weather-grade](../../../screenshots/review/20261220-035300-weather-grade/) | [前](../../../screenshots/review/20261220-035300-weather-grade/v1/06-rain.png) · [后](../../../screenshots/review/20261220-035300-weather-grade/v2/06-rain.png) | [前](../../../screenshots/review/20261220-035300-weather-grade/v1/motion.mp4) · [后](../../../screenshots/review/20261220-035300-weather-grade/v2/motion.mp4) |
| 8 | [20261220-040100-shore-mirror](../../../screenshots/review/20261220-040100-shore-mirror/) | [前](../../../screenshots/review/20261220-040100-shore-mirror/v1/dry-mirror.png) · [后](../../../screenshots/review/20261220-040100-shore-mirror/v2/dry-mirror.png) | [前](../../../screenshots/review/20261220-040100-shore-mirror/v1/motion.mp4) · [后](../../../screenshots/review/20261220-040100-shore-mirror/v2/motion.mp4) |

以上九组均通过无头浏览器实测。前四轮和总览各 3.5 秒，定位到 2.275 秒。第五轮 5 秒，定位到 3.25 秒。第六、七轮各 6 秒，定位到 3.9 秒。镜像轮 2.5 秒，定位到 1.625 秒。每组两端播放、暂停和拖动一致。

- 基线取自当时的工作区，包含本地改动。PCG 岛种子 2485，天气种子 5821。1280×720，30 帧/秒，晴雨固定视角取第 4 秒，F5 营地取第 100 帧。首段环绕 45 帧，雨岸 30 帧，向右移动 30 帧。第五轮起追加 45 帧入水，第六轮起再加 30 帧云层。最后的镜像轮单独取近岸湿石，水面反射开启，左右摇摄 75 帧。
- 每对核对视角、位置、视场和采样时间。第 2、3、4、7 轮直接沿用前一轮结果作基线。第 5、6 轮为新镜头复拍。总览沿用首轮原始基线，在最后的默认画面重走相同流程。修复镜像层时平面反射默认关闭，另有独立对照。
- 期间工作区还发生了 Hero1 装备、植被火焰采样和原生物理控制器更新。角色饰品、实时数值、物理、水波和风不用于像素级归因。总览 [初始读数](../../../screenshots/review/20261220-035900-lighting-overall/v1/metrics.json) · [最终读数](../../../screenshots/review/20261220-035900-lighting-overall/v2/metrics.json)。

## 逐轮读数

下表使用标准拍摄工具的晴天固定镜头。每一轮的基准是上一行，受控改动最多两组。复测时间与本机负载有关。原始轮次保留在[索引](../../../docs/diorama-reviews/index.md)，全部待验收。

| 轮次 | 变更 | 主镜头亮度中位数 | 主镜头暗部色相 | 近岸道具亮度中位数 | 主镜头 ms |
|---|---|---:|---:|---:|---:|
| 基线 | 原工作区 | 0.562 | 66.0° | 0.414 | 2.68 |
| 1 | 统一沙地与石面法线方向，沙带线性反射率最多降低 32% | 0.615 | 64.1° | 0.421 | 2.74 |
| 2 | 4× MSAA，环境遮蔽半径 0.32 m、强度 1.1 | 0.615 | 62.6° | 0.419 | 2.84 |
| 3 | 低雾在 2.5–10 m 渐入，暗角上限 16%，暖高光系数 0.045 | 0.618 | 62.7° | 0.427 | 2.84 |
| 4 | 调整天光填充与低亮度色调 | 0.597 | 206.2° | 0.398 | 3.17 |
| 5 | 水体按照明层选灯，方向光软阴影过滤调至高 | 0.601 | 205.9° | 0.399 | 3.17 |
| 6 | 晴天天空与中间调 | 0.589 | 213.2° | 0.420 | 3.27 |
| 7 | 天际过渡与随天气减弱的中间调提亮 | 0.596 | 210.7° | 0.442 | 3.14 |

### 局部因果检查

- 画面坐标从左上起算，区间右端不含。主镜头同一沙带取 x 460–507、556–603，y 238–256。总览中日照减阴影亮度差从 −0.003 到 0.154。最终日照 RGB 中位数为 (191,146,126)，阴影为 (97,118,137)。GPU 测试另关一次主光投影，要求同一阴影区域变亮。
- 第 2 轮 F5 底缘 x 620–659、y 423–426 平均亮度从 92.49 降至 82.21，远离底缘 25 像素后从 107.57 到 107.53。第 5 轮同一岩石半影区 x 507–544、y 228–264 的像素亮度减四邻均值后，标准差从 6.21 降到 2.52。单位均为 8 位灰阶。
- 雨岸右石 x 960–1278、y 227–403 的亮度 P90 减 P10 从 27.76 到 42.16。第 6 轮对全画面提亮后回落至 27.54，第 7 轮根据云量与雾量衰减提亮，恢复对比度。闪电减弱、单一投影主光、天气混合和雾雨独立开关另用天气测试验证。
- 同亮度对照中 Filmic 曝光 1.0 与 AgX 1.34 对应主镜头亮度 0.6155 和 0.6150，窑芯 RGB 中位数分别为 (255,241,194) 和 (245,228,200)。AgX 没有改善暗部偏暖问题。保留 Filmic 和 Softlight。一层调色继续位于界面后方。[色调映射对照](../../../screenshots/islet/lighting_1220_0329_tones/metrics.json) · [泛光对照](../../../screenshots/islet/lighting_1220_0329_optics/metrics.json)
- 游戏入口此前把盔甲补光选为水体光源，开启 ShadowLod 后软、硬阴影峰值均为 0。修复后分别为 0.216、0.854。水下地平线没有亮色泄漏，返回空气后光能恢复。默认 ShadowLod 和平面反射开关不变。
- 图像与短片取自 Godot 4.7.2 Forward+。D3D12 与项目自编译引擎的 Vulkan 检查均验证了投影、雾、天气闪电和水体照明。镜像关闭后显式禁用更新，Vulkan 已验证。附[水线](../../../screenshots/islet/lighting_1220_0329_native_sea/2.png)和[深水检查](../../../screenshots/islet/lighting_1220_0329_native_sea/deep.png)。
- 岛屿镜像原先从导入场景层 1 取景，导致第 2 层的海岸裁剪未启用。修复后同机位关闭反射 4.99 ms，开启 6.61 ms，差约 1.63 ms。修复前分别为 4.87、5.23 ms。按预热后 60 帧均值计算。原图为透明背景的反射纹理。湿度由 0 调至 1，沙面区域 x 440–869、y 570–674 的平均亮度从 132.15 到 127.31，湿石高光增强。[镜像机位和时序](../../../screenshots/review/20261220-040100-shore-mirror/v2/mirror.json)

### 礁石测线与限制

[水面覆盖诊断图](../../../screenshots/islet/lighting_1220_0329_exposure/reef-mask.png)中，红为泡沫遮罩，绿为密度，蓝为水面透明度。岸线位于两岩间第 396 行附近。以水面覆盖确定测线，对所有版本固定 x 134–153，水深取 y 24–347，泡沫取 y 372–395。早期推测的第 282 行仍在水中，前五轮工具原始报告的水体读数作废。保留当时的记录和哈希，修正值写入项目板各版的 metrics.json。旧机位仍用原测线。未经标定的机位会报错。

用修正后的测线复算，标准基线水深跨度 0.359、岸边亮度跨度 0.063，最终为 0.197 和 0.141。阈值为 0.10 和 0.06。后者是沿用原工具的泡沫对比代理值，包含反射、岸影和折射的影响，无法单独说明白沫覆盖量。没有改动泡沫生成或波浪模拟。

## 仍需评审

[最终六机位指标](../../../screenshots/islet/lighting_1220_0329_final/metrics.json) · [视觉契约](../../../docs/contract.md) · [原阈值](../../../data/metric_targets.json)

| 机位 | 亮度中位数 | 暗部色相 | 饱和度 | 未过项目 |
|---|---:|---:|---:|---|
| hero | 0.596 | 210.7° | 0.345 | 颜色数、边缘密度、绿色占比 |
| beach | 0.586 | 215.8° | 0.342 | 颜色数、边缘密度、绿色与沙色占比 |
| beach_props | 0.442 | 222.6° | 0.427 | 颜色数、边缘密度、绿色与蓝色占比 |
| grass_detail | 0.533 | 205.4° | 0.390 | 边缘密度、绿色与沙色占比 |
| reef | 0.587 | 218.9° | 0.269 | 饱和度、颜色数、边缘密度、绿色、沙色与蓝色占比 |
| cloud_bank | 0.610 | 无暗部样本 | 0.306 | 边缘密度、绿色、沙色与蓝色占比 |

固定机位 1.99–3.79 ms，9–90 次绘制。第 7 轮 F5 的性能浮层出现过异常长帧，同机复采后未复现。固定步长视频只看画面与动作，不能用于认定实机帧率。整帧颜色占比受构图影响，特别是纯天空机位。未改变取景、放置、分辨率或门槛来凑指标。未经负责人验收，未发布、未归档。

## 运行检查

在 RTX 5070 上另采 120 帧游戏主视口 GPU 耗时。项目引擎 Vulkan 的 [1280×720 采样](../../../screenshots/islet/lighting_1220_0329_supplement/timing.json)中位 5.52 ms、P95 6.12 ms。较早的 [3840×2160 采样](../../../screenshots/islet/lighting_1220_0329_gameplay.png)中位 13.74 ms、P95 22.29 ms。两次使用的引擎构建和渲染后端不同，不能用来推算分辨率开销或承诺帧率。

冻结 F5 后[启用调色](../../../screenshots/islet/lighting_1220_0329_supplement/grade1.png)和[关闭调色](../../../screenshots/islet/lighting_1220_0329_supplement/grade0.png)。左上三个面板内白字的最大通道差均不超过 1 个灰阶，角色与周围地面的通道差中位值为 24。半透明面板仍能透出背景变化。

项目引擎的 12 项定向无头检查通过，覆盖岛屿光照、天气、时间线、风、材质湿度、水面、湖区与移动。镜像、闪电和水下照明另用 GPU 脚本验证。工作区更换引擎后，旧进程无法加载 SlimeCage3D。切换后湖区与移动测试复查已通过。

完整执行 `./verify.ps1` 时，文档检查和两份场景检查通过。Python 共 95 项，跳过 4 项，其余通过。Godot 原始结果为 **78/80**。天气和水体用例全部通过。两项失败分别处理如下。

- `test_island_lighting` 全部断言通过后进程异常退出，连续复跑捕获到一次原生访问冲突。改为首帧前立即释放未渲染的无头预览，保留实机 GPU 的帧后释放逻辑。修改后连续启动 14 次，均以 0 退出且无失败断言。没有重跑整套 80 项。
- `test_homestead` 单独复测仍未通过，首个失败为 `mixed_substrate`，随后涉及菌床、浸泡和研磨等状态。未确定根因。家园交互和断言不在本次渲染修复范围内，均未更改。

`openspec validate repair-island-lighting --strict` 通过。以上记录用于复核，最终采用仍由负责人决定。
