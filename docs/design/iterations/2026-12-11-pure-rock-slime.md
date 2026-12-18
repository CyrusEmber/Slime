# 2026-12-11 · 纯岩石史莱姆

> status: open

## 这一轮想验证什么

在阶段 1 加入可滚动的纯岩石。从[参考三视图](../../../ref/models/rock_slime/artwork/PureStoneSlime.png)取暖灰石材、断续浅细矿脉、苔顶和宽而略平的底部。站立时三视图均能辨认底边，翻滚时观察眼睛、苔顶和岩纹是否固定在同一块石体。

## 改了什么

- 第一轮的矿脉连成格网，苔藓颜色过黄。第二轮降低亮矿脉的占比，切断部分脉路，分出深浅苔丛。
- 第二轮下半身仍向中央收拢。后续按本地原图压低圆肩并加宽底边，保留轻微曲率，让滚动时也能看到过渡。支撑点按外观当前朝向对齐球形刚体的切平面。
- 回放夹具将 15° 坡的前缘埋入地面，消除第一轮意外形成的台阶。基线与最终版都在该夹具上重新采集。

## 结果

| 指标 | 正面 | 斜侧 | 背面 |
|---|---:|---:|---:|
| 宽高比 | 1.340 | 1.325 | 1.310 |
| 轮廓最低点以上 5% 处宽度 / 最大宽度 | 68.3% | 69.1% | 67.9% |
| 苔藓投影占比估算 | 9.8% | — | — |

苔藓占比按正面图顶部区域的橄榄色像素估算。坡面回放 32 帧，间隔 3 个 60 Hz 物理步。对齐回放两端，质心横移 1.372 m、升高 0.300 m，最大角速度 2.575 rad/s。切到斜侧与背面，岩面连续。逐帧查看坡面段，苔藓、眼睛和矿脉随刚体转动，最低处贴着坡面。

实际关卡敲击跳跃键时，质心上升量为 0.0000 m。纯岩石从湖底检查点的 −4.606 m 滚到出口的 0.263 m，并通过换形、吞吃石块和冲撞破墙检查。联调时拓宽了岩甲倒角深度、厚度和面起伏的校验上限，使当时已有的岩甲配置能与纯岩石一起加载。

- [三视图](../../diorama-reviews/2026-12-11-pure-rock-slime/procedural/three_views.jpg) · [同机位基线](../../diorama-reviews/2026-12-11-pure-rock-slime/procedural/comparison.jpg) · [滚动回放](../../diorama-reviews/2026-12-11-pure-rock-slime/procedural/rolling.gif)
- [轮廓数据](../../diorama-reviews/2026-12-11-pure-rock-slime/procedural/silhouettes.json) · [运动数据](../../diorama-reviews/2026-12-11-pure-rock-slime/procedural/motion.json)

阶段 1 入口为 `./run-slime.ps1 -Phase1`。按 F 从水切到岩甲石，再切到纯岩石。严格规格校验与测试入口见 [任务表](../../../openspec/changes/validate-phase-one-forms/tasks.md#9-纯岩石史莱姆)。

## 结论

程序版提供了接地和滚动基线。并排审阅后，纯岩石角色外观进入 Blender 重做。

## Blender 重做

用实体切面塑造岩体，建模形成眼窝和独立眼睛。苔层由错落的苔团与细叶组成，石面使用颜色和法线贴图。对照原图的三视图后，将模型、材质和顶点色导出到同一个 GLB。Godot 显式开启导入模型的顶点染色，底部使用石体网格凸包计算接地点。

| Blender 投影指标 | 正面 | 侧面 | 背面 |
|---|---:|---:|---:|
| 宽高比 | 1.303 | 1.254 | 1.326 |
| 轮廓最低点以上 5% 处的宽度 / 最大宽度 | 67.3% | 63.7% | 63.9% |

用同机位记录 Godot 的正、侧、背面和固定坡面滚动。导入后的网格通过全部 17 个切面检查。对照回放的 32 帧，质心横移 1.372 m、升高 0.300 m，岩纹、眼睛和苔顶跟随转动。新版的大切面起伏比参考图明显，背面灯光和苔团分布也有差别。

- [原图与 Blender 三视图](../../diorama-reviews/2026-12-11-pure-rock-slime/reference_comparison.jpg) · [Blender 源文件](../../../production/models/rock_slime/model.blend)
- [Godot 同机位截图](../../diorama-reviews/2026-12-11-pure-rock-slime/godot_comparison.jpg) · [坡面滚动回放](../../diorama-reviews/2026-12-11-pure-rock-slime/godot_rolling.gif)
- [角色建模与导出脚本](../../../assets/models/make_rock_slime.py) · [轮廓量测](../../diorama-reviews/2026-12-11-pure-rock-slime/silhouettes.json) · [滚动量测](../../diorama-reviews/2026-12-11-pure-rock-slime/motion.json)

用 Blender 后台执行 `make_rock_slime.py -- --render <目录>` 保存模型并渲染三视图。对照完成后执行 `make_rock_slime.py -- --export <文件.glb>` 导出角色集合。
