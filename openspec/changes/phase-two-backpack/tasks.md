## 1. 共用接口

- [x] 1.1 记录 [设计](design.md) 中的入口、载荷通知、体积信号与材质参数。

## 2. 实作

- [x] 2.1 背包表现负责 `scripts/slime_forms/resources.gd`、`scripts/slime_forms/cargo_view.gd` 和 `assets/shaders/slime_jelly.gdshaderinc`。依赖 1.1。在水形态中验证背包参数和隐藏的单件货物。
- [x] 2.2 界面负责 `scripts/slime_forms/inventory_hud.gd`。依赖 1.1。检查 Tab 开关、库存数量、能量数值与进度条。
- [x] 2.3 接入 2.1 与 2.2。负责 `project.godot`、`run-slime.ps1`、`scripts/phase_one_main.gd` 和 `scripts/gen/phase_one.gd`。用 `phase_two_inventory` 测试入口、收集、换形和能量，再运行完整测试。

## 3. 验收

- [ ] 3.1 检查满载水形态只显示一只背包，换回水形态后背包重现。对比同机位截图和输入回放，记录分辨率、背包数、栏位、能量读数与界面边界。
- [ ] 3.2 同步路线图、背包设计及模块入口，检查漂移并严格校验本变更。
