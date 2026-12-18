## ADDED Requirements

### Requirement: Separate inputs, production and runtime assets

项目 SHALL 使用 ref/models、production/models 和 assets 分别管理参考、制作成果和运行时资源。三者 SHALL 通过稳定 ID 和可验证的来源关联。

#### Scenario: A dedicated shoulder reference has companion files

- **WHEN** 迁移 Hero1 肩甲原始参考
- **THEN** 原模和已有的材质贴图保持相对路径，清单保留摘要，原始文件不进入 Git
- **AND** 缺少原件时仍可查看已保存的当前结果和历史截图

#### Scenario: Runtime dependency crosses an import boundary

- **WHEN** 旧目录下的资源仍有游戏引用
- **THEN** 在引用被确认可用之前保留原位置与 UID，不把运行时必需资源移入忽略目录

### Requirement: One current model per independent production unit

系统 SHALL 为每个独立制作单元保留一个明确的当前来源以及必要的当前导出。系统 SHALL 将普通保存、发布和人工验收分开。

#### Scenario: Latest draft is incomplete

- **WHEN** 新工作稿版本号较大但未完成发布，或发布中途失败
- **THEN** 上一次完整的当前成果保持可用，评审决定不变，草稿得到保留

#### Scenario: Assembly pins older parts

- **WHEN** 整装引用的肩甲或披风比当前分件更旧
- **THEN** 记录真实依赖，禁止未经确认替换整装，保留无法独立恢复的依赖直至解决

### Requirement: Complete local history and non-destructive restore

系统 SHALL 在本地保留所有已编号版本的工程及必要依赖，包括未采用的候选。普通保存不产生新编号。系统 SHALL 禁止自动淘汰历史工程或覆盖未保存的工作。

#### Scenario: Reject a candidate

- **WHEN** 当前 V24，用户放弃候选 V25
- **THEN** 当前工程与指针仍为 V24，V25 的工程、截图和参数可取回，下一编号不复用 V25

#### Scenario: Restore an older model

- **WHEN** 当前和最大编号均为 V30，用户选择从 V24 恢复
- **THEN** 系统用 V24 的已核验工程创建 V31 候选，记录恢复来源与切换前版本，用户确认后才替换当前成果
- **AND** V24 到 V30 的工程保持可用，整装恢复不改变独立部件的当前版本

#### Scenario: Historical evidence without a complete project

- **WHEN** 仅有图片或 GLB、快照缺少必要依赖、摘要不一致或来源有歧义
- **THEN** 保留已有资料并说明缺口，禁用该版本的直接恢复，不借用其他版本补齐

### Requirement: Lightweight version history

每个历史版本 SHALL 只在 Git 当前目录保留截图和版本参数。历史工程、视频、预览网格与临时文件 SHALL 排除在历史目录外。

#### Scenario: History without local cache

- **WHEN** 在无原模、无旧网格和无视频缓存的工作区打开历史版本
- **THEN** 看板展示实际存在的图片和参数，标明无法使用的对比模式，保留当前模型查看能力
- **AND** 查看动作不会触发修复、渲染或外部下载

#### Scenario: Local comparison has aligned meshes

- **WHEN** 本机有任意两个版本同侧、同姿态、同坐标系的网格
- **THEN** 看板支持联动三维查看，不将本地缓存纳入 Git 或伪装成某一旧版的永久资产

### Requirement: Reversible storage cutover

迁移 SHALL 在切换前记录旧新位置、哈希和依赖，保留用户改动与可恢复的原始资料。清理旧资料 SHALL 与切换分开授权。

#### Scenario: An old generator is still needed

- **WHEN** 当前模型、其他脚本或程序化输出仍依赖旧生成器
- **THEN** 保留必要脚本和参数，在解除依赖并经核对前不移除

#### Scenario: Incomplete migration

- **WHEN** 一批资产出现冲突或校验失败
- **THEN** 该批次可恢复旧读取入口，不覆盖用户修改，不自动清理原件或重写 Git 历史
