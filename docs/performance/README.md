# 性能检测与提交检查

每台 Windows 电脑每个克隆执行一次 `python -B tools/install_resource_guard.py`，钩子升级后重装。普通提交按暂存改动选测，复用同机同版本的通过结果。合入主分支和推送版本标签前重新跑八项。选中项目没有匹配基线时停止提交。新电脑确认配置后运行 `python -B tools/performance.py all --baseline`（已有部分基线时只补缺项），把新基线纳入版本管理。详见[提交检查与单向收紧](performance-budget.md#提交检查与单向收紧)。

先看[优化成果与实验结论](optimization-history.md)、[优化原则](optimization-principles.md)和[性能预算与回归检查](performance-budget.md)。日常对照使用已有基线，只有确认新参考版本后才使用 `--baseline`。

本页维护现有命令与指标口径。首版范围见[世界活动管理](../design/world/world-activity.md)，分项对照、连续路线与回退见[游戏性能优化流程](optimization.md)，技术案例见[开放世界调研](open-world-research.md)。[世界路线工具](../../tools/activity_route.py)单独生成十段跑图、逐帧数据和热力图。

在仓库根目录运行。Windows 使用项目自编译引擎、Python 及 pywin32，沿用隐藏 GPU 桌面。没有定时任务。为减少波动，关闭其他 GPU 密集任务，保持屏幕、驱动和画质一致，避免同时启动多个批次。

```powershell
python -B tools/performance.py game
python -B tools/performance.py all --check
python -B tools/performance.py all
python -B tools/performance.py all --commit-check
python -B tools/performance.py all --baseline
```

`game` 可以换成下表中的任意一项。`all` 顺序跑八项。日常采样、`--check` 和普通提交每项只跑一次，无论改善或回退都不复测。`--check` 在没有匹配基线、采样失败或任一指标超过有效上限 10% 时返回非零。合并主分支和发布使用 `all --commit-check`，每项跑三次，按需复测。`--baseline` 取三次中位数建立参考，不能与检查选项同用。

双击根目录的 `model-board.cmd`，选择顶部「性能」。每项完成后点「更新数据」，点击项目名切换明细，右侧下拉框可回看历史。已启动的旧版看板需要重新启动。

| 参数 | 场景 | 指标口径 |
| --- | --- | --- |
| game | 可玩世界城门 | 预热 68 帧，实测 192 帧的 P50、P95、P99 和视口 GPU 均值 |
| valley | 城门、河岸和六个山谷机位 | 各机位同上，每项取八个机位的中位数，另列逐机位 P95 |
| shore | 夜间浅滩 | 三处接触水面的位置，沿用相同的预热和统计方式 |
| world | 启动与建岛 | 引擎计时起点至首帧绘制结束、场景入树同步构建耗时、预热后静态内存及随后 192 帧的净变化 |
| water | 隔离水体渲染 | 120 帧视口 GPU 耗时分位数 |
| buoyancy | 固定姿态浮力 | 1、16、64 个物体单中心采样的施力与注册 CPU 中位数、水体 GPU 均值，原始报告另含十二点对照 |
| ai | 桥和城门交替四次 | 现有生物及聚落节点回调均值、物理步均值和 P95，取四段中位数。节点含非 AI 工作 |
| gpu | 4K 出生点、林缘、密林 | 每机位 120 帧，整帧 GPU 均值与 P95、水体模拟、深度预通道和不透明渲染均值 |

水体、浮力、AI 和 GPU 分项固定 60 Hz 模拟。其余项目采用实际帧间隔。使用种子 2485。帧耗时和 GPU 计时含重叠，不应相加。世界加载包含场景初始化，首帧不包含操作系统创建进程的时间。静态内存以 MiB 计，不代表整个进程或显存，短窗口增长不能判定泄漏。

游戏、山谷、岸边、世界加载和独立水面测试记录显存峰值、末帧纹理和末帧缓冲区，单位均为 MiB。峰值取逐帧纹理与缓冲区之和的最大值，路线采到场景卸载之前，独立水面采正式计时的 120 帧。该口径只统计 Godot 渲染器报告的资源，不含驱动保留的空闲显存及其他进程。旧基线缺少显存项时仍可比较原有指标。

[水面与反射资源回收对照](water/vram-retirement-4k.csv)使用 RTX 5070、3840×2160、4× MSAA、固定 60 Hz 模拟、种子 2485 和湿街日落机位。每版同一进程连续两轮，先测首次启用，再测热启动。潜水、关闭 SSR、关闭 SDFGI 各 154 帧，其他阶段各 52 帧。显存取阶段末渲染设备读数。帧间隔和 GPU 耗时取末 20 帧排序后的第 11 项。回收窗口为从零计数的第 112～131 帧。截图在计时结束后采集。

比较本机、同引擎、渲染设备、视口尺寸和 CPU 的最新有效显式基线及其本机收紧值。5% 至 10% 标黄，超过 10% 标红。内存净变化不作百分比判定。趋势展示最近 20 组同环境的主指标。GPU 负载、着色器缓存、画质和未提交改动均可影响可比性。

显式基线保存在 `docs/performance/baselines/<批次>/`。本机日志、普通结果和失败记录位于忽略提交的 `docs/performance/history/<批次>/`，水体原始数据位于 `docs/performance/water/runs/`。批次时间为启动时的本地时间。发生异常时继续其余项目，整批退出码非零，失败记录不替换基线。修复后单独补跑失败项即可。

## 十段路线和资源往返

在同一画质下用独立进程分别测计时和资源驻留。新批次放在忽略提交的历史目录，已有结果不会被覆盖。

```powershell
$batch = "docs/performance/history/" + (Get-Date -Format 'yyyyMMdd-HHmmss') + "-activity"
python -B tools/activity_route.py "$batch/main"
python -B tools/activity_route.py "$batch/shoal" --seed 9913 --terrain-seed 76
python -B tools/activity_route.py "$batch/memory" --residency
```

每个计时目录有 `frames.json`、`report.json`、`heatmap.md` 和 `heatmap.csv`。使用 `--inspect 0` 查看首格，改用 `--replay 0` 重跑核对。不同地形分开报告。传送尖峰和少于五帧的稀疏格单列。资源往返的 `residency.json` 记录 18 个采样点，不能替代逐帧峰值或帧率。更多条件见[优化流程](optimization.md)。

## 真实大陆复活室

城门基准不覆盖出生室。先按[性能对照](optimization.md#性能对照)判断是否需要本项。保持真实帧间隔，避免同时运行其他游戏测试。记录实际阴影档位与并发实例数，参见[第二批实测](../../openspec/changes/unify-world-activity/spawn.md)、[形变、查询与室内投影复测](../../openspec/changes/unify-world-activity/spawn-physics.md)与[石材、Jolt 查询和门窗复测](../../openspec/changes/unify-world-activity/spawn-room.md)。

```powershell
python -B tools/capture.py --quit-after 5000 --resolution 3840x2160 --script res://tests/test_mainland_play.gd -- --real --profile-spawn --lip
```

种子 2485，沿用开场相机。不输入移动，预热 75 帧，记录 600 个实际绘制间隔。控制台 `SPAWN` 行中，`fps` 为帧数除以总用时。各时间数组依次为样本数、均值、P50、P95、P99，单位 ms。`physics` 按物理步采样，从物理步开始到下一步或帧处理开始。`hud` 是每帧读取的引擎物理监视器，可能连续多帧保持同一个统计窗口的值。`gpu` 是主视口 GPU 计时。不要相加。复测不写入城门基线。

在上面的命令末尾追加 `--repeat-spawn` 可复用同一个探针连续采两段。回归用例在两段之间填入无效的旧样本和未完成的计时起点，确认第二段不受污染。每段的物理步数、均值及分位数独立统计，可直接读取第二行 `SPAWN`。结果见[修复后的复活点复测](../../openspec/changes/unify-world-activity/spawn-recheck.md)。

[复活室 GPU 分项](../../openspec/changes/unify-world-activity/spawn-gpu.md)用固定步进分别替换石材采样、简化不透明材质、隐藏培养罩、玻璃器皿、胶体表皮及各组渲染批次。每项与相邻完整画面对照。检查日志没有脚本和着色器错误，并确认正反两轮共输出 30 行 `SPAWN_GPU`。实际帧率用上面的实时命令复测。

```powershell
python -B tools/capture.py --fixed-fps 60 --quit-after 5000 --resolution 3840x2160 --script res://tests/test_mainland_play.gd -- --real --profile-spawn-gpu --lip
```

## 加载与水体专项记录

[世界加载与首帧复测](../design/iterations/2026-12-25-loading.md)保留直接建岛、选档、装配和分帧提交的独立数据。

[水体性能历史](water/README.md)按日期列出复测命令和基线。[水下远景折射对比](water/far-refraction.md)记录三种实现的 GPU 耗时和测试条件。
