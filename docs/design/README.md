# Slime Survival · 设计总览

从荒野里一只普通的史莱姆开始，靠换形觅食，分出自己的身体养育后代。在人类主动讨伐下守住巢穴，夺取技术，创造自然界没有的史莱姆。

**最小的一次取舍**　自己还没长满，包里只剩一颗浆果。现在吃掉，还是带回巢给幼体？[生存主循环](main-loop.md)把这个选择延伸到族群与人类文明。

**当前进度**　[3A 岛屿原型](iterations/2026-12-12-phase-three-colony.md)已可玩，真人样本为 0。用 `./run-slime.ps1 -Phase3` 进入，按[试玩计划](phase3/validation.md)观察首次分裂后的两趟采食。下一步取决于玩家主动做了什么，见[路线图与范围取舍](roadmap.md)。

**美术方向**　[风格化半写实](art-direction.md)。史莱姆保留柔软轮廓和表情，自然环境白天明亮、夜晚清冷，人类聚落在日光下也显得阴暗。

## 按问题查阅

| 设计问题 | 文档 |
|---|---|
| 玩家操控谁，为什么换形？ | [形态与切换规则](slime/README.md) · [操控与相机](slime/3c.md) · [移动](slime/movement.md) · [物理](slime/physics.md) |
| 哪些路能走？ | [地形门槛](world/gates.md) · [水形态](slime/forms/water.md) · [石质形态](slime/forms/stone.md) |
| 同一片海岸如何生成，又会留下哪些变化？ | [PCG 与环境交互](world/pcg.md) |
| 吞下、消化和分裂各改变什么？ | [体内背包](inventory/void-inventory.md) · [生命核心与体积](slime/volume.md) · [族群分工](main-loop.md#第一次分裂与同伴分工) |
| 怎样区分原型、验收和设想？ | [阶段 1 范围](phase1/scope.md) · [阶段 1 验收](phase1/acceptance.md) · [各轮记录](iterations/) · [点子库](../ideas/) |
| 如何核对实现和画面？ | [模块指南](../modules/) · [视觉契约](../contract.md) · [视觉轮次](../playbook.md#visual-rounds) |

## 写作规则

1. 对比内容只写在主题文件，形态专章只放独有机制。
2. 每个阶段写清可测判据，实际结果留在迭代记录。
3. 未定方案放入[点子库](../ideas/)，重大技术取舍记录在[决策目录](../decisions/)。
4. 设计文档聚焦玩法和设计取舍。日常改动直接实现并验证，需要分阶段协作时可用 `openspec/changes/` 记录方案。
5. 模块接口、配置或验证方式发生变化时，同步更新对应的 `docs/modules/` 指南。
