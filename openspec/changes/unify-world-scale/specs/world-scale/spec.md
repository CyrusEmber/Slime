## ADDED Requirements

### Requirement: 首版大陆
WorldDef SHALL 在 Inspector 提供可调水平范围，初始大陆为 4000 × 4000 m。

#### Scenario: 修改尺寸
- **WHEN** 调整水平范围
- **THEN** 只改变规划边界，建筑与生物物理尺寸保持不变

### Requirement: 采样分区
当前大陆 SHALL 按固定分区选择间距，禁止全域固定 0.5 m。采样点数由物理范围推导。

#### Scenario: 端点
- **WHEN** 覆盖 2048 × 2816 m 且间距 8 m
- **THEN** 得到 257 × 353 点，非正或不能整除的间距报错

#### Scenario: 不同精度交界
- **WHEN** 穿越粗细网格边界
- **THEN** 网格无裂缝，碰撞无台阶或空洞，双方边界高度一致

### Requirement: 典型坡度
地貌 SHALL 提供可编辑坡度目标，火山目标中位坡度高于草原，实测采用统一米制基线。

#### Scenario: 斜面校准
- **WHEN** 高度每水平一米升高一米
- **THEN** 不同间距测得 45°，平面为 0°

#### Scenario: 对比地貌
- **WHEN** 在约定种子集比较有效样本
- **THEN** 火山实测中位数高于草原且各自落入目标区间，缺样本或失败返回非零

### Requirement: 预设地形选择
WorldDef SHALL 允许通过 Inspector 选择多种地形，按启用项校验数量并计算基础覆盖目标。

#### Scenario: 基础与叠加
- **WHEN** 平原和丘陵权重为 3 和 1，并要求叠加一座火山
- **THEN** 基础目标为 75% 和 25%，火山单独校验数量与占地

#### Scenario: 无基础权重
- **WHEN** 所有启用基础项权重为零
- **THEN** 拒绝预设并定位配置

### Requirement: 尺寸覆盖
预设 SHALL 在蓝图允许范围内覆盖目标，实测值仅写入 WorldPlan。

#### Scenario: 共享资源
- **WHEN** 同一份大陆配置先指定火山宽度，再清除覆盖并重新生成
- **THEN** 第二次使用蓝图默认目标，两次实测值均不回写配置或蓝图

#### Scenario: 尺寸越界
- **WHEN** 请求超出蓝图允许范围
- **THEN** 拒绝并报告地形 ID、请求值和允许区间
