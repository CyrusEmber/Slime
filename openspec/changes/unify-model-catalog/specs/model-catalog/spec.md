## ADDED Requirements

### Requirement: Stable model and art identity

系统 SHALL 按模型、部件、侧别、版本和设计集的稳定标识定位资产。原画和共享资源 SHALL 保留来源、摘要、裁剪、镜像与已知遮挡信息。

#### Scenario: Nested art and shared references

- **WHEN** 迁移 Ashen Pilgrim 下的 Ashen Dawn 原画以及多个对象共用的概念板
- **THEN** 烬曦原画仅归入正确模型，共享母图只有一个权威来源
- **AND** 看板、生成器、导出与上下文解析出相同的已固定资料

#### Scenario: Runtime dependencies

- **WHEN** 资源被 Godot 或外部工程引用
- **THEN** 迁移保留可解析的依赖和运行时 UID，未验证的移动不得执行

### Requirement: Reversible inventory and migration

迁移 SHALL 为每项输入记录目标、校验结果或保留原因，支持逐模型切换、幂等重试与回滚。系统 SHALL 区分正式版本、历史资料、草稿和归档。

#### Scenario: Ambiguous history

- **WHEN** 同名版本有多份不同工作文件或无法确认左右侧
- **THEN** 保留所有原件并标记冲突，不自动覆盖、不伪造来源或验收状态

#### Scenario: Safe retry and rollback

- **WHEN** 一批迁移中断后重试，再切回旧读取器
- **THEN** 没有重复版本，旧资料可读，新记录、用户改动和评审数据仍可恢复

### Requirement: Automated publication

系统 SHALL 识别工作区变化，在明确发布时通过同一流程采集或复用匹配证据、验证输入并原子登记。系统 SHALL 将技术检查与人工验收分开。

#### Scenario: Save and publish

- **WHEN** 用户保存工程后通过制作命令或 Blender 发布
- **THEN** 普通保存只标记工作状态，发布生成可校验的版本、匹配图片和视频，保留上次验收决定
- **AND** 记录固定的来源、父版、配置、依赖与证据，重复相同请求不增加版本

#### Scenario: Partial or stale output

- **WHEN** 输入在渲染中变化、媒体损坏、相机配置缺失或写入中断
- **THEN** 看板提示具体原因，最近完整版本仍可用，未完成结果不被当作新成品

### Requirement: Catalog driven review

模型看板 SHALL 依据清单自动发现模型、部件、视角、版本、预览和评审状态，无需在页面或服务端添加具体模型分支。非模型对比 SHALL 保持独立可用。

#### Scenario: Existing and future revisions

- **WHEN** 导入手甲 V4 与 V5、右肩甲历史并发布下一版或新部件
- **THEN** 手甲两版显示八组配对视角与同步视频，右肩甲只有一个中文入口且旧链接有效
- **AND** 新内容在下一次成功刷新后可见，已有有效选择保持不变，不依赖截图轮次目录名

#### Scenario: Missing evidence

- **WHEN** 旧版本没有可验证的图片或前后相机不匹配
- **THEN** 明确显示缺口或不可对齐原因，不借用其他版本冒充基线，补拍资料注明来源

### Requirement: Portable review assets

正式预览 SHALL 在干净检出并按清单恢复所需文件后离线可浏览。系统 SHALL 报告未跟踪、丢失、损坏和未提供恢复方式的依赖。

#### Scenario: Independent checkout

- **WHEN** 在没有本机 screenshots 与旧 output 的新目录打开看板
- **THEN** 全部已纳管的正式图片和视频通过摘要校验、播放和拖动检查，依赖外部源工程的重建限制单独列出
