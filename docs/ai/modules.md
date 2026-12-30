# 模块对应表

先选要改的行为，只读对应章节及关联测试。设计取舍查[设计总览](../design/README.md)，状态查[路线图](../design/roadmap.md)，写作查[文档归属](../README.md#文档归属)。

| 要查的问题 | 实现与验证 |
|---|---|
| 启动、预设、翻译、资源快照 | [场景入口](../modules/scenes.md) · [语言](../modules/scenes.md#language) · [配置](../modules/configuration.md) |
| 移动、跳跃、形态、镜头 | [身体物理](../modules/slime.md) · [形态](../modules/forms.md) · [相机](../modules/camera.md)与[三层镜头设计](../design/slime/camera.md) |
| 资源、生产、同伴、居民 | [背包与生存](../modules/inventory.md) · [行为树与聚落](../modules/island-ai.md) |
| 地形、聚落与道具 | [岛屿](../modules/islet-environment.md) · [河谷与大陆](../modules/mainland.md) · [王城与聚落](../modules/kingdom.md) · [程序化道具](../modules/procedural-props.md) |
| 渲染与角色 | [Hero1](../modules/hero1.md) · [水体](../modules/water.md) · [水下与折射](../modules/water-optics.md) · [材质](../modules/materials.md) · [光照与天气](../modules/render-rig.md) · [视觉契约](../contract.md) |
| 声音 | [声音触发](../modules/audio.md) · [音频制作](audio.md) |
| 如何执行和复测 | [Windows](windows.md) · [测试成本](verification-cost.md) · [画面对比](visual.md) · [性能检查](../performance/README.md) |
