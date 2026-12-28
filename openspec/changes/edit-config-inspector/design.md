# 资源归属与读取

## 编辑边界

各系统维护自己的 Resource 类型与默认 .tres。字段使用 @export_group 和适用的单位、提示、范围。保留现有合法值与精度。配方条目可内嵌，只有需要独立编辑或复用的定义才拆成外部文件。无需挂载脚本到新节点或给根节点添加配置入口。

## 读取边界

- 世界生成与训练路线由生成代码读取。训练关与巢穴分别拥有自己的出生点。
- 巢穴资源供场地生成、窑炉、换形台与共鸣逻辑共享。成长、同伴、战斗由对应系统消费。核对 scripts/gen/phase_one.gd、resonance.gd、colony.gd、survival_catalog.gd 以及体积测试的直接读取。
- 保留现有读取接口时，可从资源构造一次运行时字典。调用方只修改自己的状态副本。生存表仍需整体校验，失败时不得发布半套数据。
- 以当前消费者实际接收的值建立基线。油液参数须比较 oil_settings.tres 应用前后的值。遇到不同消费者使用不同值时先记录差异，保留各自语义。
- PCG 与天气共享主风向。迁移 render.json 时同时核对 valley_field.gd 和天气读取方，保持固定种子的地形结果。

## 切换与回退

按功能切换全部读取方并更新文档。共享 JSON 在最后一项依赖迁走前保留，已迁移字段只有资源生效。旧工具若仍需 JSON，改为从资源单向导出。验证失败时回退对应批次的资源与读取改动，不引入长期双读。场景描述、网格、验收数据和专用水体文件不在此次迁移范围。

## 实施记录

按[资源索引](../../../docs/design/configuration.md)替换 16 份 JSON。旧 phase_one 的 7 个顶层字段进入训练路线，phase_two 的 3 个字段进入巢穴。phase_three 的 den_reach_m、bowl_offset、bowl_reach_m、form_station 并入巢穴，foraging、follow_distance_m、resonance 进入同伴，outpost、water_combat 进入战斗，oil_reaction 复用油液资源，其余字段进入成长。保留外部烘焙与已有编辑涉及的旧数据。

Definition.to_row() 遍历导出字段，将双下划线分隔的字段名还原为嵌套键，数组、字典和内嵌资源各自生成快照。游戏只使用该次读取的快照。编辑后重新运行。
