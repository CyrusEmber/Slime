## 1. 共用接口

- [x] 1.1 记录 [设计](design.md) 中的入口、载荷通知、体积信号与材质参数。

## 2. 实作

- [x] 2.1 背包表现负责 `scripts/slime_forms/resources.gd`、`scripts/slime_forms/cargo_view.gd` 和 `assets/shaders/slime_jelly.gdshaderinc`。依赖 1.1。在水形态中验证背包参数和隐藏的单件货物。
- [x] 2.2 界面负责 `scripts/slime_forms/inventory_hud.gd` 和 `inventory_slot.gd`。依赖 1.1。检查 B 开关、核心位置、八格库存、能量数值与进度条。
- [x] 2.3 接入 2.1 与 2.2。负责 `project.godot`、`run-slime.ps1`、`scripts/phase_one_main.gd` 和 `scripts/gen/phase_one.gd`。用 `phase_two_inventory` 测试入口、收集、换形和能量，再运行完整测试。

## 3. 验收

- [x] 3.1 检查满载水形态只显示一只背包，换回水形态后背包重现。对比同机位截图和输入回放，记录分辨率、背包数、栏位、能量读数与界面边界。
- [x] 3.2 同步路线图、背包设计及模块入口，检查漂移并严格校验本变更。

### 实机检查记录

- 阶段 2 满载回放依次切换水形态、岩甲、纯岩石和水形态。八件物品顺序相同，能量均为 100 / 250。两次水形态各见一只背包，材质单件投影数为 0。3840 × 2160 下网格左上角为 (1517, 677)，尺寸为 805 × 805，每格 259 × 259。
- 生存岛用 `test_homestead.gd` 的 `--capture` 回放对比本地 `screenshots/islet/inventory_grid_base_01` 与 `inventory_grid_03`。空包只显示核心，满载另见 `inventory_ui_check_01`。三颗浆果与一块石头各占一格，加工后只剩石头和果浆。打开期间加工暂停，关闭后保留 F1 隐藏状态。
- 2026-12-15 用户确认按上述实机记录验收背包并归档。验收范围见[正式规格](../../../specs/phase-two-backpack/spec.md)，不含窑下火源画面。
