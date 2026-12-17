# Hero1 灰烬朝圣者 · 2026-12-17

[可编辑 Blender 源文件](../../../assets/models/source/Hero1-Armor.blend) · [整体装配](review/Compare-Whole.png) · [V5 五视图](../../../ref/art-direction/传奇/Ashen%20Pilgrim/Tripo-v5-final-HD)

当前为静态装配评审版。源文件已移除隐藏的原始 GLB，保留独立甲件、材质、相机和灯光。游戏场景及运行时模型未更换。

| 部位 | 本轮完成 | 对比图 |
| --- | --- | --- |
| 左膝 | 以原 GLB 确定位置与朝向，用约束截面放样控制曲面，中央为实体凹槽。侧翼等宽包金，下护片末端不反折。 | [膝甲细节](review/Knee.png) |
| 左腿与靴 | 大腿甲改为连续硬壳，沿用胫甲的纵脊，去掉侧面金纹。无翼靴甲收浅鞋面，修正鞋头纹路和侧面折线。 | [大腿](review/Thigh.png) · [胫甲](review/Greave.png) · [靴甲](review/Boot.png) |
| 裙甲与胸背 | 对齐大腿上缘和裙片，收紧领口，调整胸甲下缘与裙甲的平行关系及腰部接缝。 | [整体](review/Compare-Whole.png) |
| 双肩与上臂 | 右肩采用双翼片和半圆饰，叠甲向后展开。左肩采用尖脊，两层叠甲逐级内收。左右各有独立的甲片、铆钉和腋侧环甲。 | [正面](review/Compare-Front.png) · [背面](review/Compare-Back.png) · [上视](review/Compare-Top.png) · [左肩](review/Compare-Left.png) · [右肩](review/Compare-Right.png) |

## 检查与边界

- Blender 5.3.1 重开提交版后，398 个非原始 GLB 网格对象的顶点坐标、面数与工作版一致。胸甲的 96 个网格与胸甲 V3 顶点位置一致。
- 上臂两层甲片的前后跨度分别为左 129.5 / 111.0 毫米、右 181.1 / 133.1 毫米。四片均为独立网格。双肩承托边采样点至胸甲的最大距离约 3.2 毫米。
- 14 个主要甲件通过静态自交、相互穿插及与胸背壳和领甲的相交检查。未覆盖全部装饰件或关节运动。旧左腿试验的活动数据不适用于当前版本。
- 右肩翼片曲率、金纹和下缘仍待复核。整体图中的右大腿仅为试装镜像。右腿正式制作、头盔、前臂、手甲与绑定验证尚未完成。

## 独立重建

膝甲分件、胫甲、靴甲、大腿甲、裙甲、胸甲和肩甲脚本均从 `assets/models/source/Hero1-Armor.blend` 读取上游甲件，可单独运行。脚本仅在后台进程中移除待重建部分及后续集合，工作结果写入 `assets/models/production/hero1/work/`。重新生成一件不会更改整体源文件或自动传递到其他脚本。

原始模型对照图另从 Hero1 清单校验并导入 GLB。独立放样研究仍可运行 `tools/hero1_knee.py -- --loft`。肩甲脚本的 `--from-source` 选项保留整体摄影棚并只保存模型。完整隔离检查可运行 `python tests/hero1_builders.py <blender.exe>`。

```powershell
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_knee_wing.py
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_greave.py
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_boot_v2.py -- --refined
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_cuisse.py
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_fauld.py
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_cuirass.py
blender -b --factory-startup --python-exit-code 1 -P tools/hero1_shoulders.py
```
