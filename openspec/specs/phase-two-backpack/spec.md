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

阶段 2 预览和岛屿生存 SHALL 共用跨形态的 3×3 半透明库存。中央为固定的生命核心，外围八格默认按拾取顺序逐件显示物品图标。打开时关卡继续运行，物品加工、消化和伤害照常结算。

#### Scenario: 整理格子

- **WHEN** 玩家拖动物品到外围空格或另一件物品上
- **THEN** 空格接收该物品，已占用的格子与来源格交换，拖到核心或格外则原样保留
- **AND** 重新打开背包时保留布局，消耗物品后其余物品保持位置，新物品填入首个空格，清空后恢复默认排列
- **AND** 物品实例、负载、加工进度、吐出及储藏顺序均不受影响

#### Scenario: 查看物品信息

- **WHEN** 玩家将鼠标停在物品上
- **THEN** 按物品定义显示名称、分类、说明和质量，有营养值或直接加工产物时显示相应信息
- **AND** 开始拖动、离开格子或关闭背包时收起信息

#### Scenario: 查看库存并回到游戏

- **WHEN** 玩家按 B 查看背包，再按 B 或 Esc
- **THEN** 第一次按键显示网格，第二次按键关闭网格并恢复之前的界面可见状态。全程保持游戏运行

#### Scenario: 物品环绕核心

- **WHEN** 玩家在体积允许时收集八件物品，再尝试收集第九件
- **THEN** 八格各显示一件物品，同种物品各占一格，核心保持在正中，第九件留在原地

### Requirement: 能量显示当前体积健康

阶段 2 预览 SHALL 在 HUD 上同时显示能量进度条和当前值及上限，取值自现有的体积与体积上限。

#### Scenario: 角色体积变化

- **WHEN** 玩家因伤害变小、吸收资源长大或重生
- **THEN** HUD 能量值和进度条更新为新体积，初始角色显示 100 / 250
