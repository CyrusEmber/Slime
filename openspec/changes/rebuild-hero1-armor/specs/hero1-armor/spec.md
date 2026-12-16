## ADDED Requirements

### Requirement: Spatial reconstruction
Hero1 的新甲壳 MUST 保持原 GLB 世界变换，按对应甲面实测的边界、折线和纵向特征布置独立四边面。截面包围盒中心不能代替特征线。采用局部投射，限制目标和距离，记录偏离原面的设计修正。V5 用于校核分件与细节。

#### Scenario: Inspect the left leg source
- **WHEN** 隐藏原模型与截线
- **THEN** 左腿甲片仍能独立显示和编辑，截面记录可追溯至原模型的中心、宽度与深度

### Requirement: Left knee master surface
左膝主甲 MUST 先完成无厚度外表面。中央为具有两侧槽唇、槽壁和下沉槽底的几何凹槽，禁止用凸起金线或贴图代替。

#### Scenario: Check the first surface before detailing
- **WHEN** 复核左膝主甲的尺寸和朝向
- **THEN** 提供原 GLB 和新网格共用世界坐标、相机、比例和裁切框的正面、侧面及斜前方叠图，记录边界、膝尖、纵向倾角和双向表面偏差
- **AND** 用灰模及横剖面确认槽底相对两唇的内凹深度。主甲确认前不扩展至侧翼、下护片和饰面

### Requirement: Left leg structure
大小腿 MUST 共用纵脊、弧形侧面和包边构造。膝甲保留紧凑侧翼、独立下护片和开放的膝窝。

#### Scenario: Review overlapping plates
- **WHEN** 从正面、左侧、背面和斜前方检查灰模
- **THEN** 膝上保留壳体宽度，侧翼收在膝窝前，下缘贴顺胫甲，背面露出软衬

### Requirement: Review before mirroring
左腿 MUST 在镜像前完成原图对照、材质和活动检查并获得确认。

#### Scenario: Accept the first leg
- **WHEN** 提交左腿验收
- **THEN** 提供固定视角的新旧模型与 V5 对照、膝部测量以及伸直、45°、90° 屈膝检查结果

### Requirement: Asymmetric shoulder and upper arm plates
左右肩甲及上臂的两层叠甲 MUST 分别建模，沿胸背甲承托面衔接。左右以角色自身为准。

#### Scenario: Review the shoulder assembly
- **WHEN** 对照 V5 正面、背面、两侧与上视图检查静态装配
- **THEN** 右肩有后掠翼片和放射纹，右上臂甲前高后低，左肩和左上臂甲沿中脊逐层收窄
- **AND** 同层左右甲片网格独立，保留已完成胸甲的顶点位置
