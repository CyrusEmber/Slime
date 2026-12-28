# 古老森林区域交付

## 输入与挂接

[调查](../../../scripts/biomes/forest/survey.gd)读取已生成的大陆与现有动物调查，保持地形场、样本和动物表只读。集成时在最终禁区和已有占用确定后调用。旧林木与新增树的替换、跨区占用裁决由共享入口完成。保留已有赤松鼠的物种键。

```gdscript
var forest := preload("res://scripts/biomes/forest/survey.gd").new()
var sites := forest.samples(plan.valley, wildlife)
var result := forest.survey(sites)
```

- 样本包含 seed、at（世界 XZ）、y、water、grade、density、woods、links、gaps、lanes、through、axis、relief、excluded、owner、headroom。当前适配器从原有林地、湿度和海岸权重筛选候选，缺少上方实测时用 INF。共享调查提供永久地貌与水体归属后，在 survey 前填入最终 owner、禁区和净空。非 forest 一律退让。
- accepted 和 omitted 均为有序数组。记录含 biome、species、key、home、transform、layer、radius、headroom、priority、variant、lanes、ravine 和 reason。home 由种子和 XZ 组成，与物种无关。先排树再复查家域。拒绝原因包括 only_path、charge_blocked、overhead、other_owner、reserved、occupied、light_well 等。
- [区域节点](../../../scripts/biomes/forest/region.gd)先加入场景树，再执行 mount(accepted, meshes, ground)。只传仲裁后保留的记录。meshes 是同一轮加载共用的 Dictionary。ground 接收世界 Vector2 和半径，返回高度或 INF。传入可通行地表查询，不能把目标栗树的近身碰撞提前截掉。
- 试玩额外传入第四个参数 sense，它接收 actor 并返回 Dictionary。可提供 player、sweet、tuber、tree、nut 节点，soil 为经校验的世界 Vector3，water、fire、shelter 为布尔值。每物理步重新取样。树精与棕熊对真实玩家使用 body_center 和 apply_central_impulse。弱障碍显式实现 break_on_boar_impact()。甜食保护标记为 protected_item。
- 监听 contact(actor, action, target)。root 和 feed 由共享采集系统校验与结算。落果沿用同一 [Nut](../../../scripts/biomes/forest/nut.gd) 实例，处于已储存或受保护状态时不可取走。discover(at) 只挖出附近一颗。接通背包时应转交原对象，跨界保留区域持有者，实际卸载才清理。预览不提供 sense，动作不推进。

## 验证记录

[用例](../../../tests/test_biome_forest.gd)由 tests/run.py 自动发现。真实大陆样本使用现有测试 provider、采集点和空的已加载植被单元表。比较独立挂载的区域预览和试玩实例，倒序重放样本，核对每个变换、家域和遗漏。

| 种子 | 古橡树 | 山毛榉 | 栗树 | 赤松鼠 | 野猪 | 棕熊 | 树根精 |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2485 | 17 | 28 | 27 | 1 | 7 | 2 | 7 |
| 76 | 9 | 21 | 21 | 0 | 7 | 3 | 4 |

独立遭遇以 76 为角色外观种子。野猪从原点朝 +Z 蓄力，玩家在 Z=3 侧移 2 米，栗树在 Z=5.5。一次撞击释放三颗熟果，一颗未熟仍附着。松鼠从实际落点外 1.5 米接近，转移同一颗栗子，埋藏一次，挖出后检查保护、打断和进食。石块保持完好，弱障碍只破坏一次。棕熊在距离 1.6 米警告，甜食可达时零次拍击，受阻时命中一次。树根精在相同距离分别遇水、火和卸载，每轮束缚一次，结束后不再施力。另测争抢、目标退出和蓄力取消。

隐藏桌面以 1280×720 检查九个树形和四个角色的独立草稿，复查古橡树板根、野猪背鬃和棕熊肩臀。模型仍是程序化草稿。正式玩家相机、林缘穿行、食物接入、跨区追逐和 4K 环境验收待共享入口挂接后复测。实际游玩需判断野猪预警和侧闪时间、树洞回程视线及栗子在落叶上的可读性。

共享回归中 mainland、valley_geography、wildlife_plan、wildlife 通过。valley_editor 在 [307–308 行](../../../tests/test_valley_editor.gd#L307)报告道路改动数为零、河岸恢复失败，随后还报告 109、111、131、133、149 行失败并超时。valley_play 单独复现 [149 行](../../../tests/test_valley_play.gd#L149) unexpected valley stock wood。两个共享入口尚未调用本区域，保留原断言供集成排查。
