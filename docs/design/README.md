# Slime Survival — 设计总览

**阶段：** 物理差异验证（阶段 1）  
**引擎：** Godot 4.7.2 / Forward+ / Jolt Physics

## 一句话

史莱姆形态转换游戏：切换不同物理形态（软体 / 刚体），改变与世界交互的方式。

## 核心差异化

玩家不换装备、不换技能栏，而是换**自身的物理模拟类型**。

| 传统生存建造 | 本项目 |
|---|---|
| 角色恒为刚体 | 角色可为软体或刚体 |
| 换装备改数值 | 换形态改物理基础 |
| 地形是静态障碍 | 地形是形态选择题 |
| 血条是 UI 数字 | 血条是可见体积 |
| 背包是 UI 列表 | 背包是体内物理空间 |

**核心假设：** 物理形态差异足够大时，同一个世界在不同形态下的可达性与交互方式完全不同。

## 玩法循环

**阶段 1：** 探索 → 遇到形态门槛 → 切换 → 通过 → 收集资源 → 长大 → 探索更远

**完整版（后续阶段）：** 探索 → 收集 → 建造 → 成长 → 防御 → 探索更危险区域

## 文档结构

| 路径 | 内容 |
|---|---|
| [`README.md`](README.md) | 本文件：总览与索引 |
| [`slime/README.md`](slime/README.md) | 形态体系总纲、**权威对比表** |
| [`slime/movement.md`](slime/movement.md) | 移动方式对比 |
| [`slime/3c.md`](slime/3c.md) | 角色、相机、操控 |
| [`slime/physics.md`](slime/physics.md) | 物理特性、材质抗性 |
| [`slime/volume.md`](slime/volume.md) | 体积即血量、吃资源长大 |
| [`slime/forms/water.md`](slime/forms/water.md) | 水形态专章 |
| [`slime/forms/stone.md`](slime/forms/stone.md) | 石形态专章 |
| [`inventory/`](inventory/) | 虚空背包：体内货物系统 |
| [`world/`](world/) | 环境门槛：岩壁、窄缝、湖 |
| [`roadmap.md`](roadmap.md) | 路线图：各阶段回答什么问题 |
| [`phase1/`](phase1/) | 阶段 1 内容与可测判据 |
| [`iterations/`](iterations/) | 每轮迭代记录 |
| [`../ideas/`](../ideas/) | 点子库：未采纳、未验证的构想 |

## 写作规则

1. **对比内容写在主题文件里，不拆到形态文件。** 形态专章只放对比表覆盖不到的独有机制。
2. 每个阶段目标必须是**可测判据**，不是问句。
3. 未定项写进 `../ideas/`，不写进正文的“待定”小节——正文只描述已决定的。
4. 设计文档只写设计本身：不写实现顺序、技术风险、完成标志、当前实现状态。这些属于 `openspec/changes/` 与项目记录。
5. 设计文档不谈实现。实现方案走 `openspec/changes/`，实现后补 `docs/modules/`。

## 与其他文档的关系

| 位置 | 层 | 作用 |
|---|---|---|
| `docs/design/` | 策划 | 为什么做、做什么、怎么验收 |
| `docs/ideas/` | 策划 | 想法池，尚未成为设计 |
| `openspec/changes/<topic>/` | 技术 | 分阶段实现方案与任务 |
| `docs/modules/<name>.md` | 技术 | 已实现模块的接口与不变量（`doc_drift.py` 校验 `owner_files`） |
| `docs/decisions/` | 技术 | 为何选 A 不选 B，含重开条件 |

## 阶段划分

见 [`roadmap.md`](roadmap.md)。
