# phase-two-backpack Specification

## Purpose
Define the shared inventory grid for island survival and the Phase 2 fixture, including the fixture’s in-body backpack and volume-based energy display.

## Requirements

### Requirement: 收集物品通过体内背包呈现

阶段 2 预览 SHALL 在水形态内显示单个背包，并持续跟踪原有携带物的种类、数量与物理负载。石质形态的外壳遮住背包。

#### Scenario: 收集两种资源并切换形态

- **WHEN** 玩家收集水滴和石块，并按 F 换形
- **THEN** 水形态内只看到背包，每种形态的携带数量一致，转换仍使用原地空间检查

### Requirement: B 打开二维库存

阶段 2 预览和岛屿生存 SHALL 共用跨形态的 3×3 半透明库存。中央为生命核心，外围八格按拾取顺序逐件显示物品图标，无标题、数字或加工提示。打开时暂停关卡。

#### Scenario: 查看库存并回到游戏

- **WHEN** 玩家按 B 查看背包，再按 B 或 Esc
- **THEN** 第一次按键暂停并显示网格，第二次按键关闭网格，恢复游戏和之前的界面可见状态

#### Scenario: 物品环绕核心

- **WHEN** 玩家在体积允许时收集八件物品，再尝试收集第九件
- **THEN** 八格各显示一件物品，同种物品各占一格，核心保持在正中，第九件留在原地

### Requirement: 能量显示当前体积健康

阶段 2 预览 SHALL 在 HUD 上同时显示能量进度条和当前值及上限，取值自现有的体积与体积上限。

#### Scenario: 角色体积变化

- **WHEN** 玩家因伤害变小、吸收资源长大或重生
- **THEN** HUD 能量值和进度条更新为新体积，初始角色显示 100 / 250
