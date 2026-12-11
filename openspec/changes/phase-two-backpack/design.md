## 共用接口

`scripts/gen/phase_one.gd` 的 `phase_two` 开关复用现有 JSON 关卡。先建立角色和资源，再创建 HUD。

资源控制器在载荷更新后发出 `inventory_changed`。界面读取 `carried` 与 `carry_slot_limit()`。角色的 `form_changed` 在身体和体积提交成功后发出，界面用它读取 `volume_ratio`。能量的 1 点等于体积比 0.01。背包打开时暂停关卡，HUD 继续接收开关键。

水形态的材质用 `backpack` 参数显示体内背包。其坐标与显示尺寸分别取自身体中心与体积。资源的质量、体积和碰撞继续由现有控制器计算。
